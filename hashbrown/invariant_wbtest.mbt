// White-box storage invariants, independent probe-chain reference models,
// SIMD/scalar parity, and tombstone/rehash policy checks.

///|
/// Checks all structural invariants of a `HashMap` and optionally looks up
/// every live entry through public `get`/`contains`.
fn[K : Hash + Eq, V : Eq + Debug] assert_table_invariants(
  m : HashMap[K, V],
  check_all_lookups : Bool,
) -> Unit raise {
  assert_true(m.buckets >= 16)
  assert_eq(m.buckets & (m.buckets - 1), 0)
  assert_eq(m.bucket_mask, m.buckets - 1)
  assert_eq(m.growth_limit, m.buckets / 8 * 7)
  assert_eq(m.ctrl.length(), m.buckets + 16)
  assert_eq(m.slots.length(), m.buckets)
  assert_eq(m.length(), m.size)
  assert_eq(m.is_empty(), m.size == 0)
  assert_eq(m.growth_left(), m.growth_limit - (m.size + m.tombstones))
  assert_true(m.size >= 0)
  assert_true(m.tombstones >= 0)
  assert_true(m.size + m.tombstones <= m.growth_limit)
  assert_true(m.growth_left() >= 0)
  let mut full_count = 0
  let mut deleted_count = 0
  for i in 0..<m.buckets {
    let c = m.ctrl[i]
    let is_empty_or_deleted = c == TAG_EMPTY || c == TAG_DELETED
    assert_true(tag_is_full(c) || is_empty_or_deleted)
    assert_eq(m.slots[i] is None, is_empty_or_deleted)
    assert_eq(!tag_is_full(c), is_empty_or_deleted)
    if tag_is_full(c) {
      full_count += 1
      assert_true(c <= TAG_FULL_MASK)
    } else if c == TAG_DELETED {
      deleted_count += 1
    }
    if check_all_lookups {
      if m.slots[i] is Some((k, v)) {
        assert_eq(m.get(k), Some(v))
        assert_true(m.contains(k))
      }
    }
  }
  assert_eq(full_count, m.size)
  assert_eq(deleted_count, m.tombstones)
  for i in 0..<GROUP_WIDTH {
    assert_eq(m.ctrl[m.buckets + i], m.ctrl[i])
  }
}

///|
/// Compares full table storage (`buckets`, sizes, `ctrl`, `slots`) of two maps.
fn[K : Eq, V : Eq] same_table_storage(
  a : HashMap[K, V],
  b : HashMap[K, V],
) -> Bool {
  if a.buckets != b.buckets ||
    a.bucket_mask != b.bucket_mask ||
    a.size != b.size ||
    a.tombstones != b.tombstones ||
    a.growth_limit != b.growth_limit {
    return false
  }
  for i in 0..<(a.buckets + GROUP_WIDTH) {
    if a.ctrl[i] != b.ctrl[i] {
      return false
    }
  }
  for i in 0..<a.buckets {
    match (a.slots[i], b.slots[i]) {
      (None, None) => ()
      (Some((ka, va)), Some((kb, vb))) =>
        if ka != kb || va != vb {
          return false
        }
      _ => return false
    }
  }
  true
}

///|
/// Finds `key` in a linear association-list model, returning index or `-1`.
fn model_index(model : Array[(Int32, Int32)], key : Int32) -> Int32 {
  for i in 0..<model.length() {
    if model[i].0 == key {
      return i
    }
  }
  -1
}

///|
/// Gets `key` from a linear association-list model.
fn model_get(model : Array[(Int32, Int32)], key : Int32) -> Int32? {
  let i = model_index(model, key)
  if i >= 0 {
    Some(model[i].1)
  } else {
    None
  }
}

///|
/// Inserts or updates `key` in a linear association-list model.
fn model_set(model : Array[(Int32, Int32)], key : Int32, value : Int32) -> Unit {
  let i = model_index(model, key)
  if i >= 0 {
    model[i] = (key, value)
  } else {
    model.push((key, value))
  }
}

///|
/// Removes `key` from a linear association-list model.
fn model_remove(model : Array[(Int32, Int32)], key : Int32) -> Unit {
  let i = model_index(model, key)
  if i >= 0 {
    model.remove(i) |> ignore
  }
}

///|
/// Independent reference `find_inner` reading logical wrapped buckets directly
/// (checks all 16 group lanes for tag+key match before testing group `EMPTY`).
fn[K : Eq, V] ref_find_bucket(
  m : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
) -> Int32 {
  for pos = home & m.bucket_mask, stride = 0 {
    for lane in 0..<16 {
      let idx = (pos + lane) & m.bucket_mask
      if m.ctrl[idx] == tag && tag_is_full(m.ctrl[idx]) {
        if m.slots[idx] is Some((stored_key, _)) && stored_key == key {
          return idx
        }
      }
    }
    let mut has_empty = false
    for lane in 0..<16 {
      let idx = (pos + lane) & m.bucket_mask
      if m.ctrl[idx] == TAG_EMPTY {
        has_empty = true
      }
    }
    if has_empty {
      break -1
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & m.bucket_mask, next_stride
  }
}

///|
/// Independent reference for first `EMPTY`/`DELETED` insertion slot along
/// `probe_seq` using logical wrapped bucket reads in ascending lane order.
fn[K, V] ref_find_insert_slot(m : HashMap[K, V], home : Int32) -> Int32 {
  for pos = home & m.bucket_mask, stride = 0 {
    let mut found_slot = -1
    for lane in 0..<16 {
      let idx = (pos + lane) & m.bucket_mask
      if !tag_is_full(m.ctrl[idx]) {
        found_slot = idx
        break
      }
    }
    if found_slot >= 0 {
      break found_slot
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & m.bucket_mask, next_stride
  }
}

///|
/// Independent reference for upstream `find_or_find_insert_index_inner`
/// semantics returning `index` (found) or `-index - 1` (free insertion slot).
fn[K : Eq, V] ref_find_or_insert(
  m : HashMap[K, V],
  key : K,
  tag : Byte,
  home : Int32,
) -> Int32 {
  let mut insert_index = -1
  for pos = home & m.bucket_mask, stride = 0 {
    for lane in 0..<16 {
      let idx = (pos + lane) & m.bucket_mask
      if m.ctrl[idx] == tag && tag_is_full(m.ctrl[idx]) {
        if m.slots[idx] is Some((stored_key, _)) && stored_key == key {
          return idx
        }
      }
    }
    if insert_index < 0 {
      for lane in 0..<16 {
        let idx = (pos + lane) & m.bucket_mask
        if !tag_is_full(m.ctrl[idx]) {
          insert_index = idx
          break
        }
      }
    }
    let mut has_empty = false
    for lane in 0..<16 {
      let idx = (pos + lane) & m.bucket_mask
      if m.ctrl[idx] == TAG_EMPTY {
        has_empty = true
      }
    }
    if insert_index >= 0 && has_empty {
      break -insert_index - 1
    }
    let next_stride = stride + GROUP_WIDTH
    continue (pos + next_stride) & m.bucket_mask, next_stride
  }
}

///|
test "triangular probe_seq visits every group alignment position once before repeating" {
  for buckets in [16, 32, 64, 128, 1024] {
    let group_count = buckets / GROUP_WIDTH
    for
      home in [
        0,
        1,
        7,
        15,
        16,
        17,
        buckets - 1,
        buckets - 2,
        buckets - 15,
        buckets - 16,
      ] {
      let start = home & (buckets - 1)
      let seen = FixedArray::make(buckets, false)
      let mut pos = start
      let mut stride = 0
      let mut distinct = 0
      for _ in 0..<group_count {
        assert_true(pos >= 0 && pos < buckets)
        assert_eq(((pos - start) % GROUP_WIDTH + GROUP_WIDTH) % GROUP_WIDTH, 0)
        assert_false(seen[pos])
        seen[pos] = true
        distinct += 1
        stride += GROUP_WIDTH
        pos = (pos + stride) & (buckets - 1)
      }
      assert_eq(distinct, group_count)
      for p in 0..<buckets {
        if (p - start) % GROUP_WIDTH == 0 {
          assert_true(seen[p])
        }
      }
    }
  }
}

///|
/// Checks scalar and dispatched internal probe results against independent
/// reference functions on every backend.
fn check_scalar_probe_refs(m : HashMap[Int32, Int32]) -> Unit raise {
  for home in 0..<m.buckets {
    assert_eq(m.find_insert_index_scalar(home), ref_find_insert_slot(m, home))
    assert_eq(
      m.find_insert_index_dispatch(home, false),
      ref_find_insert_slot(m, home),
    )
    assert_eq(
      m.find_insert_index_dispatch(home, true),
      ref_find_insert_slot(m, home),
    )
  }
  for probe in 0..<200 {
    let key = (probe * 7 + 3) % 450
    let mixed = hash_key(key)
    let tag = tag_of_hash(mixed)
    let home = home_of_hash(mixed, m.bucket_mask)
    let expected_find = ref_find_bucket(m, key, tag, home)
    assert_eq(m.find_bucket_scalar(key, tag, home), expected_find)
    assert_eq(m.find_bucket_dispatch(key, tag, home, true), expected_find)
    assert_eq(m.find_bucket_dispatch(key, tag, home, false), expected_find)
    let expected_foi = ref_find_or_insert(m, key, tag, home)
    assert_eq(m.find_or_insert_scalar(key, tag, home), expected_foi)
    assert_eq(m.find_or_insert_dispatch(key, tag, home, true), expected_foi)
    assert_eq(m.find_or_insert_dispatch(key, tag, home, false), expected_foi)
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn check_simd_probe_parity(m : HashMap[Int32, Int32]) -> Unit raise {
  let tags : Array[Byte] = [0x00, 0x7F, 0x80, 0xFF]
  for home in 0..<m.buckets {
    for tag in tags {
      assert_eq(
        group_match_byte_simd(@simd.v128_load(m.ctrl, home), tag),
        group_match_byte_scalar(m.ctrl, home, tag),
      )
    }
    assert_eq(
      group_match_empty_simd(@simd.v128_load(m.ctrl, home)),
      group_match_empty_scalar(m.ctrl, home),
    )
    assert_eq(
      group_match_empty_or_deleted_simd(@simd.v128_load(m.ctrl, home)),
      group_match_empty_or_deleted_scalar(m.ctrl, home),
    )
    assert_eq(m.find_insert_index_simd(home), m.find_insert_index_scalar(home))
  }
  for probe in 0..<200 {
    let key = (probe * 7 + 3) % 450
    let mixed = hash_key(key)
    let tag = tag_of_hash(mixed)
    let home = home_of_hash(mixed, m.bucket_mask)
    assert_eq(
      m.find_bucket_simd(key, tag, home),
      m.find_bucket_scalar(key, tag, home),
    )
    assert_eq(
      m.find_or_insert_simd(key, tag, home),
      m.find_or_insert_scalar(key, tag, home),
    )
  }
}

///|
test "scalar internal probes match independent references at all homes on all backends" {
  for step_seed in 0..<3 {
    let m = HashMap::new(capacity=32, simd=true)
    let rng = wb_rng(0x5555AAAAU + step_seed.reinterpret_as_uint())
    for step in 0..<3000 {
      let k = (rng.next_u32() % 400U).reinterpret_as_int()
      if rng.next_u32() % 3U == 0U {
        m.remove(k)
      } else {
        m.set(k, step)
      }
      if step % 50 == 0 {
        assert_table_invariants(m, true)
        check_scalar_probe_refs(m)
      }
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "SIMD internal probes and group matchers match scalar on real tables" {
  for step_seed in 0..<3 {
    let m = HashMap::new(capacity=32, simd=true)
    let rng = wb_rng(0x7777BBBBU + step_seed.reinterpret_as_uint())
    for step in 0..<3000 {
      let k = (rng.next_u32() % 400U).reinterpret_as_int()
      if rng.next_u32() % 3U == 0U {
        m.remove(k)
      } else {
        m.set(k, step)
      }
      if step % 50 == 0 {
        check_simd_probe_parity(m)
      }
    }
  }
}

///|
test "bucket_equals handles None slots and matching/non-matching full slots" {
  let m : HashMap[Int32, Int32] = HashMap::new(capacity=0, simd=false)
  assert_false(m.bucket_equals(0, 42))
  m.set(42, 99)
  let mut found = -1
  for i in 0..<m.buckets {
    if m.slots[i] is Some((k, _)) && k == 42 {
      found = i
    }
  }
  assert_true(found >= 0)
  assert_true(m.bucket_equals(found, 42))
  assert_false(m.bucket_equals(found, 43))
  m.remove(42)
  assert_false(m.bucket_equals(found, 42))
}

///|
struct WbModeKey {
  id : Int32
  mode : Int32
}

///|
impl Hash for WbModeKey with fn hash_combine(self, hasher) {
  hasher.combine_int(self.hash_int())
}

///|
impl Hash for WbModeKey with fn hash(self) -> Int32 {
  self.hash_int()
}

///|
impl Eq for WbModeKey with fn equal(self, other) -> Bool {
  self.id == other.id
}

///|
fn WbModeKey::hash_int(self : WbModeKey) -> Int32 {
  match self.mode {
    0 => 0
    1 => self.id % 4
    2 => -(self.id * 3) - 5
    _ => self.id * 265443576
  }
}

///|
test "lockstep simd=true and simd=false storage parity with invariant checks" {
  for key_kind in 0..<2 {
    for seed in [1U, 77U, 99991U, 0xABCDEF01U] {
      for cap in [0, 1, 16, 100] {
        let ms : HashMap[Int32, Int32] = HashMap::new(capacity=cap, simd=false)
        let mv : HashMap[Int32, Int32] = HashMap::new(capacity=cap, simd=true)
        let model : Array[(Int32, Int32)] = []
        let rng = wb_rng(
          seed +
          cap.reinterpret_as_uint() * 31U +
          key_kind.reinterpret_as_uint(),
        )
        for step in 0..<2500 {
          let k = (rng.next_u32() % 300U).reinterpret_as_int() - 50
          let v = rng.next_u32().reinterpret_as_int() % 100000
          let op = rng.next_u32() % 100U
          if op < 40U {
            ms.set(k, v)
            mv.set(k, v)
            model_set(model, k, v)
          } else if op < 68U {
            ms.remove(k)
            mv.remove(k)
            model_remove(model, k)
          } else if op < 95U {
            assert_eq(ms.get(k), model_get(model, k))
            assert_eq(mv.get(k), model_get(model, k))
            assert_eq(ms.contains(k), model_get(model, k) is Some(_))
            assert_eq(mv.contains(k), model_get(model, k) is Some(_))
          } else {
            ms.clear()
            mv.clear()
            model.clear()
          }
          assert_eq(ms.length(), model.length())
          assert_eq(mv.length(), model.length())
          assert_true(same_table_storage(ms, mv))
          assert_table_invariants(ms, step % 50 == 0)
          assert_table_invariants(mv, step % 50 == 0)
          if key_kind == 1 && step % 97 == 0 {
            let s1 = HashMap::new(capacity=cap, simd=false)
            let s2 = HashMap::new(capacity=cap, simd=true)
            for j in 0..<120 {
              let key = "k_" + ((j * 37 + step) % 80).to_string()
              s1.set(key, j)
              s2.set(key, j)
            }
            assert_true(same_table_storage(s1, s2))
            assert_table_invariants(s1, true)
            assert_table_invariants(s2, true)
          }
        }
      }
    }
  }
}

///|
test "adversarial hash modes preserve correctness through tombstones and regrowth" {
  for mode in 0..<4 {
    for simd in [false, true] {
      for cap in [0, 16] {
        let m = HashMap::new(capacity=cap, simd~)
        let model = Array::make(1200, -1)
        let rng = wb_rng(0x77770000U + mode.reinterpret_as_uint() * 101U)
        for step in 0..<4000 {
          let id = (rng.next_u32() % 1200U).reinterpret_as_int()
          let key = WbModeKey::{ id, mode, }
          let v = step + 1
          let op = rng.next_u32() % 10U
          if op < 5U {
            m.set(key, v)
            model[id] = v
          } else if op < 8U {
            m.remove(key)
            model[id] = -1
          } else {
            let expected = if model[id] < 0 { None } else { Some(model[id]) }
            assert_eq(m.get(key), expected)
            assert_eq(m.contains(key), model[id] >= 0)
          }
          assert_table_invariants(m, step % 100 == 0)
          if step % 23 == 0 {
            let mut expected_size = 0
            for i in 0..<1200 {
              if model[i] >= 0 {
                expected_size += 1
                assert_eq(m.get(WbModeKey::{ id: i, mode, }), Some(model[i]))
              }
            }
            assert_eq(m.length(), expected_size)
          }
        }
      }
    }
  }
}

///|
test "pure tombstone policy and DELETED reuse at zero growth budget" {
  let m32 : HashMap[WbModeKey, Int32] = HashMap::new(capacity=20, simd=true)
  assert_eq(m32.buckets, 32)
  for i in 0..<28 {
    m32.set(WbModeKey::{ id: i, mode: 0, }, i * 10)
  }
  assert_eq(m32.size, 28)
  assert_eq(m32.tombstones, 0)
  assert_eq(m32.growth_left(), 0)
  assert_eq(m32.buckets, 32)

  for i in 0..<10 {
    let target = i * 2
    let mut slot_idx = -1
    for s in 0..<m32.buckets {
      if m32.slots[s] is Some((k, _)) &&
        k == WbModeKey::{ id: target, mode: 0, } {
        slot_idx = s
      }
    }
    assert_true(slot_idx >= 0)
    m32.remove(WbModeKey::{ id: target, mode: 0, })
    assert_eq(m32.ctrl[slot_idx], TAG_DELETED)
    assert_eq(m32.ctrl[slot_idx], 0x80)
    assert_true(m32.slots[slot_idx] is None)
    assert_eq(m32.get(WbModeKey::{ id: target, mode: 0, }), None)
  }
  assert_eq(m32.size, 18)
  assert_eq(m32.tombstones, 10)
  assert_eq(m32.growth_left(), 0)
  assert_table_invariants(m32, true)
  for id in 0..<28 {
    if id < 20 && id % 2 == 0 {
      assert_eq(m32.get(WbModeKey::{ id, mode: 0, }), None)
    } else {
      assert_eq(m32.get(WbModeKey::{ id, mode: 0, }), Some(id * 10))
    }
  }

  let buckets_before = m32.buckets
  m32.set(WbModeKey::{ id: 999, mode: 0, }, 7777)
  assert_eq(m32.buckets, buckets_before)
  assert_eq(m32.size, 19)
  assert_eq(m32.tombstones, 9)
  assert_eq(m32.growth_left(), 0)
  assert_eq(m32.get(WbModeKey::{ id: 999, mode: 0, }), Some(7777))
  assert_table_invariants(m32, true)
}

///|
test "same-bucket-count tombstone cleanup branch on EMPTY insert at zero budget" {
  let mt : HashMap[Int32, Int32] = HashMap::new(capacity=20, simd=false)
  for i in 0..<28 {
    mt.set(i, i)
  }
  for i in 0..<22 {
    mt.remove(i)
  }
  assert_eq(mt.size, 6)
  assert_eq(mt.tombstones, 22)
  assert_eq(mt.growth_left(), 0)
  assert_true(mt.size + 1 <= mt.growth_limit / 2)
  let mut chosen = -1
  for candidate in 1000..<100000 {
    let mixed = hash_key(candidate)
    let tag = tag_of_hash(mixed)
    let home = home_of_hash(mixed, mt.bucket_mask)
    let r = mt.find_or_insert_dispatch(candidate, tag, home, mt.simd)
    assert_true(r < 0)
    let slot = -r - 1
    if tag_is_empty(mt.ctrl[slot]) {
      chosen = candidate
      break
    }
  }
  assert_true(chosen >= 0)
  let buckets_before_cleanup = mt.buckets
  mt.set(chosen, 4242)
  assert_eq(mt.buckets, buckets_before_cleanup)
  assert_eq(mt.tombstones, 0)
  assert_eq(mt.size, 7)
  assert_eq(mt.get(chosen), Some(4242))
  assert_table_invariants(mt, true)
  for i in 22..<28 {
    assert_eq(mt.get(i), Some(i))
  }
}

///|
test "resize branch at full load doubles buckets and clears tombstones" {
  for simd in [false, true] {
    let m : HashMap[WbModeKey, Int32] = HashMap::new(capacity=20, simd~)
    for i in 0..<28 {
      m.set(WbModeKey::{ id: i, mode: 0, }, i)
    }
    assert_eq(m.buckets, 32)
    assert_eq(m.growth_left(), 0)
    m.set(WbModeKey::{ id: 100, mode: 0, }, 1000)
    assert_eq(m.buckets, 64)
    assert_eq(m.size, 29)
    assert_eq(m.tombstones, 0)
    assert_table_invariants(m, true)

    let m2 : HashMap[Int32, Int32] = HashMap::new(capacity=20, simd~)
    for i in 0..<28 {
      m2.set(i, i)
    }
    for i in 0..<8 {
      m2.remove(i * 3)
    }
    assert_eq(m2.size, 20)
    assert_eq(m2.tombstones, 8)
    assert_eq(m2.growth_left(), 0)
    assert_true(m2.size + 1 > m2.growth_limit / 2)
    let mut chosen = -1
    for candidate in 1000..<100000 {
      let mixed = hash_key(candidate)
      let tag = tag_of_hash(mixed)
      let home = home_of_hash(mixed, m2.bucket_mask)
      let r = m2.find_or_insert_dispatch(candidate, tag, home, m2.simd)
      let slot = -r - 1
      if tag_is_empty(m2.ctrl[slot]) {
        chosen = candidate
        break
      }
    }
    assert_true(chosen >= 0)
    m2.set(chosen, 555)
    assert_eq(m2.buckets, 64)
    assert_eq(m2.tombstones, 0)
    assert_eq(m2.size, 21)
    assert_table_invariants(m2, true)
  }
}

///|
test "private rehash handles same, larger, and smaller bucket counts cleanly" {
  for simd in [false, true] {
    let m = HashMap::new(capacity=0, simd~)
    for i in 0..<40 {
      m.set(i * 5, i)
    }
    for i in 0..<15 {
      m.remove(i * 5)
    }
    assert_table_invariants(m, true)
    let live_size = m.size
    m.rehash(m.buckets)
    assert_eq(m.size, live_size)
    assert_eq(m.tombstones, 0)
    assert_table_invariants(m, true)
    let old_b = m.buckets
    m.rehash(old_b * 2)
    assert_eq(m.buckets, old_b * 2)
    assert_eq(m.size, live_size)
    assert_table_invariants(m, true)
    // Shrink to 16 buckets from a larger sparse table below the 14-entry limit.
    let small = HashMap::new(capacity=200, simd~)
    for i in 0..<10 {
      small.set(i, i + 1)
    }
    for i in 0..<40 {
      small.remove(i + 1000)
    }
    small.rehash(16)
    assert_eq(small.buckets, 16)
    assert_eq(small.size, 10)
    assert_eq(small.tombstones, 0)
    assert_table_invariants(small, true)
    for i in 0..<10 {
      assert_eq(small.get(i), Some(i + 1))
    }
  }
}

///|
test "clear resets dirty tombstone state and keeps bucket count and simd" {
  for simd in [false, true] {
    let m = HashMap::new(capacity=0, simd~)
    for i in 0..<50 {
      m.set(i, i * 2)
    }
    for i in 0..<45 {
      m.remove(i)
    }
    assert_true(m.tombstones > 0)
    let b = m.buckets
    let gl = m.growth_limit
    m.clear()
    assert_eq(m.buckets, b)
    assert_eq(m.growth_limit, gl)
    assert_eq(m.simd, simd)
    assert_eq(m.size, 0)
    assert_eq(m.tombstones, 0)
    assert_table_invariants(m, true)
    for i in 0..<30 {
      m.set(i, i)
    }
    for i in 0..<30 {
      m.remove(i)
    }
    assert_true(m.is_empty())
    assert_true(m.tombstones > 0)
    m.clear()
    assert_eq(m.tombstones, 0)
    assert_table_invariants(m, true)
    for i in 0..<200 {
      m.set(i, i + 1)
    }
    assert_eq(m.length(), 200)
    assert_table_invariants(m, true)
  }
}

///|
test "copy preserves internal state and is fully independent including tombstones" {
  let m = HashMap::new(capacity=0, simd=false)
  for i in 0..<60 {
    m.set(i, i * 3)
  }
  for i in 0..<30 {
    m.remove(i * 2)
  }
  assert_table_invariants(m, true)
  let c = m.copy()
  assert_eq(c.simd, m.simd)
  assert_true(same_table_storage(m, c))
  assert_table_invariants(c, true)
  for i in 0..<60 {
    m.set(i, -i - 1)
    m.remove(60 + i)
  }
  m.clear()
  assert_table_invariants(m, true)
  assert_table_invariants(c, true)
  for i in 0..<60 {
    if i % 2 == 1 {
      assert_eq(c.get(i), Some(i * 3))
    } else {
      assert_eq(c.get(i), None)
    }
  }
}

///|
struct WbWrapKey {
  raw : Int32
}

///|
impl Hash for WbWrapKey with fn hash_combine(self, hasher) {
  hasher.combine_int(self.raw)
}

///|
impl Hash for WbWrapKey with fn hash(self) -> Int32 {
  self.raw
}

///|
impl Eq for WbWrapKey with fn equal(self, other) -> Bool {
  self.raw == other.raw
}

///|
test "wraparound homes at bucket_mask and low mirror buckets keep exact ctrl/slots invariants" {
  for target_buckets in [16, 32, 64] {
    let mut cap = 0
    while capacity_to_buckets(cap) != target_buckets {
      cap += 1
    }
    // Screen raw hashes for homes at the very end and very start of the table.
    let end_keys : Array[WbWrapKey] = []
    let start_keys : Array[WbWrapKey] = []
    let mask = target_buckets - 1
    for raw in 0..<200000 {
      let k = WbWrapKey::{ raw, }
      let mixed = hash_key(k)
      let home = home_of_hash(mixed, mask)
      if home == target_buckets - 1 || home == target_buckets - 2 {
        if end_keys.length() < 24 {
          end_keys.push(k)
        }
      } else if home >= 0 && home < 8 {
        if start_keys.length() < 24 {
          start_keys.push(k)
        }
      }
    }
    assert_eq(end_keys.length(), 24)
    assert_eq(start_keys.length(), 24)
    for simd in [false, true] {
      let m = HashMap::new(capacity=cap, simd~)
      // Deterministic non-growing wrap burst: 12 live entries < 14-entry minimum limit.
      for i in 0..<6 {
        m.set(end_keys[i], 100 + i)
        m.set(start_keys[i], 200 + i)
      }
      assert_eq(m.buckets, target_buckets)
      assert_eq(m.length(), 12)
      for i in 0..<6 {
        assert_eq(m.get(end_keys[i]), Some(100 + i))
        assert_eq(m.get(start_keys[i]), Some(200 + i))
      }
      for i in 0..<3 {
        m.remove(end_keys[i])
        m.remove(start_keys[i])
      }
      assert_eq(m.length(), 6)
      assert_table_invariants(m, true)
      m.clear()
      let all_keys = end_keys + start_keys
      let present = Array::make(all_keys.length(), false)
      let values = Array::make(all_keys.length(), 0)
      let rng = wb_rng(target_buckets.reinterpret_as_uint() * 999U)
      for step in 0..<800 {
        let idx = (rng.next_u32() % all_keys.length().reinterpret_as_uint()).reinterpret_as_int()
        let k = all_keys[idx]
        if rng.next_u32() % 3U == 0U {
          m.remove(k)
          present[idx] = false
        } else {
          m.set(k, step)
          present[idx] = true
          values[idx] = step
        }
        assert_true(m.buckets >= target_buckets)
        assert_table_invariants(m, true)
        let mut expected_len = 0
        for j in 0..<all_keys.length() {
          if present[j] {
            expected_len += 1
            assert_eq(m.get(all_keys[j]), Some(values[j]))
            assert_true(m.contains(all_keys[j]))
          } else {
            assert_eq(m.get(all_keys[j]), None)
            assert_false(m.contains(all_keys[j]))
          }
        }
        assert_eq(m.length(), expected_len)
      }
    }
  }
}

///|
struct WbLabelKey {
  id : Int32
  label : String
}

///|
impl Hash for WbLabelKey with fn hash_combine(self, hasher) {
  hasher.combine_int(self.id)
}

///|
impl Hash for WbLabelKey with fn hash(self) -> Int32 {
  self.id.hash()
}

///|
impl Eq for WbLabelKey with fn equal(self, other) -> Bool {
  self.id == other.id
}

///|
test "set overwrite keeps first-stored key handle and remove then set stores fresh handle" {
  for simd in [false, true] {
    let m = HashMap::new(capacity=16, simd~)
    m.set(WbLabelKey::{ id: 7, label: "first", }, 1)
    m.set(WbLabelKey::{ id: 7, label: "second", }, 2)
    assert_eq(m.length(), 1)
    assert_eq(m.get(WbLabelKey::{ id: 7, label: "lookup", }), Some(2))
    let mut stored_label = ""
    for i in 0..<m.buckets {
      if m.slots[i] is Some((k, v)) && k.id == 7 {
        stored_label = k.label
        assert_eq(v, 2)
      }
    }
    assert_eq(stored_label, "first")
    m.remove(WbLabelKey::{ id: 7, label: "remove-key", })
    m.set(WbLabelKey::{ id: 7, label: "third", }, 3)
    assert_eq(m.length(), 1)
    stored_label = ""
    for i in 0..<m.buckets {
      if m.slots[i] is Some((k, v)) && k.id == 7 {
        stored_label = k.label
        assert_eq(v, 3)
      }
    }
    assert_eq(stored_label, "third")
    assert_table_invariants(m, true)
  }
}
