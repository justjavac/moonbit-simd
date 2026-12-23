///|
/// Sorts `data` in place into ascending signed `Int32` order, returning `Unit`.
///
/// Order and non-stability: elements are ordered by signed `Int32` `<`, matching
/// core `Array[Int32].sort()` values. This function is NOT stable: sorting
/// networks and bottom-up merge here do not preserve the relative order of equal
/// elements (and the monotonic pre-check reverses descending runs in place).
/// For primitive `Int32` values with no satellite payload, reordering equal
/// integers is unobservable in the resulting array. Core `Array.sort()` on this
/// toolchain is also documented unstable; use `Array.stable_sort()` when sorting
/// keyed records where stability matters.
///
/// Mutation and ownership: mutates elements of the referenced `data` array in
/// place and returns `Unit`. Other references or views to the same `Array`
/// observe the sorted elements; no result array is allocated or returned.
/// Temporary scratch buffers for merging are discarded on return and never
/// retained in globals. The algorithm is reentrant across disjoint arrays.
///
/// Complexity and space: `O(n log n)` worst-case and average time on general
/// inputs; `O(n)` for non-decreasing input (returns after pre-check) and `O(n)`
/// for non-increasing input (pre-check reverses in place). Uses `O(1)` auxiliary
/// space for `n <= 16` in-place insertion sort and `O(n)` temporary space when
/// bottom-up merge passes allocate their ping-pong buffer; exact single-block
/// SIMD sorts (`n == b`) and `n <= 16` insertion-only scalar inputs allocate no
/// merge buffer.
///
/// `simd` and backend behavior:
/// - `native`: `simd=false` runs scalar insertion + bottom-up merge sort.
///   `simd=true` runs scalar sort below 32 elements (no vectors); at 32 or more
///   elements runs a scalar monotonic pre-check (returning via scalar path if
///   already monotonic, without vector network loops), then `V128` (`i32x4`)
///   sorting networks on full blocks (`32` on `[32, 64)`, `64` on `[64, 128)`,
///   `128` on `>= 128`), scalar insertion sort on the tail run `< b` elements,
///   and scalar sentinel-free bottom-up merge with sample-adaptive branchless
///   (`cmov`) or branchy inner loops. Native permutes avoid `i8x16_shuffle` and
///   `i8x16_swizzle` (SSE2 baseline without SSSE3) and use `i64x2` shifts and
///   64-bit lane packing.
/// - `wasm` (linear-memory WebAssembly): `simd=false` runs scalar sort.
///   `simd=true` runs scalar sort below 16 elements and above that uses Wasm
///   SIMD `i8x16.shuffle` and `i32x4.min_s`/`max_s` networks in block tiers `16`
///   on `[16, 32)`, `32` on `[32, 64)`, `64` on `[64, 128)`, `128` on `>= 128`,
///   followed by scalar tail insertion and scalar bottom-up merge.
/// - `wasm-gc` and `js`: `simd` is ignored; both `simd=true` and `simd=false`
///   execute the pure scalar insertion + bottom-up merge sort.
///
/// ```mbt check
/// test {
///   let a = [5, -1, 3, -2147483648, 2147483647, 0]
///   @simsort.sort(a)
///   assert_eq(a, [-2147483648, -1, 0, 3, 5, 2147483647])
///   @simsort.sort(a, simd=false)
///   assert_eq(a, [-2147483648, -1, 0, 3, 5, 2147483647])
/// }
/// ```
pub fn sort(data : Array[Int32], simd~ : Bool = true) -> Unit {
  sort_i32_dispatch(data, simd)
}

///|
/// Sorts `data` in place into ascending unsigned `UInt32` order, returning
/// `Unit`. Unsigned order compares strictly by unsigned magnitude:
/// `0U < 1U < 0x7FFFFFFFU < 0x80000000U < 0xFFFFFFFFU`, matching core
/// `Array[UInt32].sort()`.
///
/// Mutation, non-stability, complexity, and space semantics match `sort`
/// (in-place on `data`, returns `Unit`, non-stable contract though unobservable
/// for primitive integer values, `O(n log n)` general worst case and `O(n)`
/// monotonic pre-check path).
///
/// `simd` and backend behavior mirror `sort`: `simd=false` always runs scalar
/// unsigned merge sort comparing `UInt32` directly. `simd=true` uses vector
/// networks on `native` from 32 elements and on linear-memory `wasm` from 16
/// elements (and scalar pre-check / scalar short-input or fallback paths as in
/// `sort`): networks XOR the sign bit `0x80000000` in `V128` registers on load
/// and store so signed `i32x4` min/max order unsigned magnitudes exactly, while
/// tail insertion and merge compare `UInt32` unsigned directly. On `wasm-gc`
/// and `js`, `simd=true` falls back to scalar unsigned merge sort.
///
/// ```mbt check
/// test {
///   let u = [0xFFFFFFFFU, 0U, 0x80000000U, 1U, 0x7FFFFFFFU]
///   @simsort.sort_u32(u)
///   assert_eq(u, [0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU])
/// }
/// ```
pub fn sort_u32(data : Array[UInt32], simd~ : Bool = true) -> Unit {
  sort_u32_dispatch(data, simd)
}
