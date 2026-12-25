// Auto-generated verbatim mirrors of api.mbt, README.mbt.md, and README.md
// `mbt check` block bodies so scoped `moon check` typechecks every statement on
// all 4 targets and CI executes them both here and as doc tests.

///|
test "mirror api.mbt doc block 1" {
  let raw = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  assert_eq(
    try! @inflate.inflate(raw[:], max_output=32, expected_size=11),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(raw[:], max_output=32, expected_size=11, simd=false),
    b"hello world",
  )
  assert_eq(try! @inflate.inflate(b"\x03\x00"[:], max_output=0), b"")
}

///|
test "mirror api.mbt doc block 2" {
  let raw = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let err = try @inflate.inflate(raw[:], max_output=5) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(err, Some(@inflate.OutputOverflow(limit=5)))
  assert_eq(
    try! @inflate.inflate(
      b"\x01\x0b\x00\xf4\xff\x68\x65\x6c\x6c\x6f\x20\x77\x6f\x72\x6c\x64"[:],
      max_output=11,
      simd=false,
    ),
    b"hello world",
  )
}

///|
test "mirror README.mbt.md block 1" {
  // Python zlib.compressobj(6, zlib.DEFLATED, -15) of b"hello world".
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  assert_eq(
    try! @inflate.inflate(fixed_hello[:], max_output=32),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(
      fixed_hello[:],
      max_output=11,
      expected_size=11,
      simd=false,
    ),
    b"hello world",
  )
  // Unaligned view at backing offset 1 with canary bytes around it.
  let padded = b"\xa5\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00\x5a"
  let view = padded[1:14]
  assert_eq(view.start_offset(), 1)
  assert_eq(
    try! @inflate.inflate(view, max_output=11, expected_size=11),
    b"hello world",
  )
  // Level 0 stored form and empty fixed block from Python C zlib.
  let stored = b"\x01\x0b\x00\xf4\xff\x68\x65\x6c\x6c\x6f\x20\x77\x6f\x72\x6c\x64"
  assert_eq(try! @inflate.inflate(stored[:], max_output=11), b"hello world")
  assert_eq(
    try! @inflate.inflate(b"\x03\x00"[:], max_output=0, expected_size=0),
    b"",
  )
}

///|
test "mirror README.mbt.md block 2" {
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let over = try @inflate.inflate(fixed_hello[:], max_output=10) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(over, Some(@inflate.OutputOverflow(limit=10)))
  let mismatch = try
    @inflate.inflate(fixed_hello[:], max_output=32, expected_size=12)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(mismatch, Some(@inflate.LengthMismatch(expected=12, actual=11)))
  let stored_err = try
    @inflate.inflate(b"\x01\x01\x00\x00\x00"[:], max_output=32)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(stored_err, Some(@inflate.InvalidBlockType(offset=1)))
  let btype3 = try @inflate.inflate(b"\x07"[:], max_output=32) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(btype3, Some(@inflate.InvalidBlockType(offset=0)))
}

///|
test "mirror README.md block 1" {
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let stored_hello = b"\x01\x0b\x00\xf4\xff\x68\x65\x6c\x6c\x6f\x20\x77\x6f\x72\x6c\x64"
  assert_eq(
    try! @inflate.inflate(fixed_hello[:], max_output=32),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(
      fixed_hello[:],
      max_output=11,
      expected_size=11,
      simd=false,
    ),
    b"hello world",
  )
  let padded = b"\xa5\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00\x5a"
  assert_eq(
    try! @inflate.inflate(
      padded[1:14],
      max_output=11,
      expected_size=11,
      simd=true,
    ),
    b"hello world",
  )
  assert_eq(
    try! @inflate.inflate(stored_hello[:], max_output=11),
    b"hello world",
  )
  assert_eq(try! @inflate.inflate(b"\x03\x00"[:], max_output=0), b"")
}

///|
test "mirror README.md block 2" {
  let fixed_hello = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00"
  let e1 = try @inflate.inflate(fixed_hello[:], max_output=10) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e1, Some(@inflate.OutputOverflow(limit=10)))
  let e2 = try
    @inflate.inflate(fixed_hello[:], max_output=32, expected_size=12)
  catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e2, Some(@inflate.LengthMismatch(expected=12, actual=11)))
  let e3 = try @inflate.inflate(b"\x07"[:], max_output=32) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
  assert_eq(e3, Some(@inflate.InvalidBlockType(offset=0)))
  // Trailing whole bytes after the BFINAL block are ignored by this API.
  let with_tail = b"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00\x99\x88"
  assert_eq(
    try! @inflate.inflate(with_tail[:], max_output=11, expected_size=11),
    b"hello world",
  )
}
