// Black-box public API tests cross-checked against an independent linear
// association-list model, `core/hashmap`, and builtin `Map`.

///|
/// Deterministic xorshift32 generator local to black-box tests.
struct TestRng {
  mut state : UInt32
}

///|
/// Creates a generator with non-zero state.
fn test_rng(seed : UInt32) -> TestRng {
  { state: if seed == 0U { 0xA341316CU } else { seed }, }
}

///|
/// Next pseudo-random `UInt32`.
fn TestRng::next_u32(self : TestRng) -> UInt32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
/// Returns a random index in `0..<bound` (`bound > 0`).
fn TestRng::index(self : TestRng, bound : Int32) -> Int32 {
  (self.next_u32() % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
/// Fisher-Yates shuffle using the deterministic test generator.
fn shuffle_ints(items : Array[Int32], rng : TestRng) -> Unit {
  let mut i = items.length() - 1
  while i > 0 {
    let j = rng.index(i + 1)
    let tmp = items[i]
    items[i] = items[j]
    items[j] = tmp
    i -= 1
  }
}

///|
/// Linear association-list index lookup (`-1` when absent).
fn[K : Eq, V] assoc_find(model : Array[(K, V)], key : K) -> Int32 {
  for i in 0..<model.length() {
    if model[i].0 == key {
      return i
    }
  }
  -1
}

///|
/// Linear association-list lookup.
fn[K : Eq, V] assoc_get(model : Array[(K, V)], key : K) -> V? {
  let i = assoc_find(model, key)
  if i >= 0 {
    Some(model[i].1)
  } else {
    None
  }
}

///|
/// Linear association-list insert or value overwrite.
fn[K : Eq, V] assoc_set(model : Array[(K, V)], key : K, value : V) -> Unit {
  let i = assoc_find(model, key)
  if i >= 0 {
    model[i] = (key, value)
  } else {
    model.push((key, value))
  }
}

///|
/// Linear association-list removal.
fn[K : Eq, V] assoc_remove(model : Array[(K, V)], key : K) -> Unit {
  let i = assoc_find(model, key)
  if i >= 0 {
    model.remove(i) |> ignore
  }
}

///|
/// Verifies a map and both external oracles against the independent model.
fn[K : Hash + Eq, V : Eq + Debug] assert_matches_models(
  m : @hashbrown.HashMap[K, V],
  cm : @core_map.HashMap[K, V],
  bm : Map[K, V],
  model : Array[(K, V)],
  probe : K,
) -> Unit raise {
  let expected = assoc_get(model, probe)
  assert_eq(m.get(probe), expected)
  assert_eq(m.get(probe), cm.get(probe))
  assert_eq(m.get(probe), bm.get(probe))
  assert_eq(m.contains(probe), expected is Some(_))
  assert_eq(m.contains(probe), cm.contains(probe))
  assert_eq(m.contains(probe), bm.contains(probe))
}

///|
/// Generic randomized differential run over a fixed pool of keys.
fn[K : Hash + Eq, V : Eq + Debug] run_random_differential(
  keys : Array[K],
  values : (Int32) -> V,
  seed : UInt32,
  capacity : Int32,
  simd : Bool,
  allow_clear : Bool,
) -> Unit raise {
  let m : @hashbrown.HashMap[K, V] = @hashbrown.HashMap::new(capacity~, simd~)
  let cm : @core_map.HashMap[K, V] = @core_map.HashMap::HashMap(
    [],
    capacity=capacity.max(0),
  )
  let bm : Map[K, V] = Map::Map([], capacity=capacity.max(0))
  let model : Array[(K, V)] = []
  let rng = test_rng(
    seed +
    capacity.reinterpret_as_uint() * 17U +
    (if simd { 1U } else { 2U }) +
    (if allow_clear { 101U } else { 202U }),
  )
  for step in 0..<2500 {
    let k = keys[rng.index(keys.length())]
    let v = values(step)
    let op = rng.next_u32() % 100U
    if op < 40U {
      m.set(k, v)
      cm.set(k, v)
      bm.set(k, v)
      assoc_set(model, k, v)
    } else if op < 65U {
      m.remove(k)
      cm.remove(k)
      bm.remove(k)
      assoc_remove(model, k)
    } else if op < 90U {
      assert_matches_models(m, cm, bm, model, k)
    } else if op < 95U {
      // 5% copy workloads: copy and mutate both sides independently.
      let c = m.copy()
      let expected_copy = model.copy()
      let snapshot = model.copy()
      for extra in 0..<8 {
        let ek = keys[rng.index(keys.length())]
        let ev = values(step + extra + 1)
        if extra % 2 == 0 {
          c.set(ek, ev)
          assoc_set(expected_copy, ek, ev)
        } else {
          c.remove(ek)
          assoc_remove(expected_copy, ek)
        }
      }
      assert_eq(c.length(), expected_copy.length())
      for entry in snapshot {
        assert_eq(c.get(entry.0), assoc_get(expected_copy, entry.0))
        // Original map and its aliases were not mutated by `c`'s changes.
        assert_eq(m.get(entry.0), Some(entry.1))
      }
      for entry in expected_copy {
        assert_eq(c.get(entry.0), Some(entry.1))
      }
    } else if allow_clear {
      m.clear()
      cm.clear()
      bm.clear()
      model.clear()
    } else {
      // Non-clearing runs accumulate tombstones and exercise DELETED reuse.
      m.set(k, v)
      cm.set(k, v)
      bm.set(k, v)
      assoc_set(model, k, v)
    }
    assert_eq(m.length(), model.length())
    assert_eq(m.length(), cm.length())
    assert_eq(m.length(), bm.length())
    assert_eq(m.is_empty(), model.length() == 0)
    assert_eq(cm.is_empty(), model.length() == 0)
    if step % 37 == 0 {
      for entry in model {
        assert_matches_models(m, cm, bm, model, entry.0)
        assert_eq(m.get(entry.0), Some(entry.1))
      }
      for _ in 0..<40 {
        let pk = keys[rng.index(keys.length())]
        assert_matches_models(m, cm, bm, model, pk)
      }
    }
  }
  for entry in model {
    assert_matches_models(m, cm, bm, model, entry.0)
  }
  for k in keys {
    assert_matches_models(m, cm, bm, model, k)
  }
}

///|
test "new capacity hints, negative clamping, and basic Int and String operations" {
  let capacities : Array[Int32] = [
    -100, -1, 0, 1, 14, 15, 16, 17, 63, 64, 65, 200,
  ]
  for cap in capacities {
    for simd in [false, true] {
      let m : @hashbrown.HashMap[Int32, String] = @hashbrown.HashMap::new(
        capacity=cap,
        simd~,
      )
      assert_true(m.is_empty())
      assert_eq(m.length(), 0)
      assert_eq(m.get(0), None)
      assert_false(m.contains(0))
      m.remove(0)
      assert_true(m.is_empty())
      let n = cap.max(0) + 40
      for i in 0..<n {
        m.set(i, "v" + i.to_string())
      }
      assert_eq(m.length(), n)
      assert_false(m.is_empty())
      for i in 0..<n {
        assert_eq(m.get(i), Some("v" + i.to_string()))
        assert_true(m.contains(i))
      }
      for i in 0..<n {
        m.set(i, "u" + i.to_string())
      }
      assert_eq(m.length(), n)
      for i in 0..<n {
        assert_eq(m.get(i), Some("u" + i.to_string()))
      }
      for i in 0..<n {
        if i % 2 == 0 {
          m.remove(i)
          m.remove(i)
        }
      }
      assert_eq(m.length(), n / 2)
      for i in 0..<n {
        if i % 2 == 0 {
          assert_eq(m.get(i), None)
          assert_false(m.contains(i))
        } else {
          assert_eq(m.get(i), Some("u" + i.to_string()))
        }
      }
      m.clear()
      assert_true(m.is_empty())
      assert_eq(m.length(), 0)
      assert_eq(m.get(1), None)
      for i in 0..<n {
        m.set(i, "again" + i.to_string())
      }
      assert_eq(m.length(), n)
      for i in 0..<n {
        assert_eq(m.get(i), Some("again" + i.to_string()))
      }
    }
  }
}

///|
test "Int extreme keys and String empty/unicode/long/equal-instance keys" {
  for simd in [false, true] {
    let ints : Array[Int32] = [
      0, -1, 1, 2, -2, 2147483647, -2147483648, 1073741824, -1073741824, 65536, -65536,
    ]
    let m : @hashbrown.HashMap[Int32, Int32] = @hashbrown.HashMap::new(simd~)
    for i in 0..<ints.length() {
      m.set(ints[i], i * 11)
    }
    assert_eq(m.length(), ints.length())
    for i in 0..<ints.length() {
      assert_eq(m.get(ints[i]), Some(i * 11))
      assert_true(m.contains(ints[i]))
    }
    let long_a = "prefix_".to_string() + "ab".repeat(200)
    let long_b = "prefix_ab" + "ab".repeat(199)
    assert_eq(long_a, long_b)
    assert_true(long_a != "prefix_" + "ab".repeat(201))
    let sm : @hashbrown.HashMap[String, Int32] = @hashbrown.HashMap::new(
      capacity=0,
      simd~,
    )
    let keys = [
      "", "a", "A", "0", " ", "héllo", "中文键", "🦀🔑", "hashbrown_0.17.2",
      long_a, long_b,
    ]
    for i in 0..<keys.length() {
      sm.set(keys[i], i + 100)
    }
    // long_a and long_b are distinct string instances with equal content.
    assert_eq(sm.length(), keys.length() - 1)
    assert_eq(sm.get(long_a), Some(keys.length() + 99))
    assert_eq(sm.get(long_b), Some(keys.length() + 99))
    assert_eq(sm.get(""), Some(100))
    assert_eq(sm.get("héllo"), Some(105))
    assert_eq(sm.get("中文键"), Some(106))
    assert_eq(sm.get("🦀🔑"), Some(107))
    assert_eq(sm.get("missing"), None)
    assert_false(sm.contains("missing"))
  }
}

///|
struct TestConstKey {
  id : Int32
}

///|
impl Hash for TestConstKey with fn hash_combine(self, hasher) {
  hasher.combine_int(self.id * 0)
}

///|
impl Hash for TestConstKey with fn hash(self) -> Int32 {
  self.id * 0
}

///|
impl Eq for TestConstKey with fn equal(self, other) -> Bool {
  self.id == other.id
}

///|
struct TestModKey {
  id : Int32
}

///|
impl Hash for TestModKey with fn hash_combine(self, hasher) {
  hasher.combine_int(self.id % 4)
}

///|
impl Hash for TestModKey with fn hash(self) -> Int32 {
  self.id % 4
}

///|
impl Eq for TestModKey with fn equal(self, other) -> Bool {
  self.id == other.id
}

///|
struct TestNegKey {
  id : Int32
}

///|
impl Hash for TestNegKey with fn hash_combine(self, hasher) {
  hasher.combine_int(-(self.id * 2) - 1)
}

///|
impl Hash for TestNegKey with fn hash(self) -> Int32 {
  -(self.id * 2) - 1
}

///|
impl Eq for TestNegKey with fn equal(self, other) -> Bool {
  self.id == other.id
}

///|
struct TestRawKey {
  raw : Int32
}

///|
impl Hash for TestRawKey with fn hash_combine(self, hasher) {
  hasher.combine_int(self.raw)
}

///|
impl Hash for TestRawKey with fn hash(self) -> Int32 {
  self.raw
}

///|
impl Eq for TestRawKey with fn equal(self, other) -> Bool {
  self.raw == other.raw
}

///|
test "randomized Int differential sequences against list model, core, and Map" {
  let keys : Array[Int32] = []
  for i in 0..<180 {
    keys.push(i * 3 - 100)
  }
  keys.push(2147483647)
  keys.push(-2147483648)
  for simd in [false, true] {
    for allow_clear in [false, true] {
      for seed in [11U, 2027U] {
        for cap in [0, 16, 100] {
          run_random_differential(
            keys,
            i => i * 7 + 1,
            seed,
            cap,
            simd,
            allow_clear,
          )
        }
      }
    }
  }
}

///|
test "randomized String differential sequences against list model, core, and Map" {
  let keys : Array[String] = []
  for i in 0..<180 {
    let suffix = if i % 3 == 0 { "_long_suffix_abcdef" } else { "" }
    keys.push("key_" + i.to_string() + suffix)
  }
  keys.push("")
  for simd in [false, true] {
    for allow_clear in [false, true] {
      for seed in [33U, 5555U] {
        for cap in [0, 32, 120] {
          run_random_differential(
            keys,
            i => "value_" + i.to_string(),
            seed,
            cap,
            simd,
            allow_clear,
          )
        }
      }
    }
  }
}

///|
test "500 constant-hash colliding keys shuffled with interleaved updates and removals" {
  for simd in [false, true] {
    for cap in [0, 1, 16] {
      let m = @hashbrown.HashMap::new(capacity=cap, simd~)
      let cm : @core_map.HashMap[TestConstKey, Int32] = @core_map.HashMap::HashMap(
        [],
        capacity=cap.max(0),
      )
      // Direct index model: model[id] = value or -1 if absent. Ids in 0..<2000.
      let model = Array::make(2000, 0)
      let rng = test_rng(0x1234ABCDU + cap.reinterpret_as_uint())
      let order : Array[Int32] = []
      for id in 0..<500 {
        order.push(id)
      }
      shuffle_ints(order, rng)
      for i in 0..<500 {
        let id = order[i]
        let k = TestConstKey::{ id, }
        m.set(k, id * 7 + 1)
        cm.set(k, id * 7 + 1)
        model[id] = id * 7 + 1
        assert_eq(m.length(), i + 1)
        assert_eq(cm.length(), i + 1)
        if i % 50 == 0 {
          for prev in 0..<i {
            assert_eq(
              m.get(TestConstKey::{ id: order[prev], }),
              Some(order[prev] * 7 + 1),
            )
          }
        }
      }
      assert_eq(m.length(), 500)
      assert_eq(cm.length(), 500)

      // Updates to existing equal keys never change length and never duplicate.
      shuffle_ints(order, rng)
      for round in 0..<500 {
        let id = order[round]
        m.set(TestConstKey::{ id, }, id * 2 + 3)
        cm.set(TestConstKey::{ id, }, id * 2 + 3)
        model[id] = id * 2 + 3
      }
      assert_eq(m.length(), 500)
      assert_eq(cm.length(), 500)

      // Shuffled removal order interleaved with new inserts and tombstone reuse.
      for i in 500..<1500 {
        order.push(i)
      }
      shuffle_ints(order, rng)
      for step in 0..<6000 {
        let id = order[rng.index(order.length())] + step % 3 * 100
        let k = TestConstKey::{ id, }
        if step % 3 == 0 {
          m.remove(k)
          cm.remove(k)
          model[id] = 0
        } else {
          let v = step * 13 + id + 1
          m.set(k, v)
          cm.set(k, v)
          model[id] = v
        }
        if step % 40 == 0 {
          let mut expected_size = 0
          for check_id in 0..<2000 {
            if model[check_id] > 0 {
              expected_size += 1
              assert_eq(
                m.get(TestConstKey::{ id: check_id, }),
                Some(model[check_id]),
              )
            }
          }
          assert_eq(m.length(), expected_size)
          assert_eq(cm.length(), expected_size)
        }
      }
      // Final full model check, then never-inserted keys miss through DELETED chains.
      for check_id in 0..<2000 {
        let expected = if model[check_id] > 0 {
          Some(model[check_id])
        } else {
          None
        }
        assert_eq(m.get(TestConstKey::{ id: check_id, }), expected)
        assert_eq(
          m.contains(TestConstKey::{ id: check_id, }),
          model[check_id] > 0,
        )
      }
      for probe in 5000..<5050 {
        let k = TestConstKey::{ id: probe, }
        assert_eq(m.get(k), None)
        assert_false(m.contains(k))
      }
    }
  }
}

///|
test "probe chain crosses groups of FULL and DELETED with no EMPTY lanes" {
  for simd in [false, true] {
    let m = @hashbrown.HashMap::new(capacity=20, simd~)
    for i in 0..<28 {
      m.set(TestConstKey::{ id: i, }, i * 10)
    }
    assert_eq(m.length(), 28)
    for i in 0..<10 {
      m.remove(TestConstKey::{ id: i, })
    }
    assert_eq(m.length(), 18)
    // Update late keys beyond tombstone slots: length must not grow.
    for i in 10..<28 {
      m.set(TestConstKey::{ id: i, }, i * 100)
      assert_eq(m.length(), 18)
      assert_eq(m.get(TestConstKey::{ id: i, }), Some(i * 100))
    }
    // Insert new keys reusing DELETED slots and crossing into later groups.
    for i in 28..<60 {
      m.set(TestConstKey::{ id: i, }, i * 10)
      assert_eq(m.get(TestConstKey::{ id: i, }), Some(i * 10))
    }
    // Updates on all 50 present keys must never duplicate keys.
    for round in 0..<5 {
      for i in 0..<60 {
        if i >= 10 {
          m.set(TestConstKey::{ id: i, }, round * 10000 + i)
        }
      }
      assert_eq(m.length(), 50)
      for i in 10..<60 {
        assert_eq(m.get(TestConstKey::{ id: i, }), Some(round * 10000 + i))
      }
    }
  }
}

///|
test "partial mod-4 hashes and always-negative hashes against indexed model" {
  for simd in [false, true] {
    for cap in [0, 32] {
      let m_mod = @hashbrown.HashMap::new(capacity=cap, simd~)
      let m_neg = @hashbrown.HashMap::new(capacity=cap, simd~)
      let model_mod = Array::make(1500, -1)
      let model_neg = Array::make(1500, -1)
      let rng = test_rng(0x42424242U + cap.reinterpret_as_uint())
      for step in 0..<5000 {
        let id = rng.index(1500)
        let v = step + 7
        if rng.next_u32() % 2U == 0U {
          m_mod.set(TestModKey::{ id, }, v)
          model_mod[id] = v
          m_neg.set(TestNegKey::{ id, }, v)
          model_neg[id] = v
        } else {
          m_mod.remove(TestModKey::{ id, })
          model_mod[id] = -1
          m_neg.remove(TestNegKey::{ id, })
          model_neg[id] = -1
        }
        if step % 50 == 0 {
          let mut size_mod = 0
          let mut size_neg = 0
          for j in 0..<1500 {
            if model_mod[j] >= 0 {
              size_mod += 1
              assert_eq(m_mod.get(TestModKey::{ id: j, }), Some(model_mod[j]))
              assert_true(m_mod.contains(TestModKey::{ id: j, }))
            } else {
              assert_eq(m_mod.get(TestModKey::{ id: j, }), None)
            }
            if model_neg[j] >= 0 {
              size_neg += 1
              assert_eq(m_neg.get(TestNegKey::{ id: j, }), Some(model_neg[j]))
              assert_true(m_neg.contains(TestNegKey::{ id: j, }))
            } else {
              assert_eq(m_neg.get(TestNegKey::{ id: j, }), None)
            }
          }
          assert_eq(m_mod.length(), size_mod)
          assert_eq(m_neg.length(), size_neg)
        }
      }
    }
  }
}

///|
test "wraparound hashes near end and start of table via public API" {
  for buckets in [16, 32, 64] {
    let mut cap = 0
    while true {
      // capacity_to_buckets formula (documented): find hint giving target buckets.
      let b = if cap <= 14 { 16 } else { (cap * 8 / 7).next_power_of_two() }
      if b == buckets {
        break
      }
      cap += 1
      if cap > 100000 {
        break
      }
    }
    let selected : Array[TestRawKey] = []
    let mask = buckets - 1
    for raw in 0..<200000 {
      if selected.length() >= 64 {
        break
      }
      let u = raw.reinterpret_as_uint()
      let mixed = (u * 0x9E3779B1U) ^ (u >> 16)
      let home = mixed.reinterpret_as_int() & mask
      if home >= buckets - 8 || home < 8 {
        selected.push(TestRawKey::{ raw, })
      }
    }
    assert_eq(selected.length(), 64)
    for simd in [false, true] {
      let m = @hashbrown.HashMap::new(capacity=cap, simd~)
      let model = Array::make(64, -1)
      let rng = test_rng(buckets.reinterpret_as_uint() * 123U)
      for step in 0..<1500 {
        let idx = rng.index(64)
        let k = selected[idx]
        if rng.next_u32() % 3U == 0U {
          m.remove(k)
          model[idx] = -1
        } else {
          m.set(k, step)
          model[idx] = step
        }
        if step % 15 == 0 {
          let mut expected_size = 0
          for j in 0..<64 {
            if model[j] >= 0 {
              expected_size += 1
              assert_eq(m.get(selected[j]), Some(model[j]))
              assert_true(m.contains(selected[j]))
            } else {
              assert_eq(m.get(selected[j]), None)
              assert_false(m.contains(selected[j]))
            }
          }
          assert_eq(m.length(), expected_size)
        }
      }
    }
  }
}

///|
test "copy deep-copies table storage and shallow-copies value references" {
  let shared : Array[Int32] = [1, 2, 3]
  let m : @hashbrown.HashMap[Int32, Array[Int32]] = @hashbrown.HashMap::new()
  m.set(1, shared)
  let c = m.copy()
  shared[0] = 42
  assert_eq(m.get(1), Some([42, 2, 3]))
  assert_eq(c.get(1), Some([42, 2, 3]))
  m.set(1, [9])
  assert_eq(c.get(1), Some([42, 2, 3]))
  assert_eq(m.get(1), Some([9]))

  for simd in [false, true] {
    let orig = @hashbrown.HashMap::new(capacity=0, simd~)
    for i in 0..<200 {
      orig.set(i, "orig_" + i.to_string())
    }
    for i in 0..<100 {
      orig.remove(i)
    }
    let clone = orig.copy()
    let clone2 = clone.copy()
    for i in 0..<400 {
      orig.set(i + 1000, "mut_" + i.to_string())
    }
    orig.remove(150)
    orig.clear()
    assert_true(orig.is_empty())
    assert_eq(orig.get(150), None)
    for i in 100..<200 {
      assert_eq(clone.get(i), Some("orig_" + i.to_string()))
      assert_eq(clone2.get(i), Some("orig_" + i.to_string()))
    }
    for i in 0..<100 {
      assert_eq(clone.get(i), None)
    }
    for i in 1000..<1400 {
      assert_eq(orig.get(i + 1000), None)
      assert_eq(clone.get(i), None)
    }
    clone.clear()
    assert_true(clone.is_empty())
    assert_eq(clone2.length(), 100)
  }
}

///|
test "repeated clear and refill cycles from size 0 with prior tombstones" {
  for simd in [false, true] {
    let m = @hashbrown.HashMap::new(capacity=0, simd~)
    for cycle in 0..<30 {
      let count = cycle * 17 + 5
      for i in 0..<count {
        m.set(i * 3 + cycle, i + cycle)
      }
      let remove_up_to = count * 3 / 4
      for i in 0..<remove_up_to {
        m.remove(i * 3 + cycle)
      }
      assert_eq(m.length(), count - remove_up_to)
      // Leave many tombstones, sometimes clear directly, sometimes empty all first.
      if cycle % 2 == 0 {
        for i in remove_up_to..<count {
          m.remove(i * 3 + cycle)
        }
        assert_eq(m.length(), 0)
        assert_true(m.is_empty())
      }
      m.clear()
      assert_true(m.is_empty())
      assert_eq(m.length(), 0)
      for i in 0..<count {
        assert_eq(m.get(i * 3 + cycle), None)
      }
      // Refill with different keys than before to force fresh placements and regrowth.
      for i in 0..<(count * 2) {
        m.set(10000 * (cycle + 1) + i, i)
      }
      assert_eq(m.length(), count * 2)
      for i in 0..<(count * 2) {
        assert_eq(m.get(10000 * (cycle + 1) + i), Some(i))
      }
      m.clear()
    }
  }
}
