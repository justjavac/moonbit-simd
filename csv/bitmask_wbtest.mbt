///|
/// SplitMix64 step returning `(next_state, pseudo_random_word)`.
fn next_rand(state : UInt64) -> (UInt64, UInt64) {
  let s = state + 0x9E3779B97F4A7C15UL
  let mut z = s
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z = z ^ (z >> 31)
  (s, z)
}

///|
/// Independent byte-by-byte quote parity scanner for stage-1 separators.
fn reference_separators(data : BytesView, delimiter : Byte) -> Array[Int32] {
  let out : Array[Int32] = []
  let mut in_quote = false
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i]
    if b == b'"' {
      in_quote = !in_quote
    } else if !in_quote && (b == delimiter || b == b'\n') {
      out.push(i)
    }
  }
  out
}

///|
/// Runs core `@utf8.decode` returning `None` on malformed UTF-8.
fn try_utf8_decode(view : BytesView) -> String? {
  try @utf8.decode(view) catch {
    _ => None
  } noraise {
    s => Some(s)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "prefix_xor64 shift-fold equals naive bit-by-bit XOR prefix on UInt64 patterns" {
  // Reference computed without module helpers: nested XOR over j in 0..=i.
  let mut state = 123456789UL
  for trial in 0..<12000 {
    let (s1, w1) = next_rand(state)
    let (s2, w2) = next_rand(s1)
    state = s2
    let q = match trial % 5 {
      0 => 0UL
      1 => 0xFFFFFFFFFFFFFFFFUL
      2 => 1UL << (w1 % 64UL).to_int()
      3 => w1 & w2 // sparse quotes
      _ => w1 // dense quotes
    }
    let mut expected = 0UL
    for i in 0..<64 {
      let mut parity = 0UL
      for j in 0..<=i {
        parity = parity ^ ((q >> j) & 1UL)
      }
      expected = expected | (parity << i)
    }
    assert_eq(prefix_xor64(q), expected)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "prefix_xor64 plus carry and next carry match bit-by-bit parity state machine" {
  let special : Array[UInt64] = [
    0UL, 0xFFFFFFFFFFFFFFFFUL, 0x5555555555555555UL, 0xAAAAAAAAAAAAAAAAUL, 0x8000000000000001UL,
    0x00000000FFFFFFFFUL, 0xFFFFFFFF00000000UL,
  ]
  for i = 0; i < 64; i = i + 1 {
    special.push(1UL << i)
    special.push((1UL << i) | (1UL << ((i + 1) % 64)))
  }
  for len in 0..<=64 {
    for start in 0..<=(64 - len) {
      let mut mask = 0UL
      for j in start..<(start + len) {
        mask = mask | (1UL << j)
      }
      special.push(mask)
    }
  }
  let mut state = 0x243F6A8885A308D3UL
  for _ in 0..<15000 {
    let (s1, w1) = next_rand(state)
    state = s1
    special.push(w1)
    special.push(w1 & 0x0101010101010101UL) // quote-density-like sparse bits
    special.push(w1 & 0xAAAAAAAAAAAAAAAAUL)
  }
  for q in special {
    for carry in [0UL, 0xFFFFFFFFFFFFFFFFUL] {
      let inside = prefix_xor64(q) ^ carry
      let next_carry = (inside >> 63) * 0xFFFFFFFFFFFFFFFFUL
      // Independent bit-by-bit simulation over the 64 bytes of a block.
      let mut in_quote = carry != 0UL
      let mut expected_inside = 0UL
      for k in 0..<64 {
        let is_quote = ((q >> k) & 1UL) != 0UL
        if is_quote {
          in_quote = !in_quote
        }
        if in_quote {
          expected_inside = expected_inside | (1UL << k)
        }
      }
      assert_eq(inside, expected_inside)
      assert_eq(next_carry, if in_quote { 0xFFFFFFFFFFFFFFFFUL } else { 0UL })
      assert_eq(
        next_carry,
        if (carry != 0UL) != (q.popcnt() % 2 == 1) {
          0xFFFFFFFFFFFFFFFFUL
        } else {
          0UL
        },
      )
      // For non-quote positions the inside bit must equal strict prior parity.
      for k in 0..<64 {
        if ((q >> k) & 1UL) == 0UL {
          let mut prior = carry != 0UL
          for j in 0..<k {
            if ((q >> j) & 1UL) != 0UL {
              prior = !prior
            }
          }
          assert_eq(((inside >> k) & 1UL) != 0UL, prior)
        }
      }
    }
  }
}

///|
test "scalar separators and independent reference agree on random buffers" {
  let mut state = 0x2545F4914F6CDD1DUL
  for trial in 0..<3000 {
    let (s1, w1) = next_rand(state)
    state = s1
    let len = (w1 % 300UL).to_int()
    let delim : Byte = if trial % 2 == 0 { b',' } else { b';' }
    let data = Bytes::makei(len, i => {
      let pick = ((w1 >> (i % 32)) + i.to_uint64() * 17UL) % 12UL
      if pick < 4 {
        b'"'
      } else if pick == 4 {
        b','
      } else if pick == 5 {
        b'\n'
      } else if pick == 6 {
        delim
      } else {
        b't'
      }
    })
    assert_eq(
      find_separators_scalar(data, delim),
      reference_separators(data, delim),
    )
  }
}

///|
test "process_tail_scalar honors start offset, delimiter, initial quote state, and guard views" {
  let mut state = 0x13198A2E03707344UL
  for trial in 0..<300 {
    let (s1, w1) = next_rand(state)
    state = s1
    let len = (w1 % 200UL).to_int()
    let data = Bytes::makei(len, i => {
      let pick = ((w1 >> (i % 32)) + i.to_uint64() * 13UL) % 16UL
      if pick < 4 {
        b'"'
      } else if pick < 7 {
        b','
      } else if pick < 9 {
        b'\n'
      } else if pick == 9 {
        b';'
      } else {
        b'a'
      }
    })
    let delimiter = if trial % 3 == 0 { b';' } else { b',' }
    let start = (w1 % (len + 1).to_uint64()).to_int()
    let in_quote_start = trial % 2 == 0
    for offset in [0, 1, 3, 7] {
      let padded = Bytes::makei(len + offset + 8, i => {
        if i < offset || i >= offset + len {
          b'"' // Guard quotes outside the view must never be read.
        } else {
          data[i - offset]
        }
      })
      let view = padded[offset:offset + len]
      let out : Array[Int32] = []
      process_tail_scalar(view, start, delimiter, in_quote_start, out)
      let expected : Array[Int32] = []
      let mut in_quote = in_quote_start
      for i = start; i < len; i = i + 1 {
        let b = view[i]
        if b == b'"' {
          in_quote = !in_quote
        } else if !in_quote && (b == delimiter || b == b'\n') {
          expected.push(i)
        }
      }
      assert_eq(out, expected)
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "cmp_mask_against_input maps lanes 0..<63 and excludes guard bytes outside view" {
  for needle in [b'"', b',', b'\n', b';'] {
    for pos in 0..<64 {
      let padded = Bytes::makei(88, i => {
        if i >= 12 && i < 12 + 64 && i != 12 + pos {
          b'a'
        } else {
          needle
        }
      })
      let view = padded[12:76]
      let v0 = view.unsafe_extract_v128_aligned(0)
      let v1 = view.unsafe_extract_v128_aligned(16)
      let v2 = view.unsafe_extract_v128_aligned(32)
      let v3 = view.unsafe_extract_v128_aligned(48)
      assert_eq(
        cmp_mask_against_input(v0, v1, v2, v3, @simd.i8x16_splat(needle)),
        1UL << pos,
      )
    }
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "64-byte cmp mask and prefix XOR separator math and flatten_bits match reference" {
  let mut state = 0x9E3779B97F4A7C15UL
  for trial in 0..<4000 {
    let padded = Bytes::makei(80, i => {
      if i < 8 || i >= 72 {
        b'"' // Guard quotes outside the 64-byte block view.
      } else {
        let (ns, w) = next_rand(state)
        state = ns
        let pick = w % 18UL
        if pick < 4UL {
          b'"'
        } else if pick < 8UL {
          b','
        } else if pick < 11UL {
          b'\n'
        } else if pick == 11UL {
          b';'
        } else {
          (b'a'.to_uint64() + w % 26UL).to_byte()
        }
      }
    })
    let view = padded[8:72]
    let delimiter = if trial % 2 == 0 { b',' } else { b';' }
    for initial_quote in [false, true] {
      let carry = if initial_quote { 0xFFFFFFFFFFFFFFFFUL } else { 0UL }
      let v0 = view.unsafe_extract_v128_aligned(0)
      let v1 = view.unsafe_extract_v128_aligned(16)
      let v2 = view.unsafe_extract_v128_aligned(32)
      let v3 = view.unsafe_extract_v128_aligned(48)
      let q = cmp_mask_against_input(v0, v1, v2, v3, @simd.i8x16_splat(b'"'))
      let inside = prefix_xor64(q) ^ carry
      let next_carry = (inside >> 63) * 0xFFFFFFFFFFFFFFFFUL
      let sep = (
          cmp_mask_against_input(v0, v1, v2, v3, @simd.i8x16_splat(delimiter)) |
          cmp_mask_against_input(v0, v1, v2, v3, @simd.i8x16_splat(b'\n'))
        ) &
        inside.lnot()
      let mut expected_sep = 0UL
      let mut in_quote = initial_quote
      for k in 0..<64 {
        let b = view[k]
        if b == b'"' {
          in_quote = !in_quote
        } else if !in_quote && (b == delimiter || b == b'\n') {
          expected_sep = expected_sep | (1UL << k)
        }
      }
      assert_eq(sep, expected_sep)
      assert_eq(next_carry, if in_quote { 0xFFFFFFFFFFFFFFFFUL } else { 0UL })
      let flat : Array[Int32] = []
      flatten_bits(flat, 1000, sep)
      let expected_flat : Array[Int32] = []
      for k in 0..<64 {
        if ((expected_sep >> k) & 1UL) != 0UL {
          expected_flat.push(1000 + k)
        }
      }
      assert_eq(flat, expected_flat)
    }
  }
  // Direct flatten_bits edge cases including zero mask early return.
  let empty : Array[Int32] = []
  flatten_bits(empty, 7, 0UL)
  assert_eq(empty, [])
  let edges : Array[Int32] = []
  flatten_bits(edges, -5, 0x8000000000000001UL)
  assert_eq(edges, [-5, 58])
  let all : Array[Int32] = []
  flatten_bits(all, 0, 0xFFFFFFFFFFFFFFFFUL)
  assert_eq(all.length(), 64)
  for i in 0..<64 {
    assert_eq(all[i], i)
  }
}

///|
#cfg(any(target="native", target="wasm"))
test "find_separators_vector and separators_fast match reference on tails, alignments, and guards" {
  let delimiters = [b',', b';', b'\t', b'\n', b'\r', b'\x00']
  let mut state = 0x517CC1B727220A95UL
  // Every length 0..520 exercises <64 tails, exact blocks, and multi-block loops.
  for len in 0..<521 {
    let delim = delimiters[len % delimiters.length()]
    let padded = Bytes::makei(len + 16, i => {
      if i < 8 || i >= 8 + len {
        b'"'
      } else {
        let (ns, w) = next_rand(state)
        state = ns
        let pick = w % 14UL
        if pick < 3UL {
          b'"'
        } else if pick == 3UL {
          b','
        } else if pick == 4UL {
          b'\n'
        } else if pick == 5UL {
          b'\r'
        } else if pick == 6UL {
          delim
        } else {
          b'x'
        }
      }
    })
    let view = padded[8:8 + len]
    let expected = reference_separators(view, delim)
    assert_eq(find_separators_scalar(view, delim), expected)
    assert_eq(find_separators_vector(view, delim), expected)
    assert_eq(separators_fast(view, delim), expected)
  }
  // Odd/even quote runs and delimiters straddling every 64-byte phase 0..<63.
  for align in 0..<64 {
    for quote_count in [1, 2, 3, 4, 5, 6] {
      let buf = Bytes::makei(700, i => {
        let rel = i - (128 + align)
        if rel >= 0 && rel < 260 {
          if rel < quote_count {
            b'"'
          } else if rel % 5 == 0 {
            b','
          } else if rel % 7 == 0 {
            b'\n'
          } else if rel >= 60 && rel < 60 + quote_count {
            b'"'
          } else {
            b'm'
          }
        } else {
          b'm'
        }
      })
      let expected = reference_separators(buf, b',')
      assert_eq(find_separators_vector(buf, b','), expected)
      assert_eq(find_separators_scalar(buf, b','), expected)
      for shift in [0, 1, 3, 7, 15] {
        let sub = buf[shift:buf.length() - (16 - shift)]
        let expected_sub = reference_separators(sub, b',')
        assert_eq(find_separators_vector(sub, b','), expected_sub)
        assert_eq(find_separators_scalar(sub, b','), expected_sub)
      }
    }
  }
  // Escaped quote pairs ("") straddling 64-byte boundaries 62/63/64 and 255/256.
  for boundary in [64, 128, 192, 256, 512] {
    for offset in (boundary - 3)..<(boundary + 3) {
      for tail_quotes in 0..<3 {
        let buf = Bytes::makei(boundary + 80, i => {
          if i == offset ||
            i == offset + 1 ||
            i == offset + 70 ||
            (i >= boundary + 60 && i < boundary + 60 + tail_quotes) {
            b'"'
          } else if i == offset + 2 || i == boundary + 40 || i == boundary + 59 {
            b','
          } else {
            b'z'
          }
        })
        assert_eq(
          find_separators_vector(buf, b','),
          reference_separators(buf, b','),
        )
      }
    }
  }
}

///|
test "first_invalid_utf8_offset agrees with core utf8 decode and minimal prefix property" {
  let boundary_bytes : Array[Byte] = [
    0x00, 0x41, 0x7F, 0x80, 0x8F, 0x90, 0x9F, 0xA0, 0xBF, 0xC0, 0xC1, 0xC2, 0xDF,
    0xE0, 0xE1, 0xEC, 0xED, 0xEE, 0xEF, 0xF0, 0xF1, 0xF3, 0xF4, 0xF5, 0xFF,
  ]
  let samples : Array[Bytes] = [
    b"", b"\xEF\xBB\xBF", b"\xC2\x80", b"\xE0\xA0\x80", b"\xF4\x8F\xBF\xBF", b"\xED\xA0\x80",
    b"\xF4\x90\x80\x80", b"\xE0\x80\x80", b"\xC0\xAF",
  ]
  for b in boundary_bytes {
    samples.push(Bytes::make(1, b))
    for b2 in boundary_bytes {
      let arr = FixedArray::make(2, b'\x00')
      arr[0] = b
      arr[1] = b2
      samples.push(arr.unsafe_reinterpret_as_bytes())
    }
  }
  let mut state = 0xB7E151628AED2A6BUL
  for _ in 0..<20000 {
    let (s1, w1) = next_rand(state)
    state = s1
    let len = (w1 % 10UL).to_int()
    let buf = Bytes::makei(len, i => {
      let pick = ((w1 >> (i * 3)) ^ (i.to_uint64() * 97UL)) % 4UL
      if pick == 0UL {
        boundary_bytes[(i * 7 + (w1 % 23UL).to_int()) % boundary_bytes.length()]
      } else if pick == 1UL {
        (0x80UL + w1 % 0x40UL).to_byte()
      } else {
        (w1 % 0x100UL).to_byte()
      }
    })
    samples.push(buf)
  }
  for sample in samples {
    let padded = Bytes::makei(sample.length() + 2, i => {
      if i == 0 || i == sample.length() + 1 {
        0xFF
      } else {
        sample[i - 1]
      }
    })
    let view = padded[1:1 + sample.length()]
    let found = first_invalid_utf8_offset(view)
    let decoded = try_utf8_decode(view)
    match (found, decoded) {
      (None, Some(_)) => ()
      (Some(off), None) => {
        assert_true(off >= 0 && off < view.length())
        assert_true(try_utf8_decode(view[:off]) is Some(_))
        assert_true(try_utf8_decode(view[:off + 1]) is None)
      }
      _ => fail("UTF-8 validity mismatch between helper and core decode")
    }
  }
}
