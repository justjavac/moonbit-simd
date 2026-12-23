# hashbrown quick checks

```mbt check
///|
test "basic insert, overwrite, lookup, and remove" {
  let map : @hashbrown.HashMap[String, Int32] = @hashbrown.HashMap::new(
    capacity=32,
  )
  map.set("alpha", 1)
  map.set("beta", 2)
  map.set("alpha", 3)
  assert_eq(map.length(), 2)
  assert_eq(map.get("alpha"), Some(3))
  assert_true(map.contains("beta"))
  map.remove("beta")
  assert_false(map.contains("beta"))
  assert_eq(map.length(), 1)
}
```

```mbt check
///|
test "copy and clear have independent table storage" {
  let map : @hashbrown.HashMap[Int32, Int32] = @hashbrown.HashMap::new(
    simd=false,
  )
  for i in 0..<100 {
    map.set(i, i * 2)
  }
  let copy = map.copy()
  map.clear()
  assert_true(map.is_empty())
  assert_eq(copy.length(), 100)
  assert_eq(copy.get(99), Some(198))
}
```
