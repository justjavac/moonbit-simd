///|
/// Local SplitMix64 step for deterministic blackbox separator fuzzing.
fn sep_next_rand(state : UInt64) -> (UInt64, UInt64) {
  let s = state + 0x9E3779B97F4A7C15UL
  let mut z = s
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z = z ^ (z >> 31)
  (s, z)
}

///|
/// Independent byte-by-byte quote/delimiter state machine (no package calls).
fn sep_reference(data : BytesView, delimiter : Byte) -> Array[Int32] {
  let out : Array[Int32] = []
  let mut inside = false
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i]
    if b == b'"' {
      inside = !inside
    } else if !inside {
      if b == delimiter || b == b'\n' {
        out.push(i)
      }
    }
  }
  out
}

///|
/// Checks `find_separators` against the independent state machine on both paths.
fn assert_separators_match(data : BytesView, delimiter : Byte) -> Unit raise {
  let expected = sep_reference(data, delimiter)
  let scalar = @csv.find_separators(data, delimiter~, simd=false)
  let vector = @csv.find_separators(data, delimiter~, simd=true)
  assert_eq(scalar, expected)
  assert_eq(vector, expected)
  for i = 1; i < expected.length(); i = i + 1 {
    assert_true(expected[i - 1] < expected[i])
    assert_true(expected[i] < data.length())
  }
}

///|
test "find_separators upstream simdcsv contract and escaped quote pairs" {
  // Upstream README-style example: separators at byte 0 and byte 12 only.
  let data = b",\"foo\"\"bar,\","
  assert_eq(@csv.find_separators(data), [0, 12])
  assert_eq(@csv.find_separators(data, simd=false), [0, 12])
  assert_eq(@csv.find_separators(b"", delimiter=b',', simd=false), [])
  assert_eq(@csv.find_separators(b"", delimiter=b',', simd=true), [])
  assert_eq(@csv.find_separators(b"abc", delimiter=b',', simd=true), [])
  assert_eq(
    @csv.find_separators(b"field,value\n1,2\n", delimiter=b',', simd=true),
    [5, 11, 13, 15],
  )
  // CRLF: only LF positions are separators; CR and LF inside quotes ignored.
  let crlf = b"a,b\r\n\"c\r\nd\",e\r\n"
  assert_eq(@csv.find_separators(crlf), [1, 4, 11, 14])
  assert_eq(crlf[4], b'\n')
  assert_separators_match(crlf, b',')
  // CR alone is not a separator unless delimiter is CR.
  assert_eq(@csv.find_separators(b"a\rb,c", delimiter=b',', simd=true), [3])
  assert_eq(@csv.find_separators(b"a\rb,c", delimiter=b'\r', simd=true), [1])
  assert_eq(@csv.find_separators(b"a\rb,c", delimiter=b'\r', simd=false), [1])
  assert_eq(@csv.find_separators(b"a\nb", delimiter=b'\n', simd=true), [1])
  assert_eq(@csv.find_separators(b"a\nb", delimiter=b'\n', simd=false), [1])
}

///|
test "find_separators is stage-1 parity without field-quote grammar validation" {
  // Stray quote in an unquoted field toggles parity in stage 1 (like upstream).
  assert_eq(@csv.find_separators(b"ab\"cd,ef", simd=true), [])
  assert_eq(@csv.find_separators(b"ab\"cd,ef", simd=false), [])
  assert_eq(@csv.find_separators(b"ab\"cd,ef\",gh", simd=true), [9])
  assert_eq(@csv.find_separators(b"ab\"cd,ef\",gh", simd=false), [9])
  assert_separators_match(b"ab\"cd,ef\",gh", b',')
}

///|
test "find_separators custom delimiters tab and semicolon" {
  let data = b"a\t\"b\tc\"\nd;e;\"f;g\"\t"
  assert_eq(@csv.find_separators(data, delimiter=b'\t'), [1, 7, 17])
  assert_eq(@csv.find_separators(data, delimiter=b';'), [7, 9, 11])
  assert_separators_match(data, b'\t')
  assert_separators_match(data, b';')
  assert_separators_match(data, b'\x00')
}

///|
test "find_separators differential fuzz over 25000 buffers, phases, and guard subviews" {
  let delimiters : Array[Byte] = [b',', b';', b'\t', b'\r', b'\n']
  let mut state = 0xDEADBEEFCAFEBABEUL
  for trial in 0..<25000 {
    let (s1, w1) = sep_next_rand(state)
    let (s2, w2) = sep_next_rand(s1)
    state = s2
    let mode = trial % 6
    let len = if mode == 0 {
      (w1 % 65UL).to_int() // very short, around one 64-byte block
    } else if mode == 1 {
      64 + (w1 % 192UL).to_int() // 64..255 around block boundaries
    } else if mode == 2 {
      240 + (w1 % 40UL).to_int() // around 256-byte (4-block) boundary
    } else {
      (w1 % 600UL).to_int()
    }
    let quote_mod = match trial % 5 {
      0 => 12UL // ~8% quotes
      1 => 5UL // ~20% quotes
      2 => 3UL // ~33% quotes
      3 => 25UL // 4% quotes
      _ => 8UL
    }
    let delim = delimiters[(w2 % delimiters.length().to_uint64()).to_int()]
    let raw = Bytes::makei(len, i => {
      let (ns, w) = sep_next_rand(w2 + i.to_uint64() * 0x100000001B3UL)
      state = ns
      if mode == 5 {
        // Structured runs of adjacent quotes ("" runs) mixed with delimiters.
        let cycle = (i + (w1 % 7UL).to_int()) / 3 % 6
        if cycle == 0 || cycle == 1 {
          b'"'
        } else if cycle == 2 {
          b','
        } else if cycle == 3 {
          b'\n'
        } else if cycle == 4 {
          delim
        } else {
          b'q'
        }
      } else {
        let pick = w % quote_mod + (w >> 8) % 100UL
        if w % quote_mod < quote_mod >> 1 && (w >> 12) % 3UL == 0UL {
          b'"'
        } else if pick % 10UL < 2UL {
          delim
        } else if pick % 13UL == 0UL {
          b'\n'
        } else if pick % 17UL == 0UL {
          b'\r'
        } else {
          (0x61UL + w % 20UL).to_byte()
        }
      }
    })
    // Guard bytes outside the view contain quotes, delimiters, and newlines.
    let prefix = (w1 % 17UL).to_int()
    let suffix = (w2 % 17UL).to_int()
    let padded = Bytes::makei(prefix + len + suffix, i => {
      if i < prefix || i >= prefix + len {
        if i % 3 == 0 {
          b'"'
        } else if i % 3 == 1 {
          b','
        } else {
          b'\n'
        }
      } else {
        raw[i - prefix]
      }
    })
    let view = padded[prefix:prefix + len]
    let expected = sep_reference(view, delim)
    assert_eq(@csv.find_separators(view, delimiter=delim, simd=false), expected)
    assert_eq(@csv.find_separators(view, delimiter=delim, simd=true), expected)
    assert_eq(@csv.find_separators(raw, delimiter=delim, simd=true), expected)
  }
  // Every phase mod 64 with odd and even quotes exactly at block seams.
  for phase in 0..<64 {
    for total_quotes in 0..<7 {
      let len = 200 + phase
      let raw = Bytes::makei(len, i => {
        let rel = i - (64 - phase + 64) // quote cluster straddling byte 128
        if rel >= 0 && rel < total_quotes {
          b'"'
        } else if rel == -1 ||
          rel == total_quotes ||
          i == 63 ||
          i == 64 ||
          i == 127 {
          b','
        } else if i == 128 || i == 129 || i == 191 || i == 192 {
          b'\n'
        } else {
          b'k'
        }
      })
      assert_separators_match(raw, b',')
      // Unaligned view shifted by 1 and 3 bytes with guard commas/quotes.
      assert_separators_match(raw[1:len - 1], b',')
      assert_separators_match(raw[3:len], b',')
    }
  }
}
