///|
fn[T] rejected(parse : () -> T raise MetadataError) -> Bool {
  try {
    ignore(parse())
    false
  } catch {
    _ => true
  }
}

///|
fn memory(data : Bytes) -> Span {
  { base: 0, length: data.length(), read: (at, n) => data[at:at + n], }
}

///|
test "UUID normalization preserves meaning and rejects empty placeholders" {
  assert_eq(
    uuid(memory(b"ABCDefab-cdef-4ABC-89aB-0123456789Ab")),
    "abcdefab-cdef-4abc-89ab-0123456789ab",
  )
  for
    bytes in [
      b"00000000-0000-0000-0000-000000000000", b"01900000_0000-4100-8000-000000000001",
      b"01900000-0000-4100-8000-00000000000Z", b"01900000-0000-4100-8000-000000000001\x00",
    ] {
    assert_true(rejected(() => uuid(memory(bytes))))
  }
}

///|
test "large, negative and extended sizes stay within the trusted span" {
  let space = memory(b"\x00\x00\x00\x01free\x00\x00\x00\x00\x00\x00\x00\x10")
  assert_eq(boxes(space)[0].body.length, 0)
  assert_true(rejected(() => space.part(2147483647, 4)))
  assert_true(rejected(() => space.part(-1, 1)))
  assert_true(rejected(() => space.part(2, -1)))
  assert_true(rejected(() => space.tail(1).part(0, 2147483647)))
  let large = memory(b"\x00\x00\x00\x01free\x00\x00\x00\x01\x00\x00\x00\x10")
  assert_true(rejected(() => boxes(large)))
  assert_true(rejected(() => boxes(memory(b"\x00\x00\x00\x00free"))))
}

///|
test "iloc version 1 resolves the primary image relative to idat, not file offset 0" {
  let file = memory(Bytes::make(256, 0))
  let idat = file.part(160, 16)
  let table = memory(
    b"\x01\x00\x00\x00\x44\x00\x00\x02" +
    b"\x00\x01\x00\x01\x00\x00\x00\x01\x00\x00\x00\x04\x00\x00\x00\x08" +
    b"\x00\x02\x00\x00\x00\x00\x00\x01\x00\x00\x00\x30\x00\x00\x00\x40",
  )
  let (exif, image, inline) = locate(file, table, 2, 1, Some(idat))
  assert_eq(exif.base, 48)
  assert_eq(image.base, 164)
  assert_true(inline)
  assert_true(rejected(() => locate(file, table, 2, 1, None)))
  assert_true(rejected(() => locate(file, table, 2, 1, Some(idat.part(0, 10)))))
}
