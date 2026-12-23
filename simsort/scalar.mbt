///|
/// Insertion sort for `data[start, end)` in signed `Int32` ascending order.
/// Shifts elements rather than swapping so sorted and nearly sorted runs do
/// minimal writes. Caller guarantees `0 <= start <= end <= data.length()`.
fn insertion_sort_i32(data : Array[Int32], start : Int32, end : Int32) -> Unit {
  for i in (start + 1)..<end {
    let v = data.unsafe_get(i)
    if v < data.unsafe_get(i - 1) {
      let mut j = i
      while j > start {
        let prev = data.unsafe_get(j - 1)
        if prev <= v {
          break
        }
        data.unsafe_set(j, prev)
        j = j - 1
      }
      data.unsafe_set(j, v)
    }
  }
}

///|
/// Insertion sort for `data[start, end)` in `UInt32` unsigned ascending order.
/// Caller guarantees `0 <= start <= end <= data.length()`.
fn insertion_sort_u32(data : Array[UInt32], start : Int32, end : Int32) -> Unit {
  for i in (start + 1)..<end {
    let v = data.unsafe_get(i)
    if v < data.unsafe_get(i - 1) {
      let mut j = i
      while j > start {
        let prev = data.unsafe_get(j - 1)
        if prev <= v {
          break
        }
        data.unsafe_set(j, prev)
        j = j - 1
      }
      data.unsafe_set(j, v)
    }
  }
}

///|
/// Copies `src[start, end)` to `dst[start, end)`. Caller guarantees capacity.
fn copy_range_i32(
  src : Array[Int32],
  dst : Array[Int32],
  start : Int32,
  end : Int32,
) -> Unit {
  for i in start..<end {
    dst.unsafe_set(i, src.unsafe_get(i))
  }
}

///|
/// Copies `src[start, end)` to `dst[start, end)`. Caller guarantees capacity.
fn copy_range_u32(
  src : Array[UInt32],
  dst : Array[UInt32],
  start : Int32,
  end : Int32,
) -> Unit {
  for i in start..<end {
    dst.unsafe_set(i, src.unsafe_get(i))
  }
}

///|
/// Scans `data` in scalar `Int32` order for monotonic structure: returns `1`
/// when already non-decreasing, `2` when non-increasing (after reversing `data`
/// in place so it becomes non-decreasing), and `0` for general unsorted data.
/// Uses one local `prev` register per step and exits on the first violation,
/// so random inputs cost only a few loads while sorted/reversed inputs cost a
/// single linear pass.
fn order_check_i32(data : Array[Int32]) -> Int32 {
  let n = data.length()
  if n <= 1 {
    return 1
  }
  let mut prev = data.unsafe_get(0)
  let mut i = 1
  while i < n {
    let cur = data.unsafe_get(i)
    if cur < prev {
      break
    }
    prev = cur
    i = i + 1
  }
  if i == n {
    return 1
  }
  if data.unsafe_get(0) > data.unsafe_get(n - 1) {
    let mut prev_d = data.unsafe_get(0)
    let mut j = 1
    while j < n {
      let cur_d = data.unsafe_get(j)
      if cur_d > prev_d {
        break
      }
      prev_d = cur_d
      j = j + 1
    }
    if j == n {
      for k in 0..<(n / 2) {
        let r = n - 1 - k
        let t = data.unsafe_get(k)
        data.unsafe_set(k, data.unsafe_get(r))
        data.unsafe_set(r, t)
      }
      return 2
    }
  }
  0
}

///|
/// `UInt32` unsigned analogue of `order_check_i32`: checks non-decreasing or
/// non-increasing unsigned order (reversing in place for descending input).
fn order_check_u32(data : Array[UInt32]) -> Int32 {
  let n = data.length()
  if n <= 1 {
    return 1
  }
  let mut prev = data.unsafe_get(0)
  let mut i = 1
  while i < n {
    let cur = data.unsafe_get(i)
    if cur < prev {
      break
    }
    prev = cur
    i = i + 1
  }
  if i == n {
    return 1
  }
  if data.unsafe_get(0) > data.unsafe_get(n - 1) {
    let mut prev_d = data.unsafe_get(0)
    let mut j = 1
    while j < n {
      let cur_d = data.unsafe_get(j)
      if cur_d > prev_d {
        break
      }
      prev_d = cur_d
      j = j + 1
    }
    if j == n {
      for k in 0..<(n / 2) {
        let r = n - 1 - k
        let t = data.unsafe_get(k)
        data.unsafe_set(k, data.unsafe_get(r))
        data.unsafe_set(r, t)
      }
      return 2
    }
  }
  0
}

///|
/// Sentinel-free bottom-up merge pass over adjacent sorted runs of `width`
/// elements in `src` into `dst`. Uses only index bounds (`a < left_end` and
/// `b < right_end`), never sentinel values, so duplicates and `MIN_VALUE` /
/// `MAX_VALUE` extremes merge exactly. `use_cmov` selects the branchless inner
/// loop outside the inner step body (fewer data-dependent branch mispredictions
/// on random keys) versus the branchy loop (faster on strongly predicted runs).
/// Returns `true` when every run boundary in `src` is already non-decreasing
/// (equivalently `src` is already globally sorted, so `dst` is an exact sorted
/// copy). Caller guarantees `src` and `dst` both have length `n` and `width >= 1`.
fn merge_pass_i32(
  src : Array[Int32],
  dst : Array[Int32],
  n : Int32,
  width : Int32,
  use_cmov : Bool,
) -> Bool {
  let mut all_ordered = true
  let mut b = width
  while b < n {
    if src.unsafe_get(b - 1) > src.unsafe_get(b) {
      all_ordered = false
      break
    }
    b = if width >= n - b { n } else { b + width }
  }
  let mut i = 0
  while i < n {
    let left_end = if width >= n - i { n } else { i + width }
    if left_end >= n {
      copy_range_i32(src, dst, i, n)
      break
    }
    let right_end = if width >= n - left_end { n } else { left_end + width }
    if src.unsafe_get(left_end - 1) <= src.unsafe_get(left_end) {
      copy_range_i32(src, dst, i, right_end)
    } else {
      let mut a = i
      let mut b = left_end
      let mut k = i
      if use_cmov {
        while a < left_end && b < right_end {
          let va = src.unsafe_get(a)
          let vb = src.unsafe_get(b)
          let take_b = vb < va
          dst.unsafe_set(k, if take_b { vb } else { va })
          a = a + (if take_b { 0 } else { 1 })
          b = b + (if take_b { 1 } else { 0 })
          k = k + 1
        }
      } else {
        while a < left_end && b < right_end {
          let va = src.unsafe_get(a)
          let vb = src.unsafe_get(b)
          if vb < va {
            dst.unsafe_set(k, vb)
            b = b + 1
          } else {
            dst.unsafe_set(k, va)
            a = a + 1
          }
          k = k + 1
        }
      }
      while a < left_end {
        dst.unsafe_set(k, src.unsafe_get(a))
        a = a + 1
        k = k + 1
      }
      while b < right_end {
        dst.unsafe_set(k, src.unsafe_get(b))
        b = b + 1
        k = k + 1
      }
    }
    i = right_end
  }
  all_ordered
}

///|
/// Unsigned `UInt32` analogue of `merge_pass_i32`, merging sorted runs into
/// `dst` without sentinels in `UInt32` unsigned order.
fn merge_pass_u32(
  src : Array[UInt32],
  dst : Array[UInt32],
  n : Int32,
  width : Int32,
  use_cmov : Bool,
) -> Bool {
  let mut all_ordered = true
  let mut b = width
  while b < n {
    if src.unsafe_get(b - 1) > src.unsafe_get(b) {
      all_ordered = false
      break
    }
    b = if width >= n - b { n } else { b + width }
  }
  let mut i = 0
  while i < n {
    let left_end = if width >= n - i { n } else { i + width }
    if left_end >= n {
      copy_range_u32(src, dst, i, n)
      break
    }
    let right_end = if width >= n - left_end { n } else { left_end + width }
    if src.unsafe_get(left_end - 1) <= src.unsafe_get(left_end) {
      copy_range_u32(src, dst, i, right_end)
    } else {
      let mut a = i
      let mut b = left_end
      let mut k = i
      if use_cmov {
        while a < left_end && b < right_end {
          let va = src.unsafe_get(a)
          let vb = src.unsafe_get(b)
          let take_b = vb < va
          dst.unsafe_set(k, if take_b { vb } else { va })
          a = a + (if take_b { 0 } else { 1 })
          b = b + (if take_b { 1 } else { 0 })
          k = k + 1
        }
      } else {
        while a < left_end && b < right_end {
          let va = src.unsafe_get(a)
          let vb = src.unsafe_get(b)
          if vb < va {
            dst.unsafe_set(k, vb)
            b = b + 1
          } else {
            dst.unsafe_set(k, va)
            a = a + 1
          }
          k = k + 1
        }
      }
      while a < left_end {
        dst.unsafe_set(k, src.unsafe_get(a))
        a = a + 1
        k = k + 1
      }
      while b < right_end {
        dst.unsafe_set(k, src.unsafe_get(b))
        b = b + 1
        k = k + 1
      }
    }
    i = right_end
  }
  all_ordered
}

///|
/// Bottom-up merge over pre-sorted runs of `width` elements starting at `0`
/// inside `[0, n)`: each run `m` is `data[m * width, min((m + 1) * width, n))`
/// and is already sorted. Ping-pongs one temporary `Array[Int32]` buffer with
/// `data` and guarantees the final sorted result resides in `data`.
fn merge_runs_bottom_i32(
  data : Array[Int32],
  n : Int32,
  width : Int32,
  use_cmov : Bool,
) -> Unit {
  if width >= n {
    return
  }
  let buf : Array[Int32] = Array::make(n, 0)
  let mut from = data
  let mut to = buf
  let mut in_buf = false
  let mut w = width
  while w < n {
    let ordered = merge_pass_i32(from, to, n, w, use_cmov)
    let tmp = from
    from = to
    to = tmp
    in_buf = !in_buf
    if ordered {
      break
    }
    w = if w > n / 2 { n } else { w * 2 }
  }
  if in_buf {
    copy_range_i32(buf, data, 0, n)
  }
}

///|
/// Unsigned `UInt32` analogue of `merge_runs_bottom_i32` over pre-sorted runs
/// of `width` elements in `UInt32` unsigned order.
fn merge_runs_bottom_u32(
  data : Array[UInt32],
  n : Int32,
  width : Int32,
  use_cmov : Bool,
) -> Unit {
  if width >= n {
    return
  }
  let buf : Array[UInt32] = Array::make(n, 0U)
  let mut from = data
  let mut to = buf
  let mut in_buf = false
  let mut w = width
  while w < n {
    let ordered = merge_pass_u32(from, to, n, w, use_cmov)
    let tmp = from
    from = to
    to = tmp
    in_buf = !in_buf
    if ordered {
      break
    }
    w = if w > n / 2 { n } else { w * 2 }
  }
  if in_buf {
    copy_range_u32(buf, data, 0, n)
  }
}

///|
/// Pure scalar `Int32` sort used for `simd=false` and scalar fallbacks:
/// insertion sort on arrays up to 16 elements and on initial runs of 16
/// elements, then iterative bottom-up merge sort with branchless inner merge,
/// natural-run early exit, and monotonic pre-check (reversing descending input
/// in place). O(n log n) worst-case time, O(n) temporary buffer for `n > 16`,
/// no core sort calls and no SIMD intrinsics.
fn scalar_sort_i32(data : Array[Int32]) -> Unit {
  let n = data.length()
  if n <= 1 {
    return
  }
  let run : Int32 = 16
  if n <= run {
    insertion_sort_i32(data, 0, n)
    return
  }
  if order_check_i32(data) != 0 {
    return
  }
  let mut start = 0
  while start < n {
    let end = if start + run < n { start + run } else { n }
    insertion_sort_i32(data, start, end)
    start = start + run
  }
  merge_runs_bottom_i32(data, n, run, true)
}

///|
/// Pure scalar `UInt32` sort (`UInt32` unsigned order) mirroring
/// `scalar_sort_i32`: insertion sort up to 16 elements and for initial runs,
/// monotonic unsigned pre-check, then bottom-up merge sort with one temporary
/// `Array[UInt32]` buffer. O(n log n) worst case, no SIMD, no core `.sort()`.
fn scalar_sort_u32(data : Array[UInt32]) -> Unit {
  let n = data.length()
  if n <= 1 {
    return
  }
  let run : Int32 = 16
  if n <= run {
    insertion_sort_u32(data, 0, n)
    return
  }
  if order_check_u32(data) != 0 {
    return
  }
  let mut start = 0
  while start < n {
    let end = if start + run < n { start + run } else { n }
    insertion_sort_u32(data, start, end)
    start = start + run
  }
  merge_runs_bottom_u32(data, n, run, true)
}
