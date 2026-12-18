// SIMD conversion path for native and wasm targets.
//
// The scalar path builds output one syllable at a time with `StringBuilder`,
// whose short-string copy loop runs per UTF-16 code unit.  This path stores
// every syllable (plus separator) as one overlapping 16-byte SIMD store and
// copies ASCII runs with 16-byte loads/stores, then returns the result as one
// unchecked string view.
//
// Data layout:
// - `dense`: a direct-indexed UInt16 table for U+3400..U+9FFF (the dense
//   range of the scalar table).  Each entry holds the default reading id in
//   bits 0..10, bit 15 marks the first character of a stored phrase, and
//   0x7FFF marks "no reading".  The hot loop reads one 16-bit entry per
//   character and gets both pieces of information.
// - `style` blocks: one 16-byte zero-padded block per reading id, plus a
//   second block prefixed with a space so the common "space + syllable" case
//   is a single load/store pair.
// - `SimdPhraseData`: phrases are grouped by their first three characters
//   (two for two-character phrases), which makes 97% of groups hold a single
//   candidate.  Groups are stored in contiguous phrase order, and each phrase
//   record carries its pre-resolved readings, packed metadata (`start`, `len`
//   and the SIMD lane mask) and zero-padded character block.  Hash slots are
//   32-bit fingerprints (`fingerprint << 16 | group + 1`); a prefix compare
//   validates any fingerprint hit.

///|
#cfg(any(target="native", target="wasm"))
const SIMD_BLOCK_BYTES : Int32 = 24064

///|
#cfg(any(target="native", target="wasm"))
const SIMD_LENS_OFFSET : Int32 = 48128

///|
#cfg(any(target="native", target="wasm"))
const SIMD_STYLE_BYTES : Int32 = 49632

///|
#cfg(any(target="native", target="wasm"))
const SIMD_DENSE_SIZE : Int32 = 0x6C00

///|
#cfg(any(target="native", target="wasm"))
let simd_style_cache : Ref[Array[FixedArray[Byte]]?] = { val: None, }

///|
#cfg(any(target="native", target="wasm"))
let simd_dense_cache : Ref[FixedArray[UInt16]?] = { val: None, }

///|
#cfg(any(target="native", target="wasm"))
priv struct SimdPhraseData {
  dense : FixedArray[UInt16]
  chars : FixedArray[Byte]
  hslot : FixedArray[UInt32]
  bloom : FixedArray[UInt64]
  grange : FixedArray[UInt32]
  pmeta : FixedArray[UInt32]
  prids : FixedArray[UInt16]
}

///|
#cfg(any(target="native", target="wasm"))
let simd_phrase_data_cache : Ref[SimdPhraseData?] = { val: None, }

///|
#cfg(any(target="native", target="wasm"))
let simd_empty_phrase_data : SimdPhraseData = {
  dense: FixedArray::make(0, 0),
  chars: FixedArray::make(0, b'\x00'),
  hslot: FixedArray::make(0, 0),
  bloom: FixedArray::make(0, 0UL),
  grange: FixedArray::make(0, 0),
  pmeta: FixedArray::make(0, 0),
  prids: FixedArray::make(0, 0),
}

///|
#cfg(any(target="native", target="wasm"))
#inline
fn simd_u16(arr : FixedArray[Byte], pos : Int32) -> Int32 {
  arr.unsafe_get(pos).to_int() | (arr.unsafe_get(pos + 1).to_int() << 8)
}

///|
#cfg(any(target="native", target="wasm"))
#inline
fn simd_pb_u16(pb : Bytes, pos : Int32) -> Int32 {
  pb.unsafe_read_uint16_le(pos).to_int()
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_build_dense(st : State) -> FixedArray[UInt16] {
  let cb = st.chars
  let dense : FixedArray[UInt16] = FixedArray::make(SIMD_DENSE_SIZE, 0x7FFF)
  for k in 0..<SIMD_DENSE_SIZE {
    let v = cb.unsafe_read_uint16_le(k * 2).to_int()
    dense.unsafe_set(k, (v & 0x7FFF).to_uint16())
  }
  dense
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_get_dense(st : State) -> FixedArray[UInt16] {
  match simd_dense_cache.val {
    Some(d) => d
    None => {
      let d = simd_build_dense(st)
      simd_dense_cache.val = Some(d)
      d
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_extra_range_pb(pb : Bytes, p : Int32) -> (Int32, Int32) {
  let mut lo = 0
  let mut hi = PHRASE_EXTRA_COUNT
  while lo < hi {
    let mid = (lo + hi) >> 1
    let key = simd_pb_u16(pb, PHRASE_EXTRA_KEYS_POS + mid * 2)
    if key < p {
      lo = mid + 1
    } else if key > p {
      hi = mid
    } else {
      return (
        simd_pb_u16(pb, PHRASE_EXTRA_STARTS_POS + mid * 2),
        simd_pb_u16(pb, PHRASE_EXTRA_STARTS_POS + (mid + 1) * 2),
      )
    }
  }
  (0, 0)
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_get_phrase_data(st : State) -> SimdPhraseData {
  match simd_phrase_data_cache.val {
    Some(d) => d
    None => {
      let pb = st.phrases
      let phrase_count = (PHRASE_CHARS_POS - PHRASE_OFFSETS_POS) / 2 - 1
      let total_chars = (PHRASE_PRIMARY_POS - PHRASE_CHARS_POS) / 2
      // ---- group phrases by their 3-character prefix (2 for len == 2) ----
      let tmp : FixedArray[UInt64] = FixedArray::make(PHRASE_HASH_SLOTS, 0UL)
      let pgid : FixedArray[UInt16] = FixedArray::make(phrase_count, 0)
      let gcount : FixedArray[UInt16] = FixedArray::make(phrase_count, 0)
      let ghash : FixedArray[UInt32] = FixedArray::make(phrase_count, 0)
      let bloom : FixedArray[UInt64] = FixedArray::make(2048, 0UL)
      let mut ngroups = 0
      for p in 0..<phrase_count {
        let start = simd_pb_u16(pb, PHRASE_OFFSETS_POS + p * 2)
        let len = simd_pb_u16(pb, PHRASE_OFFSETS_POS + (p + 1) * 2) - start
        let c0 = simd_pb_u16(pb, PHRASE_CHARS_POS + start * 2) - 0x4E00
        let c1 = simd_pb_u16(pb, PHRASE_CHARS_POS + (start + 1) * 2) - 0x4E00
        let k2 = c0 * 33 + c1
        let mut key : UInt64 = 0UL
        let mut k : UInt32 = 0
        let mut bit_src : UInt32 = 0
        if len == 2 {
          key = (1UL << 45) | c0.to_uint64() | (c1.to_uint64() << 15)
          k = k2.reinterpret_as_uint()
          bit_src = k2.reinterpret_as_uint() * 0x85EBCA6BU
        } else {
          let c2 = simd_pb_u16(pb, PHRASE_CHARS_POS + (start + 2) * 2) - 0x4E00
          key = (
              c0.to_uint64() | (c1.to_uint64() << 15) | (c2.to_uint64() << 30)
            ) +
            1UL
          k = (k2 * 33 + c2).reinterpret_as_uint()
          bit_src = (c2.reinterpret_as_uint() * 0x9E3779B1U) ^
            (k2.reinterpret_as_uint() * 0x85EBCA6BU)
        }
        let h = k * 251U
        let mut slot = (h & 0x3FFFU).reinterpret_as_int()
        while true {
          let e = tmp.unsafe_get(slot)
          if e == 0UL {
            let gid = ngroups
            ngroups += 1
            tmp.unsafe_set(slot, (key << 18) | (gid + 1).to_uint64())
            pgid.unsafe_set(p, gid.to_uint16())
            gcount.unsafe_set(gid, 1)
            ghash.unsafe_set(
              gid,
              (((h >> 14) & 0xFFFFU) << 14) | slot.reinterpret_as_uint(),
            )
            let bw_mix = k2.reinterpret_as_uint() * 0x9E3779B1U
            let bw = (bw_mix >> 21).reinterpret_as_int()
            let bbit = ((bit_src >> 26) & 0x3FU).reinterpret_as_int()
            bloom.unsafe_set(bw, bloom.unsafe_get(bw) | (1UL << bbit))
            break
          } else if e >> 18 == key {
            let gid = (e & 0x3FFFFUL).to_int() - 1
            pgid.unsafe_set(p, gid.to_uint16())
            gcount.unsafe_set(
              gid,
              (gcount.unsafe_get(gid).to_int() + 1).to_uint16(),
            )
            break
          }
          slot = (slot + 1) & (PHRASE_HASH_SLOTS - 1)
        }
      }
      // ---- prefix sums -> group ranges ----
      let grange : FixedArray[UInt32] = FixedArray::make(ngroups, 0)
      let mut acc = 0
      for g in 0..<ngroups {
        let cnt = gcount.unsafe_get(g).to_int()
        grange.unsafe_set(g, (acc | ((acc + cnt) << 16)).reinterpret_as_uint())
        acc += cnt
      }
      // ---- scatter phrases into group order ----
      let gphr : FixedArray[UInt16] = FixedArray::make(phrase_count, 0)
      let cursor : FixedArray[UInt16] = FixedArray::make(ngroups, 0)
      for g in 0..<ngroups {
        cursor.unsafe_set(
          g,
          (grange.unsafe_get(g).reinterpret_as_int() & 0xFFFF).to_uint16(),
        )
      }
      for p in 0..<phrase_count {
        let gid = pgid.unsafe_get(p).to_int()
        let c = cursor.unsafe_get(gid).to_int()
        gphr.unsafe_set(c, p.to_uint16())
        cursor.unsafe_set(gid, (c + 1).to_uint16())
      }
      // ---- rebuild phrase records in group order ----
      let chars = FixedArray::make(total_chars * 2 + 16, b'\x00')
      let prids : FixedArray[UInt16] = FixedArray::make(total_chars, 0)
      let pmeta : FixedArray[UInt32] = FixedArray::make(phrase_count, 0)
      let base_dense = simd_get_dense(st)
      let dense = base_dense.copy()
      let mut new_off = 0
      for q in 0..<phrase_count {
        let p = gphr.unsafe_get(q).to_int()
        let ostart = simd_pb_u16(pb, PHRASE_OFFSETS_POS + p * 2)
        let len = simd_pb_u16(pb, PHRASE_OFFSETS_POS + (p + 1) * 2) - ostart
        let need = if len <= 8 { (1 << len) - 1 } else { 0 }
        pmeta.unsafe_set(
          q,
          (new_off | (len << 15) | (need << 20)).reinterpret_as_uint(),
        )
        let v = simd_pb_u16(pb, PHRASE_PRIMARY_POS + p * 2)
        let opos = (v >> 11) & 0xF
        let orid = v & 0x7FF
        let extra = (v & 0x8000) != 0
        let (extra_start, extra_end) = if extra {
          simd_extra_range_pb(pb, p)
        } else {
          (0, 0)
        }
        let c0 = simd_pb_u16(pb, PHRASE_CHARS_POS + ostart * 2)
        let idx = c0 - 0x3400
        dense.unsafe_set(
          idx,
          (base_dense.unsafe_get(idx).to_int() | 0x8000).to_uint16(),
        )
        for j in 0..<len {
          let cu = simd_pb_u16(pb, PHRASE_CHARS_POS + (ostart + j) * 2)
          chars.unsafe_write_uint16_le((new_off + j) * 2, cu.to_uint16())
          let mut rid = if j == opos {
            orid
          } else {
            let mut found = -1
            let mut e = extra_start
            while e < extra_end {
              let ev = simd_pb_u16(pb, PHRASE_EXTRA_LIST_POS + e * 2)
              if ((ev >> 11) & 0xF) == j {
                found = ev & 0x7FF
                break
              }
              e += 1
            }
            found
          }
          if rid < 0 {
            let raw = st.chars
              .unsafe_read_uint16_le((cu - DENSE_LO) * 2)
              .to_int()
            rid = if raw == EMPTY_VALUE { -1 } else { raw & 0x7FFF }
          }
          prids.unsafe_set(new_off + j, rid.to_uint16())
        }
        new_off += len
      }
      // ---- compact fingerprint hash table ----
      let hslot : FixedArray[UInt32] = FixedArray::make(PHRASE_HASH_SLOTS, 0)
      for g in 0..<ngroups {
        let gh = ghash.unsafe_get(g)
        let slot0 = (gh & 0x3FFFU).reinterpret_as_int()
        let fp = (gh >> 14) & 0xFFFFU
        let entry = (fp << 16) | (g + 1).reinterpret_as_uint()
        let mut slot = slot0
        while hslot.unsafe_get(slot) != 0U {
          slot = (slot + 1) & (PHRASE_HASH_SLOTS - 1)
        }
        hslot.unsafe_set(slot, entry)
      }
      let data : SimdPhraseData = {
        dense,
        chars,
        hslot,
        bloom,
        grange,
        pmeta,
        prids,
      }
      simd_phrase_data_cache.val = Some(data)
      data
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
#inline
fn simd_try_group(
  pd : SimdPhraseData,
  gid : Int32,
  text : String,
  i : Int32,
  n : Int32,
) -> Int32 {
  let gr = pd.grange.unsafe_get(gid).reinterpret_as_int()
  let qs = gr & 0xFFFF
  let qe = gr >> 16
  if qs == qe {
    return -1
  }
  if i + 8 <= n {
    let block = @simd.v128_load_i16x8(text, i)
    for q in qs..<qe {
      let meta = pd.pmeta.unsafe_get(q).reinterpret_as_int()
      let len = (meta >> 15) & 0x1F
      if i + len <= n {
        if len <= 8 {
          let pat = @simd.v128_load(pd.chars, (meta & 0x7FFF) * 2)
          let need = (meta >> 20) & 0xFF
          if (@simd.i16x8_bitmask(@simd.i16x8_eq(block, pat)) & need) == need {
            return q
          }
        } else {
          let start = meta & 0x7FFF
          let mut j = 0
          let mut ok = true
          while j < len {
            if simd_u16(pd.chars, (start + j) * 2) !=
              text.unsafe_get(i + j).to_int() {
              ok = false
              break
            }
            j += 1
          }
          if ok {
            return q
          }
        }
      }
    }
  } else {
    for q in qs..<qe {
      let meta = pd.pmeta.unsafe_get(q).reinterpret_as_int()
      let start = meta & 0x7FFF
      let len = (meta >> 15) & 0x1F
      if i + len <= n {
        let mut j = 0
        let mut ok = true
        while j < len {
          if simd_u16(pd.chars, (start + j) * 2) !=
            text.unsafe_get(i + j).to_int() {
            ok = false
            break
          }
          j += 1
        }
        if ok {
          return q
        }
      }
    }
  }
  -1
}

///|
#cfg(any(target="native", target="wasm"))
#inline
fn simd_match_phrase(
  pd : SimdPhraseData,
  text : String,
  i : Int32,
  n : Int32,
  c0 : Int32,
  c1 : Int32,
) -> Int32 {
  if c1 < 0x4E00 || c1 > 0x9FFF {
    return -1
  }
  let c0o = c0 - 0x4E00
  let c1o = c1 - 0x4E00
  let k2 = c0o * 33 + c1o
  let k2u = k2.reinterpret_as_uint()
  let kmix = k2u * 0x85EBCA6BU
  let bw = ((k2u * 0x9E3779B1U) >> 21).reinterpret_as_int()
  let w = pd.bloom.unsafe_get(bw)
  let bbit = ((kmix >> 26) & 0x3FU).reinterpret_as_int()
  if i + 2 < n {
    let c2 = text.unsafe_get(i + 2).to_int()
    if c2 >= 0x4E00 && c2 <= 0x9FFF {
      let c2o = c2 - 0x4E00
      let tsrc = (c2o.reinterpret_as_uint() * 0x9E3779B1U) ^ kmix
      let tbit = ((tsrc >> 26) & 0x3FU).reinterpret_as_int()
      if ((w >> tbit) & 1UL) != 0UL {
        let k = k2 * 33 + c2o
        let h = k.reinterpret_as_uint() * 251U
        let fp = ((h >> 14) & 0xFFFFU).reinterpret_as_int()
        let mut slot = (h & 0x3FFFU).reinterpret_as_int()
        while true {
          let e = pd.hslot.unsafe_get(slot)
          if e == 0U {
            break
          }
          if (e >> 16).reinterpret_as_int() == fp {
            let q = simd_try_group(
              pd,
              (e & 0xFFFFU).reinterpret_as_int() - 1,
              text,
              i,
              n,
            )
            if q >= 0 {
              return q
            }
          }
          slot = (slot + 1) & (PHRASE_HASH_SLOTS - 1)
        }
      }
    }
  }
  if ((w >> bbit) & 1UL) != 0UL {
    let h2 = k2u * 251U
    let fp2 = ((h2 >> 14) & 0xFFFFU).reinterpret_as_int()
    let mut slot2 = (h2 & 0x3FFFU).reinterpret_as_int()
    while true {
      let e = pd.hslot.unsafe_get(slot2)
      if e == 0U {
        break
      }
      if (e >> 16).reinterpret_as_int() == fp2 {
        let q = simd_try_group(
          pd,
          (e & 0xFFFFU).reinterpret_as_int() - 1,
          text,
          i,
          n,
        )
        if q >= 0 {
          return q
        }
      }
      slot2 = (slot2 + 1) & (PHRASE_HASH_SLOTS - 1)
    }
  }
  -1
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_select_style(opts : Options) -> Int32 {
  if opts.pattern == FirstLetter {
    5
  } else if opts.tone == ToneMark {
    0
  } else if opts.tone == ToneNumber {
    if opts.v {
      4
    } else {
      3
    }
  } else if opts.v {
    2
  } else {
    1
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_style_strings(st : State, style : Int32) -> Array[String] {
  if style == 0 {
    st.syl_tone
  } else if style == 1 {
    st.syl_plain
  } else if style == 2 {
    st.syl_plain_v
  } else if style == 3 {
    st.syl_num
  } else if style == 4 {
    st.syl_num_v
  } else {
    st.syl_first
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_build_style(st : State, style : Int32) -> FixedArray[Byte] {
  let tbl = simd_style_strings(st, style)
  let arr = FixedArray::make(SIMD_STYLE_BYTES, b'\x00')
  for rid in 0..<SYLLABLE_READING_COUNT {
    let s = tbl[rid]
    let len = s.length()
    arr.unsafe_set(SIMD_LENS_OFFSET + rid, len.to_byte())
    let base = rid * 16
    let sep_base = SIMD_BLOCK_BYTES + base
    arr.unsafe_set(sep_base, b' ')
    for j in 0..<len {
      let cu = s.unsafe_get(j)
      arr.unsafe_write_uint16_le(base + j * 2, cu)
      arr.unsafe_write_uint16_le(sep_base + j * 2 + 2, cu)
    }
  }
  arr
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_get_style(st : State, style : Int32) -> FixedArray[Byte] {
  let cache = match simd_style_cache.val {
    Some(c) => c
    None => {
      let empty : FixedArray[Byte] = FixedArray::make(0, b'\x00')
      let c : Array[FixedArray[Byte]] = [
        empty, empty, empty, empty, empty, empty,
      ]
      simd_style_cache.val = Some(c)
      c
    }
  }
  let t = cache[style]
  if t.length() > 0 {
    t
  } else {
    let built = simd_build_style(st, style)
    cache[style] = built
    built
  }
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_grow(out : FixedArray[Byte], pos : Int32) -> FixedArray[Byte] {
  let old_len = out.length()
  let mut new_len = if old_len == 0 { 64 } else { old_len * 2 }
  if new_len < pos + 64 {
    new_len = pos + 64
  }
  let next = FixedArray::make(new_len, b'\x00')
  let mut j = 0
  while j + 16 <= pos {
    @simd.v128_store(next, j, @simd.v128_load(out, j))
    j += 16
  }
  while j < pos {
    next.unsafe_set(j, out.unsafe_get(j))
    j += 1
  }
  next
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_ensure(
  out : FixedArray[Byte],
  pos : Int32,
  need : Int32,
) -> FixedArray[Byte] {
  let mut o = out
  while pos + need > o.length() {
    o = simd_grow(o, pos)
  }
  o
}

///|
/// Emit one syllable block (16 bytes, padded) at `pos`, optionally prefixed
/// with the separator.  The trailing padding is overwritten by the next
/// store; callers must keep at least `sep_len * 2 + 16` bytes of slack after
/// `pos`.  `sep_mode` is 0 for an empty separator, 1 for a single space and 2
/// for any other separator.
#cfg(any(target="native", target="wasm"))
#inline
fn simd_emit_block(
  out : FixedArray[Byte],
  pos : Int32,
  style : FixedArray[Byte],
  rid : Int32,
  sep : String,
  sep_len : Int32,
  sep_mode : Int32,
  prev : Int32,
) -> Int32 {
  let len = style.unsafe_get(SIMD_LENS_OFFSET + rid).to_int()
  if prev != 0 {
    if sep_mode == 1 {
      @simd.v128_store(
        out,
        pos,
        @simd.v128_load(style, SIMD_BLOCK_BYTES + rid * 16),
      )
      return pos + (len + 1) * 2
    } else if sep_mode != 0 {
      let mut p = pos
      for j in 0..<sep_len {
        let cu = sep.unsafe_get(j).to_int()
        out.unsafe_set(p, (cu & 0xFF).to_byte())
        out.unsafe_set(p + 1, (cu >> 8).to_byte())
        p += 2
      }
      @simd.v128_store(out, p, @simd.v128_load(style, rid * 16))
      return p + len * 2
    }
  }
  @simd.v128_store(out, pos, @simd.v128_load(style, rid * 16))
  pos + len * 2
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_ascii_run_end(text : String, start : Int32, n : Int32) -> Int32 {
  let mut i = start
  let threshold = @simd.i16x8_splat(0x80)
  while i + 8 <= n {
    let block = @simd.v128_load_i16x8(text, i)
    let mask = @simd.i16x8_bitmask(@simd.i16x8_lt_u(block, threshold))
    if mask != 0xFF {
      return i + (0xFF ^ mask).ctz()
    }
    i += 8
  }
  while i < n && text.unsafe_get(i).to_int() < 0x80 {
    i += 1
  }
  i
}

///|
#cfg(any(target="native", target="wasm"))
fn simd_copy_units(
  out : FixedArray[Byte],
  pos : Int32,
  text : String,
  start : Int32,
  end : Int32,
) -> Int32 {
  let mut p = pos
  let mut i = start
  while i + 8 <= end {
    @simd.v128_store(out, p, @simd.v128_load_i16x8(text, i))
    i += 8
    p += 16
  }
  while i < end {
    let cu = text.unsafe_get(i).to_int()
    out.unsafe_set(p, (cu & 0xFF).to_byte())
    out.unsafe_set(p + 1, (cu >> 8).to_byte())
    p += 2
    i += 1
  }
  p
}

///|
/// Convert `text` to pinyin according to `options`.
///
/// Han characters become syllables; other characters are copied unchanged.
/// `separator` is inserted between adjacent syllables, and between a syllable
/// and an adjacent ASCII alphanumeric run.  Punctuation and whitespace are
/// copied verbatim and reset the adjacency.
#cfg(any(target="native", target="wasm"))
pub fn pinyin_with(text : String, options : Options) -> String {
  let n = text.length()
  if n == 0 {
    return ""
  }
  let st = get_state()
  let style_id = simd_select_style(options)
  let style = simd_get_style(st, style_id)
  let sep = options.separator
  let sep_len = sep.length()
  let sep_mode = if sep_len == 0 {
    0
  } else if sep_len == 1 && sep.unsafe_get(0).to_int() == 0x20 {
    1
  } else {
    2
  }
  let slack = sep_len * 2 + 16
  let use_phrase = options.phrase
  let pd = if use_phrase {
    simd_get_phrase_data(st)
  } else {
    simd_empty_phrase_data
  }
  let dense = if use_phrase { pd.dense } else { simd_get_dense(st) }
  let mut out = FixedArray::make(n * 10 + 32, b'\x00')
  let mut limit = out.length() - slack
  let mut pos = 0
  let mut i = 0
  let mut prev = 0
  while i < n {
    let c0 = text.unsafe_get(i).to_int()
    if c0 >= 0x3400 && c0 <= 0x9FFF {
      let e = dense.unsafe_get(c0 - 0x3400).to_int()
      if (e & 0x8000) != 0 && i + 1 < n {
        let c1 = text.unsafe_get(i + 1).to_int()
        let q = simd_match_phrase(pd, text, i, n, c0, c1)
        if q >= 0 {
          let meta = pd.pmeta.unsafe_get(q).reinterpret_as_int()
          let start = meta & 0x7FFF
          let len = (meta >> 15) & 0x1F
          for j in 0..<len {
            let rid = pd.prids.unsafe_get(start + j).to_int()
            if pos > limit {
              out = simd_ensure(out, pos, slack)
              limit = out.length() - slack
            }
            pos = simd_emit_block(
              out, pos, style, rid, sep, sep_len, sep_mode, prev,
            )
            prev = 1
          }
          i += len
          continue
        }
      }
      let rid = e & 0x7FF
      if pos > limit {
        out = simd_ensure(out, pos, slack)
        limit = out.length() - slack
      }
      if rid != 0x7FF {
        pos = simd_emit_block(
          out, pos, style, rid, sep, sep_len, sep_mode, prev,
        )
        prev = 1
      } else {
        out.unsafe_set(pos, (c0 & 0xFF).to_byte())
        out.unsafe_set(pos + 1, (c0 >> 8).to_byte())
        pos += 2
        prev = 0
      }
      i += 1
      continue
    }
    if c0 < 0x80 {
      let end = simd_ascii_run_end(text, i, n)
      let first_alnum = is_ascii_alnum(c0)
      let last_alnum = is_ascii_alnum(text.unsafe_get(end - 1).to_int())
      let need = (end - i) * 2 + sep_len * 2 + 16
      if pos + need > out.length() {
        out = simd_ensure(out, pos, need)
        limit = out.length() - slack
      }
      if prev == 1 && first_alnum && sep_len > 0 {
        for j in 0..<sep_len {
          let cu = sep.unsafe_get(j).to_int()
          out.unsafe_set(pos, (cu & 0xFF).to_byte())
          out.unsafe_set(pos + 1, (cu >> 8).to_byte())
          pos += 2
        }
      }
      pos = simd_copy_units(out, pos, text, i, end)
      prev = if last_alnum { 2 } else { 0 }
      i = end
      continue
    }
    let mut cp = c0
    let mut step = 1
    if c0 >= 0xD800 && c0 <= 0xDBFF && i + 1 < n {
      let lo = text.unsafe_get(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        cp = 0x10000 + ((c0 - 0xD800) << 10) + (lo - 0xDC00)
        step = 2
      }
    }
    let rid = lookup_reading(st, cp)
    if pos > limit {
      out = simd_ensure(out, pos, slack)
      limit = out.length() - slack
    }
    if rid >= 0 {
      pos = simd_emit_block(out, pos, style, rid, sep, sep_len, sep_mode, prev)
      prev = 1
    } else {
      if step == 2 {
        let hi = text.unsafe_get(i).to_int()
        let lo = text.unsafe_get(i + 1).to_int()
        out.unsafe_set(pos, (hi & 0xFF).to_byte())
        out.unsafe_set(pos + 1, (hi >> 8).to_byte())
        out.unsafe_set(pos + 2, (lo & 0xFF).to_byte())
        out.unsafe_set(pos + 3, (lo >> 8).to_byte())
        pos += 4
      } else {
        out.unsafe_set(pos, (c0 & 0xFF).to_byte())
        out.unsafe_set(pos + 1, (c0 >> 8).to_byte())
        pos += 2
      }
      prev = 0
    }
    i += step
  }
  out.unsafe_reinterpret_as_bytes().to_unchecked_string(offset=0, len=pos)
}
