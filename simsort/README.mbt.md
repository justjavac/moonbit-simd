# simsort checked examples

In-place ascending signed `Int32` sort on the original array reference:

```mbt check
///|
test "sort Int32 in place" {
  let data = [9, -3, 0, -0x80000000, 5, 0x7FFFFFFF]
  @simsort.sort(data)
  assert_eq(data, [-0x80000000, -3, 0, 5, 9, 0x7FFFFFFF])
}
```

Unsigned `UInt32` order across the sign-bit boundary, with scalar `simd=false`:

```mbt check
///|
test "sort UInt32 unsigned magnitude order" {
  let data = [0xFFFFFFFFU, 0x80000000U, 0U, 0x7FFFFFFFU, 1U]
  @simsort.sort_u32(data, simd=false)
  assert_eq(data, [0U, 1U, 0x7FFFFFFFU, 0x80000000U, 0xFFFFFFFFU])
}
```
