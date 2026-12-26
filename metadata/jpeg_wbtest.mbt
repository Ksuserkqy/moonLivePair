///|
test "scan order follows declarations rather than numeric component IDs" {
  // Two components with identifiers 255 and 0. Both are legal.
  let frame = jpeg_frame(
    0xc0,
    memory(b"\x08\x00\x80\x00\x80\x02\xff\x22\x00\x00\x11\x01"),
  )
  jpeg_first_scan(frame, memory(b"\x02\xff\x00\x00\x11\x00\x3f\x00"))
  jpeg_first_scan(frame, memory(b"\x01\x00\x11\x00\x3f\x00"))
  for
    data in [
      b"\x02\x00\x11\xff\x00\x00\x3f\x00", b"\x02\xff\x00\xff\x11\x00\x3f\x00", b"\x01\x01\x00\x00\x3f\x00",
      b"\x00\x00\x3f\x00", b"\x05\xff\x00\x00\x3f\x00",
    ] {
    assert_true(rejected(() => jpeg_first_scan(frame, memory(data))))
  }
}

///|
test "extended sequential and progressive have different initial scans" {
  let header = memory(b"\x0c\x00\x10\x00\x08\x01\x07\x11\x03")
  let extended = jpeg_frame(0xc1, header)
  jpeg_first_scan(extended, memory(b"\x01\x07\x33\x00\x3f\x00"))
  let progressive = jpeg_frame(0xc2, header)
  jpeg_first_scan(progressive, memory(b"\x01\x07\x30\x00\x00\x0d"))
  for
    bad in [
      b"\x01\x07\x01\x00\x00\x00", // ignored AC selector must be zero
       b"\x01\x07\x00\x01\x01\x00", // cannot start with AC
       b"\x01\x07\x00\x00\x00\x10", // cannot start with refinement
       b"\x01\x07\x00\x00\x00\x0e", // excessive point transform
    ] {
    assert_true(rejected(() => jpeg_first_scan(progressive, memory(bad))))
  }
  let scan = memory(b"\x01\x07\x00\x00\x00\x00")
  for n in 0..<scan.length {
    assert_true(rejected(() => jpeg_first_scan(progressive, scan.part(0, n))))
  }
  for n in 0..<header.length {
    assert_true(rejected(() => jpeg_frame(0xc1, header.part(0, n))))
  }
}
