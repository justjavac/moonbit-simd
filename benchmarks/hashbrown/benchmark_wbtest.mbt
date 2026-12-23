// SwissTable `hashbrown` benchmarks against `core/hashmap`.
//
// Case name contract: `<workload>:<implementation>:<size>:0`.
// - `<implementation>` is `own-scalar` (`simd=false`), `own-simd` (`simd=true`),
//   or `core` (`moonbitlang/core/hashmap` non-deprecated `HashMap::HashMap`).
// - `<size>` is the prepared key count N: for prebuilt lookup/contains workloads
//   it is the prebuilt map entry count; for `*-build` and `int-mixed` it is the
//   number of keys inserted from scratch inside the timed callback (`int-mixed`
//   then removes the first `N/4` keys before keeping the map).
// - The fourth field `<param>` is fixed to `0` for all cases.
// - Capacity hints: every adapter receives the same `capacity=n` hint meaning
//   room for `n` entries. `justjavac/hashbrown` maps it to `7/8`-load buckets;
//   core `HashMap::HashMap` maps `capacity=n` to `capacity_for_length(n)` =
//   `(2*n).next_power_of_two()` buckets with growth at 50% (`2*n` buckets for
//   power-of-two `n`). Both therefore allocate `2*n` buckets for our power-of-two
//   sizes (64, 1024, 16384) and perform zero growth during the N inserts.
// - Lookup cases build their three maps once outside timed callbacks, verify
//   contents and expected `get`/`contains` results outside timing, and time
//   exactly one `get`/`contains` call per iteration wrapped in `bench.keep`.
// - Build/mixed cases allocate and populate a fresh map inside each timed
//   iteration and return `bench.keep(m)` so the whole map stays observable.
// - Set `HASHBROWN_BENCHMARK_REVERSE=1` to reverse implementation iteration
//   order per case list without changing case names.

///|
/// `BenchCase` tuple: `(case_name, pre_timing_verify, timed_run)`.
/// `verify` raises on assertion failure and runs outside timed regions only;
/// `run` is non-raising and calls `bench.keep` on its result.
type BenchCase = (String, () -> Unit raise, () -> Unit)

///|
/// Custom key type with heavy deterministic hash collisions: `hash() = id % 16`,
/// so all `n` keys share only 16 distinct hash values (and 16 `h2` tags), while
/// `Eq` compares full `id` so all `n` entries are distinct map keys.
struct BenchCollKey {
  id : Int32
}

///|
impl Hash for BenchCollKey with fn hash_combine(self, hasher) {
  hasher.combine_int(self.id % 16)
}

///|
impl Hash for BenchCollKey with fn hash(self) -> Int32 {
  self.id % 16
}

///|
impl Eq for BenchCollKey with fn equal(self, other) -> Bool {
  self.id == other.id
}

///|
/// Builds prepared `Int` keys `0..<n` and values `i * 3 + 1` outside timing.
fn int_key_value_arrays(n : Int32) -> (Array[Int32], Array[Int32]) {
  let keys = Array::makei(n, i => i)
  let vals = Array::makei(n, i => i * 3 + 1)
  (keys, vals)
}

///|
/// Builds prepared `String` keys and integer values outside timing.
fn str_key_arrays(n : Int32) -> (Array[String], Array[Int32]) {
  let keys = Array::makei(n, i => "hashbrown_key_" + i.to_string())
  let vals = Array::makei(n, i => i * 3 + 1)
  (keys, vals)
}

///|
/// Prebuilt `Int`-key lookup (`get` or `contains`, hit or miss) adapters.
fn int_lookup_cases(
  workload : String,
  n : Int32,
  hit : Bool,
  use_contains : Bool,
  bench : @bench.T,
) -> Array[BenchCase] {
  let (keys, vals) = int_key_value_arrays(n)
  let target = if hit { keys[n / 3] } else { n + 1 }
  let expected : Int32? = if hit { Some(vals[n / 3]) } else { None }
  let ms = @hashbrown.HashMap::new(capacity=n, simd=false)
  let mv = @hashbrown.HashMap::new(capacity=n, simd=true)
  let mc : @core_map.HashMap[Int32, Int32] = @core_map.HashMap::HashMap(
    [],
    capacity=n,
  )
  for i in 0..<n {
    let k = keys[i]
    let v = vals[i]
    ms.set(k, v)
    mv.set(k, v)
    mc.set(k, v)
  }
  [
    (
      "\{workload}:own-scalar:\{n}:0",
      fn() -> Unit raise {
        assert_eq(ms.length(), n)
        assert_eq(ms.get(target), expected)
        for i in 0..<n {
          assert_eq(ms.get(keys[i]), Some(vals[i]))
        }
      },
      if use_contains {
        () => bench.keep(ms.contains(target))
      } else {
        () => bench.keep(ms.get(target))
      },
    ),
    (
      "\{workload}:own-simd:\{n}:0",
      fn() -> Unit raise {
        assert_eq(mv.length(), n)
        assert_eq(mv.get(target), expected)
        for i in 0..<n {
          assert_eq(mv.get(keys[i]), Some(vals[i]))
        }
      },
      if use_contains {
        () => bench.keep(mv.contains(target))
      } else {
        () => bench.keep(mv.get(target))
      },
    ),
    (
      "\{workload}:core:\{n}:0",
      fn() -> Unit raise {
        assert_eq(mc.length(), n)
        assert_eq(mc.get(target), expected)
        for i in 0..<n {
          assert_eq(mc.get(keys[i]), Some(vals[i]))
        }
      },
      if use_contains {
        () => bench.keep(mc.contains(target))
      } else {
        () => bench.keep(mc.get(target))
      },
    ),
  ]
}

///|
/// Prebuilt `String`-key `get` lookup (hit or miss) adapters.
fn str_lookup_cases(
  workload : String,
  n : Int32,
  hit : Bool,
  bench : @bench.T,
) -> Array[BenchCase] {
  let (keys, vals) = str_key_arrays(n)
  let target = if hit {
    keys[n / 3]
  } else {
    "hashbrown_key_absent_" + n.to_string()
  }
  let expected : Int32? = if hit { Some(vals[n / 3]) } else { None }
  let ms = @hashbrown.HashMap::new(capacity=n, simd=false)
  let mv = @hashbrown.HashMap::new(capacity=n, simd=true)
  let mc : @core_map.HashMap[String, Int32] = @core_map.HashMap::HashMap(
    [],
    capacity=n,
  )
  for i in 0..<n {
    let k = keys[i]
    let v = vals[i]
    ms.set(k, v)
    mv.set(k, v)
    mc.set(k, v)
  }
  [
    (
      "\{workload}:own-scalar:\{n}:0",
      fn() -> Unit raise {
        assert_eq(ms.length(), n)
        assert_eq(ms.get(target), expected)
        for i in 0..<n {
          assert_eq(ms.get(keys[i]), Some(vals[i]))
        }
      },
      () => bench.keep(ms.get(target)),
    ),
    (
      "\{workload}:own-simd:\{n}:0",
      fn() -> Unit raise {
        assert_eq(mv.length(), n)
        assert_eq(mv.get(target), expected)
        for i in 0..<n {
          assert_eq(mv.get(keys[i]), Some(vals[i]))
        }
      },
      () => bench.keep(mv.get(target)),
    ),
    (
      "\{workload}:core:\{n}:0",
      fn() -> Unit raise {
        assert_eq(mc.length(), n)
        assert_eq(mc.get(target), expected)
        for i in 0..<n {
          assert_eq(mc.get(keys[i]), Some(vals[i]))
        }
      },
      () => bench.keep(mc.get(target)),
    ),
  ]
}

///|
/// Fresh-map `Int` build adapters: capacity hint `n`, insert all `n` pairs.
fn int_build_cases(n : Int32, bench : @bench.T) -> Array[BenchCase] {
  let (keys, vals) = int_key_value_arrays(n)
  [
    (
      "int-build:own-scalar:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
    (
      "int-build:own-simd:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
    (
      "int-build:core:\{n}:0",
      fn() -> Unit raise {
        let m : @core_map.HashMap[Int32, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m : @core_map.HashMap[Int32, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
  ]
}

///|
/// Fresh-map `Int` mixed adapters: insert `n` keys then remove `n / 4` keys.
fn int_mixed_cases(n : Int32, bench : @bench.T) -> Array[BenchCase] {
  let (keys, vals) = int_key_value_arrays(n)
  let remove_count = n / 4
  let expected_len = n - remove_count
  [
    (
      "int-mixed:own-scalar:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        for i in 0..<remove_count {
          m.remove(keys[i])
        }
        assert_eq(m.length(), expected_len)
        for i in 0..<n {
          let expected : Int32? = if i < remove_count {
            None
          } else {
            Some(vals[i])
          }
          assert_eq(m.get(keys[i]), expected)
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        for i in 0..<remove_count {
          m.remove(keys[i])
        }
        bench.keep(m)
      },
    ),
    (
      "int-mixed:own-simd:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        for i in 0..<remove_count {
          m.remove(keys[i])
        }
        assert_eq(m.length(), expected_len)
        for i in 0..<n {
          let expected : Int32? = if i < remove_count {
            None
          } else {
            Some(vals[i])
          }
          assert_eq(m.get(keys[i]), expected)
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        for i in 0..<remove_count {
          m.remove(keys[i])
        }
        bench.keep(m)
      },
    ),
    (
      "int-mixed:core:\{n}:0",
      fn() -> Unit raise {
        let m : @core_map.HashMap[Int32, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        for i in 0..<remove_count {
          m.remove(keys[i])
        }
        assert_eq(m.length(), expected_len)
        for i in 0..<n {
          let expected : Int32? = if i < remove_count {
            None
          } else {
            Some(vals[i])
          }
          assert_eq(m.get(keys[i]), expected)
        }
      },
      () => {
        let m : @core_map.HashMap[Int32, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        for i in 0..<remove_count {
          m.remove(keys[i])
        }
        bench.keep(m)
      },
    ),
  ]
}

///|
/// Fresh-map `String`-key build adapters using prebuilt strings (no string
/// allocation inside timed callbacks beyond map-internal `set`/`hash` work).
fn str_build_cases(n : Int32, bench : @bench.T) -> Array[BenchCase] {
  let (keys, vals) = str_key_arrays(n)
  [
    (
      "str-build:own-scalar:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
    (
      "str-build:own-simd:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
    (
      "str-build:core:\{n}:0",
      fn() -> Unit raise {
        let m : @core_map.HashMap[String, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m : @core_map.HashMap[String, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
  ]
}

///|
/// Prebuilt collision-heavy (`hash = id % 16`) `get` hit adapters.
fn collide_hit_cases(n : Int32, bench : @bench.T) -> Array[BenchCase] {
  let keys = Array::makei(n, i => BenchCollKey::{ id: i, })
  let vals = Array::makei(n, i => i * 5 + 3)
  let target = keys[n / 3]
  let expected = Some(vals[n / 3])
  let ms = @hashbrown.HashMap::new(capacity=n, simd=false)
  let mv = @hashbrown.HashMap::new(capacity=n, simd=true)
  let mc : @core_map.HashMap[BenchCollKey, Int32] = @core_map.HashMap::HashMap(
    [],
    capacity=n,
  )
  for i in 0..<n {
    ms.set(keys[i], vals[i])
    mv.set(keys[i], vals[i])
    mc.set(keys[i], vals[i])
  }
  [
    (
      "collide-hit:own-scalar:\{n}:0",
      fn() -> Unit raise {
        assert_eq(ms.length(), n)
        assert_eq(ms.get(target), expected)
        for i in 0..<n {
          assert_eq(ms.get(keys[i]), Some(vals[i]))
        }
      },
      () => bench.keep(ms.get(target)),
    ),
    (
      "collide-hit:own-simd:\{n}:0",
      fn() -> Unit raise {
        assert_eq(mv.length(), n)
        assert_eq(mv.get(target), expected)
        for i in 0..<n {
          assert_eq(mv.get(keys[i]), Some(vals[i]))
        }
      },
      () => bench.keep(mv.get(target)),
    ),
    (
      "collide-hit:core:\{n}:0",
      fn() -> Unit raise {
        assert_eq(mc.length(), n)
        assert_eq(mc.get(target), expected)
        for i in 0..<n {
          assert_eq(mc.get(keys[i]), Some(vals[i]))
        }
      },
      () => bench.keep(mc.get(target)),
    ),
  ]
}

///|
/// Fresh-map collision-heavy (`hash = id % 16`) build adapters.
fn collide_build_cases(n : Int32, bench : @bench.T) -> Array[BenchCase] {
  let keys = Array::makei(n, i => BenchCollKey::{ id: i, })
  let vals = Array::makei(n, i => i * 5 + 3)
  [
    (
      "collide-build:own-scalar:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=false)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
    (
      "collide-build:own-simd:\{n}:0",
      fn() -> Unit raise {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m = @hashbrown.HashMap::new(capacity=n, simd=true)
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
    (
      "collide-build:core:\{n}:0",
      fn() -> Unit raise {
        let m : @core_map.HashMap[BenchCollKey, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        assert_eq(m.length(), n)
        for i in 0..<n {
          assert_eq(m.get(keys[i]), Some(vals[i]))
        }
      },
      () => {
        let m : @core_map.HashMap[BenchCollKey, Int32] = @core_map.HashMap::HashMap(
          [],
          capacity=n,
        )
        for i in 0..<n {
          m.set(keys[i], vals[i])
        }
        bench.keep(m)
      },
    ),
  ]
}

///|
/// Collects all 16 workloads x 3 labels = 48 cases per backend.
fn all_bench_cases(bench : @bench.T) -> Array[BenchCase] {
  let out : Array[BenchCase] = []
  let groups = [
    int_lookup_cases("int-hit", 64, true, false, bench),
    int_lookup_cases("int-hit", 16384, true, false, bench),
    int_lookup_cases("int-miss", 64, false, false, bench),
    int_lookup_cases("int-miss", 16384, false, false, bench),
    int_lookup_cases("int-contains", 16384, true, true, bench),
    int_build_cases(64, bench),
    int_build_cases(16384, bench),
    int_mixed_cases(16384, bench),
    collide_hit_cases(1024, bench),
    collide_build_cases(1024, bench),
    str_lookup_cases("str-hit", 64, true, bench),
    str_lookup_cases("str-hit", 16384, true, bench),
    str_lookup_cases("str-miss", 64, false, bench),
    str_lookup_cases("str-miss", 16384, false, bench),
    str_build_cases(64, bench),
    str_build_cases(16384, bench),
  ]
  for group in groups {
    for c in group {
      out.push(c)
    }
  }
  out
}

///|
test "hashbrown benchmark adapters agree on all benchmark workloads" {
  let cases = all_bench_cases(@bench.Bench())
  assert_eq(cases.length(), 48)
  for i in 0..<cases.length() {
    let (name, verify, _) = cases[i]
    verify()
    for j in (i + 1)..<cases.length() {
      let (other_name, _, _) = cases[j]
      assert_true(name != other_name)
    }
  }
  // Explicit pairwise cross-check of own-scalar, own-simd, and core maps built
  // from the same insertion and removal sequences.
  let keys = Array::makei(2048, i => i * 7 - 300)
  let vals = Array::makei(2048, i => i * 11 + 5)
  let ms = @hashbrown.HashMap::new(capacity=2048, simd=false)
  let mv = @hashbrown.HashMap::new(capacity=2048, simd=true)
  let mc : @core_map.HashMap[Int32, Int32] = @core_map.HashMap::HashMap(
    [],
    capacity=2048,
  )
  for i in 0..<2048 {
    ms.set(keys[i], vals[i])
    mv.set(keys[i], vals[i])
    mc.set(keys[i], vals[i])
  }
  for i in 0..<2048 {
    if i % 3 == 0 {
      ms.remove(keys[i])
      mv.remove(keys[i])
      mc.remove(keys[i])
    }
  }
  assert_eq(ms.length(), mv.length())
  assert_eq(ms.length(), mc.length())
  for k in keys {
    assert_eq(ms.get(k), mc.get(k))
    assert_eq(mv.get(k), mc.get(k))
    assert_eq(ms.contains(k), mc.contains(k))
    assert_eq(mv.contains(k), mc.contains(k))
  }
}

///|
test "bench hashbrown public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("HASHBROWN_BENCHMARK_REVERSE") == Some("1")
  let cases = all_bench_cases(bench)
  for i in 0..<cases.length() {
    let (name, verify, run) = cases[if reversed {
        cases.length() - i - 1
      } else {
        i
      }]
    verify()
    bench.bench(name~, run)
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
