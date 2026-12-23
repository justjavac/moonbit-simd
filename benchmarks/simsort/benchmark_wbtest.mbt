///|
/// Case-name contract (exactly four colon-separated fields):
/// `<workload>:<implementation>:<size>:<param>`.
/// - `<workload>`: `random` (uniform random `Int32` bit patterns), `sorted`
///   (ascending `k = 0..size-1`), `rev` (descending `size-1-k`), `dups` (16
///   distinct values `0..15`), `u32-random` (uniform random `UInt32`), or
///   `u32-rev` (descending unsigned `0xFFFFFFFFU - k`).
/// - `<size>`: number of array elements sorted per timed call (32, 256, 4096,
///   65536 for the four `Int32` distributions; 32, 4096, 65536 for `u32-random`
///   and `u32-rev`). Total workloads = 16 + 6 = 22; 3 implementations give
///   66 cases per backend.
/// - `<param>`: fixed integer `0` placeholder for sort workloads (no offset
///   or secondary parameter; array views are whole arrays).
/// - `<implementation>`: `own-scalar` (`simd=false`), `own-simd` (`simd=true`),
///   `core` (core `Array.sort()`).
/// Every timed callback allocates a fresh `Array` copy via `fresh_copy(src)`
/// from the same unsorted prepared `src` (never sorted in place) and then runs
/// the in-place sort on that copy, keeping it with `bench.keep`. All three
/// labels therefore measure the identical fresh-copy cost plus their sort.
/// Set `SIMSORT_BENCHMARK_REVERSE=1` to reverse implementation measurement
/// order per workload without changing any case names.

///|
/// Creates a fresh `Array` of the same length with elements copied from `src`.
/// `src` is non-empty for all benchmark workloads. Identical for every label.
fn[T] fresh_copy(src : Array[T]) -> Array[T] {
  let n = src.length()
  let out = Array::make(n, src.unsafe_get(0))
  for i in 1..<n {
    out.unsafe_set(i, src.unsafe_get(i))
  }
  out
}

///|
/// Deterministic 32-bit xorshift PRNG state for reproducible workload data.
fn next_rand(state : Array[UInt32]) -> UInt32 {
  let mut x = state[0]
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  state[0] = x
  x
}

///|
/// Builds the 16 `Int32` workloads: `random`, `sorted`, `rev`, `dups` at sizes
/// 32, 256, 4096, 65536 in a fixed deterministic order.
fn workloads_i32() -> Array[(String, Array[Int32])] {
  let state = [0x9E3779B9U]
  let out : Array[(String, Array[Int32])] = []
  for size in [32, 256, 4096, 65536] {
    let random_src = Array::makei(size, _ => {
      next_rand(state).reinterpret_as_int()
    })
    out.push(("random", random_src))
    out.push(("sorted", Array::makei(size, i => i)))
    out.push(("rev", Array::makei(size, i => size - 1 - i)))
    out.push(
      (
        "dups",
        Array::makei(size, _ => (next_rand(state) % 16U).reinterpret_as_int()),
      ),
    )
  }
  out
}

///|
/// Builds the 6 `UInt32` workloads: `u32-random` and `u32-rev` at sizes 32,
/// 4096, 65536 in a fixed deterministic order.
fn workloads_u32() -> Array[(String, Array[UInt32])] {
  let state = [0x85EBCA6BU]
  let out : Array[(String, Array[UInt32])] = []
  for size in [32, 4096, 65536] {
    out.push(("u32-random", Array::makei(size, _ => next_rand(state))))
    out.push(
      (
        "u32-rev",
        Array::makei(size, i => 0xFFFFFFFFU - i.reinterpret_as_uint()),
      ),
    )
  }
  out
}

///|
/// Returns fixed implementation labels and their sort adapters for `Int32`.
/// Each adapter sorts an already fresh-copied `Array` in place.
fn runners_i32() -> (Array[String], Array[(Array[Int32]) -> Unit]) {
  (
    ["own-scalar", "own-simd", "core"],
    [
      fn(arr) { @simsort.sort(arr, simd=false) },
      fn(arr) { @simsort.sort(arr, simd=true) },
      fn(arr) { arr.sort() },
    ],
  )
}

///|
/// Returns fixed implementation labels and their sort adapters for `UInt32`.
/// Each adapter sorts an already fresh-copied `Array` in place.
fn runners_u32() -> (Array[String], Array[(Array[UInt32]) -> Unit]) {
  (
    ["own-scalar", "own-simd", "core"],
    [
      fn(arr) { @simsort.sort_u32(arr, simd=false) },
      fn(arr) { @simsort.sort_u32(arr, simd=true) },
      fn(arr) { arr.sort() },
    ],
  )
}

///|
/// Verifies all adapters on every workload against core `Array.sort()` without
/// mutating `src`, checking on all supported backends.
fn verify_all_adapters() -> Unit raise {
  let (labels, runs) = runners_i32()
  for (wname, src) in workloads_i32() {
    let original = fresh_copy(src)
    let expected = fresh_copy(src)
    expected.sort()
    for i in 0..<runs.length() {
      let c = fresh_copy(src)
      runs[i](c)
      assert_eq(c, expected, msg="\{wname} \{src.length()} \{labels[i]}")
    }
    assert_eq(src, original)
  }
  let (ulabels, uruns) = runners_u32()
  for (wname, src) in workloads_u32() {
    let original = fresh_copy(src)
    let expected = fresh_copy(src)
    expected.sort()
    for i in 0..<uruns.length() {
      let c = fresh_copy(src)
      uruns[i](c)
      assert_eq(c, expected, msg="\{wname} \{src.length()} \{ulabels[i]}")
    }
    assert_eq(src, original)
  }
}

///|
test "simsort adapters agree on benchmark workloads" {
  verify_all_adapters()
}

///|
test "bench simsort public APIs" (bench : @bench.T) {
  let reversed = @env.get_env_var("SIMSORT_BENCHMARK_REVERSE") == Some("1")
  let (labels_i, runs_i) = runners_i32()
  let (labels_u, runs_u) = runners_u32()
  for (wname, src) in workloads_i32() {
    let expected = fresh_copy(src)
    expected.sort()
    for run in runs_i {
      let c = fresh_copy(src)
      run(c)
      assert_eq(c, expected)
    }
    for i in 0..<labels_i.length() {
      let idx = if reversed { labels_i.length() - 1 - i } else { i }
      let label = labels_i[idx]
      let run = runs_i[idx]
      let size = src.length()
      let name = "\{wname}:\{label}:\{size}:0"
      bench.bench(name~, () => {
        let arr = fresh_copy(src)
        run(arr)
        bench.keep(arr)
      })
    }
  }
  for (wname, src) in workloads_u32() {
    let expected = fresh_copy(src)
    expected.sort()
    for run in runs_u {
      let c = fresh_copy(src)
      run(c)
      assert_eq(c, expected)
    }
    for i in 0..<labels_u.length() {
      let idx = if reversed { labels_u.length() - 1 - i } else { i }
      let label = labels_u[idx]
      let run = runs_u[idx]
      let size = src.length()
      let name = "\{wname}:\{label}:\{size}:0"
      bench.bench(name~, () => {
        let arr = fresh_copy(src)
        run(arr)
        bench.keep(arr)
      })
    }
  }
  println("BENCHMARK_RESULTS " + bench.dump_summaries())
}
