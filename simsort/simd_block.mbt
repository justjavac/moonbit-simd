///|
/// Minimum input length at which duplicate-density sampling is used to pick
/// branchy versus branchless merge inner loops. Below this length merge passes
/// are tiny and sampling overhead is not repaid.
const DUP_SAMPLE_MIN_N : Int32 = 128

///|
/// Maximum distinct values allowed among 16 evenly spaced samples to classify
/// an input as duplicate-heavy (uses branchy merge inner loop in that case).
const DUP_SAMPLE_MAX_DISTINCT : Int32 = 10

///|
/// Sorts `full` elements (`full` a non-negative multiple of `b`) of `data`
/// starting at index `0` in consecutive full blocks of size `b` using the
/// straight-line `V128` networks `net_i32_b16/32/64/128`. Caller guarantees
/// `full <= data.length()`.
fn net_blocks_i32(data : Array[Int32], full : Int32, b : Int32) -> Unit {
  match b {
    16 => {
      let mut off = 0
      while off < full {
        net_i32_b16(data, off)
        off = off + 16
      }
    }
    32 => {
      let mut off = 0
      while off < full {
        net_i32_b32(data, off)
        off = off + 32
      }
    }
    64 => {
      let mut off = 0
      while off < full {
        net_i32_b64(data, off)
        off = off + 64
      }
    }
    _ => {
      let mut off = 0
      while off < full {
        net_i32_b128(data, off)
        off = off + 128
      }
    }
  }
}

///|
/// Unsigned `UInt32` analogue of `net_blocks_i32` using sign-flipped `V128`
/// networks (`net_u32_b16/32/64/128`). Caller guarantees `full` is a multiple
/// of `b` and `full <= data.length()`.
fn net_blocks_u32(data : Array[UInt32], full : Int32, b : Int32) -> Unit {
  match b {
    16 => {
      let mut off = 0
      while off < full {
        net_u32_b16(data, off)
        off = off + 16
      }
    }
    32 => {
      let mut off = 0
      while off < full {
        net_u32_b32(data, off)
        off = off + 32
      }
    }
    64 => {
      let mut off = 0
      while off < full {
        net_u32_b64(data, off)
        off = off + 64
      }
    }
    _ => {
      let mut off = 0
      while off < full {
        net_u32_b128(data, off)
        off = off + 128
      }
    }
  }
}

///|
/// Estimates heavy duplicate density from 16 evenly spaced samples: returns
/// `true` when at most `max_distinct` distinct values occur among the samples
/// (adapts merge branch style like upstream `get_pivot_smart` sample regimes).
/// Exits early once `distinct` exceeds `max_distinct` so uniform random inputs
/// pay minimal sampling cost. Caller guarantees `data.length() >= 16`.
fn sample_dup_i32(data : Array[Int32], max_distinct : Int32) -> Bool {
  let n = data.length()
  let delta = n / 16
  let s0 = Array::make(16, 0)
  let mut distinct = 0
  for i in 0..<16 {
    let v = data.unsafe_get(i * delta)
    s0[i] = v
    let mut seen = false
    for j in 0..<i {
      if s0.unsafe_get(j) == v {
        seen = true
        break
      }
    }
    if !seen {
      distinct = distinct + 1
      if distinct > max_distinct {
        return false
      }
    }
  }
  distinct <= max_distinct
}

///|
/// Unsigned `UInt32` analogue of `sample_dup_i32`. Caller guarantees
/// `data.length() >= 16` and `max_distinct >= 0`.
fn sample_dup_u32(data : Array[UInt32], max_distinct : Int32) -> Bool {
  let n = data.length()
  let delta = n / 16
  let s0 = Array::make(16, 0U)
  let mut distinct = 0
  for i in 0..<16 {
    let v = data.unsafe_get(i * delta)
    s0[i] = v
    let mut seen = false
    for j in 0..<i {
      if s0.unsafe_get(j) == v {
        seen = true
        break
      }
    }
    if !seen {
      distinct = distinct + 1
      if distinct > max_distinct {
        return false
      }
    }
  }
  distinct <= max_distinct
}

///|
/// Selects block size for `n` given tier upper bounds `t1_max < t2_max < t3_max`
/// and block sizes `b1..b4` (tier `i` uses `b_i` for `n < t_i_max`, last tier
/// for `n >= t3_max`). Pure integer comparison, computed once per sort call.
fn pick_block_size(
  n : Int32,
  t1_max : Int32,
  t2_max : Int32,
  t3_max : Int32,
  b1 : Int32,
  b2 : Int32,
  b3 : Int32,
  b4 : Int32,
) -> Int32 {
  if n < t1_max {
    b1
  } else if n < t2_max {
    b2
  } else if n < t3_max {
    b3
  } else {
    b4
  }
}

///|
/// Linear-memory `V128` `Int32` sorter: scalar insertion sort below `min_n`,
/// monotonic pre-check (reversing descending input in place), full-block
/// `V128` sorting networks of measured tier size `b` on `data[0, full)`, scalar
/// insertion sort for the remainder run `[full, n)`, and sentinel-free bottom-up
/// merge over runs of width `b` with sample-adaptive branch/cmov inner loop.
/// O(n log n) worst-case time; O(n) scratch only when merging (`b < n`).
fn simd_sort_i32_vec(
  data : Array[Int32],
  min_n : Int32,
  t1_max : Int32,
  t2_max : Int32,
  t3_max : Int32,
  b1 : Int32,
  b2 : Int32,
  b3 : Int32,
  b4 : Int32,
) -> Unit {
  let n = data.length()
  if n <= 1 {
    return
  }
  if n < min_n {
    insertion_sort_i32(data, 0, n)
    return
  }
  if order_check_i32(data) != 0 {
    return
  }
  let b = pick_block_size(n, t1_max, t2_max, t3_max, b1, b2, b3, b4)
  let full = n / b * b
  net_blocks_i32(data, full, b)
  if full < n {
    insertion_sort_i32(data, full, n)
  }
  let use_cmov = if n >= DUP_SAMPLE_MIN_N &&
    sample_dup_i32(data, DUP_SAMPLE_MAX_DISTINCT) {
    false
  } else {
    true
  }
  merge_runs_bottom_i32(data, n, b, use_cmov)
}

///|
/// Unsigned `UInt32` analogue of `simd_sort_i32_vec`: uses sign-flipped `V128`
/// block networks, unsigned `order_check_u32` / `insertion_sort_u32` / merge.
fn simd_sort_u32_vec(
  data : Array[UInt32],
  min_n : Int32,
  t1_max : Int32,
  t2_max : Int32,
  t3_max : Int32,
  b1 : Int32,
  b2 : Int32,
  b3 : Int32,
  b4 : Int32,
) -> Unit {
  let n = data.length()
  if n <= 1 {
    return
  }
  if n < min_n {
    insertion_sort_u32(data, 0, n)
    return
  }
  if order_check_u32(data) != 0 {
    return
  }
  let b = pick_block_size(n, t1_max, t2_max, t3_max, b1, b2, b3, b4)
  let full = n / b * b
  net_blocks_u32(data, full, b)
  if full < n {
    insertion_sort_u32(data, full, n)
  }
  let use_cmov = if n >= DUP_SAMPLE_MIN_N &&
    sample_dup_u32(data, DUP_SAMPLE_MAX_DISTINCT) {
    false
  } else {
    true
  }
  merge_runs_bottom_u32(data, n, b, use_cmov)
}
