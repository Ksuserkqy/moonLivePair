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
  let last = boxes(memory(b"\x00\x00\x00\x00mdatabc"), top=true)
  assert_eq(last[0].body.length, 3)
  let short_brand = memory(b"\x00\x00\x00\x0cftypheic\x00\x00\x00\x00mdatx")
  assert_true(rejected(() => container(short_brand, false)))
}

///|
test "HEIC base-only offsets must still fit and resolve relative to the file" {
  let f = memory(Bytes::make(128, 0))
  let entries = b"\x00\x01\x00\x00\x00\x00\x00\x20\x00\x01\x00\x00\x00\x10" +
    b"\x00\x02\x00\x00\x00\x00\x00\x40\x00\x01\x00\x00\x00\x40"
  let table = memory(b"\x00\x00\x00\x00\x04\x40\x00\x02" + entries)
  let items = locate(f, table, 2, 1, None)
  assert_eq(items.picture.base, 32)
  assert_eq(items.exif.base, 64)
  assert_true(rejected(() => locate(f.part(0, 127), table, 2, 1, None)))
  for
    header in [
      b"\x00\x00\x00\x00\x00\x40\x00\x02", // length is absent
       b"\x00\x00\x00\x00\x04\x44\x00\x02", // index size in version 0
       b"\x00\x00\x00\x00\x04\x40\x10\x01", // item count exceeds limit
    ] {
    assert_true(rejected(() => locate(f, memory(header + entries), 2, 1, None)))
  }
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
  let layout = locate(file, table, 2, 1, Some(idat))
  assert_eq(layout.exif.base, 48)
  assert_eq(layout.picture.base, 164)
  assert_eq(layout.media.map(item => item.base), [48])
  assert_true(rejected(() => locate(file, table, 2, 1, None)))
  assert_true(rejected(() => locate(file, table, 2, 1, Some(idat.part(0, 10)))))
}

///|
test "grid descriptor length and dimensions agree with its tile count" {
  let grid = ImageDimensions::{ primary: (1600, 1080), tile: Some((512, 512)), }
  check_grid(memory(b"\x00\x00\x02\x03\x06\x40\x04\x38"), 12, grid)
  check_grid(memory(b"\x00\x01\x00\x01\x00\x01\x00\x00\x00\x00\x04\x38"), 2, {
    primary: (65536, 1080),
    tile: Some((32768, 1080)),
  })
  for
    raw in [
      b"\x00\x00\x00\x00\x00\x01\x00", b"\x00\x00\x00\x00\x00\x01\x00\x01\x00", b"\x00\x01\x00\x00\x00\x00\x00\x01\x00\x00\x00\x00",
      b"\x00\x02\x00\x00\x00\x01\x00\x01", b"\x00\x00\xff\xff\x00\x01\x00\x01",
    ] {
    assert_true(rejected(() => check_grid(memory(raw), 1, grid)))
  }
}

///|
test "tile extents may be out of order but cannot span multiple media boxes" {
  let f = memory(Bytes::make(128, 0))
  let boxes = [
    Box::{ kind: b"ftyp", body: f.part(8, 8), },
    Box::{ kind: b"mdat", body: f.part(24, 16), },
    Box::{ kind: b"mdat", body: f.part(48, 80), },
  ]
  check_media(boxes, [f.part(50, 78), f.part(24, 16), f.part(48, 2)])
  assert_true(rejected(() => check_media(boxes, [f.part(24, 25)])))
  assert_true(rejected(() => check_media(boxes, [f.part(40, 8)])))
  assert_true(rejected(() => check_media(boxes, [f.part(8, 4)])))
  assert_true(
    rejected(() => check_media(boxes, [f.part(50, 3), f.part(49, 2)])),
  )
}
