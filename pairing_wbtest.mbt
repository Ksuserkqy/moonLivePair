///|
test "three source pairs, one preserved" {
  let trees = enumerate("fixtures/original", "fixtures/backup")
  let report = verify_trees(trees[0], trees[1], true)
  assert_eq(report.complete_byte_identical_pairs, 1)
  assert_eq(report.original_pairs, 3)
  assert_true(report.groups[0].complete && report.groups[0].review)
  assert_eq(report.files[0].exact_copies, ["IMG_001.JPG", "IMG_002.JPG"])
  assert_true(report.files[2].status == Missing)
  assert_true(report.files[5].status == BytesChanged)
}

///|
fn asset_id(name : String, bytes : Bytes) -> String? {
  asset(0, name, bytes).file.id.to_option()
}

///|
test "ignore absent metadata" {
  assert_true(asset_id("a.jpg", b"Apple iOS") is None)
  assert_true(asset_id("a.mov", b"keys") is None)
}

///|
test "renaming is harmless but matching filenames do not prove identity" {
  let trees = enumerate("fixtures/original", "fixtures/backup")
  let first = inspect_tree(trees[0])[1]
  let b = inspect_tree(trees[1])
  assert_true(b.any(x => x.name == first.name && x.id != first.id))
  assert_eq(verify_trees(trees[0], trees[1], true).files[1].exact_copies, [
    "renamed.MOV",
  ])
}

///|
fn patch(bytes : Bytes, at : Int32, replacement : Bytes) -> Bytes {
  bytes[:at].to_owned() +
  replacement +
  bytes[at + replacement.length():].to_owned()
}

///|
test "macOS HEIC and JPEG share a UUID but cannot replace each other's bytes" {
  let jpg = read_bytes("fixtures/original/IMG_001.JPG")
  let heic = read_bytes("fixtures/formats/synthetic.heic")
  let id = Some("01900000-0000-4100-8000-000000000001")
  assert_eq(asset_id("a.HeIc", heic), id)
  assert_eq(asset_id("a.jpeg", jpg), id)
  assert_eq(asset_id("a.mov", heic), None)
  let source = asset(0, "a.heic", heic)
  let changed = patch(heic, heic.length() - 1, b"\x00")
  assert_eq(asset_id("b.heic", changed), id)
  for other in [asset(0, "b.heic", changed), asset(0, "c.jpg", jpg)] {
    assert_true(verify([source], [other]).files[0].status == BytesChanged)
  }
}

///|
test "reject every truncated prefix and short range read" {
  for
    path in [
      "original/IMG_001.JPG", "original/IMG_001.MOV", "formats/synthetic.heic", "formats/avfoundation.MOV",
      "grid/synthetic-grid.heic",
    ] {
    let b = read_bytes("fixtures/" + path)
    assert_true(asset_id(path, b) is Some(_))
    for n in 0..<b.length() {
      assert_true(asset_id(path, b[:n].to_owned()) is None)
    }
  }
  let short = try {
    ignore(@metadata.parse_ranges(Mov, 128, (_, _) => b""[:]))
    false
  } catch {
    @metadata.ReadError => true
    _ => false
  }
  assert_true(short)
}

///|
test "Exif is scoped to APP1, its MakerNote and the declared ASCII field" {
  let jpg = read_bytes("fixtures/original/IMG_001.JPG")
  // Turn APP1 into a comment, then try a duplicate Exif segment.
  assert_eq(asset_id("x.jpg", patch(jpg, 21, b"\xfe")), None)
  assert_eq(asset_id("x.jpg", jpg[:168].to_owned() + jpg[20:].to_owned()), None)
  for at in [22, 34, 62, 66, 118, 122, 130, 166] {
    assert_eq(asset_id("x.jpg", patch(jpg, at, b"\xff\xff\xff\xff")), None)
  }
  let little = patch(
    jpg, 30, b"II\x2a\x00\x08\x00\x00\x00\x01\x00\x69\x87\x04\x00\x01\x00\x00\x00\x1a\x00\x00\x00",
  )
  let little = patch(
    little, 56, b"\x03\x00\x7c\x92\x07\x00\x45\x00\x00\x00\x44\x00\x00\x00",
  )
  assert_eq(asset_id("x.jpg", little), asset_id("x.jpg", jpg))
}

///|
test "QuickTime never reads keys from media data or a displaced box" {
  let mov = read_bytes("fixtures/original/IMG_001.MOV")
  // Rename moov to mdat, leaving all metadata signatures in the file.
  assert_eq(asset_id("x.mov", patch(mov, 6421, b"mdat")), None)
  for at in [0, 6417, 7262, 7274, 7278, 7339, 7347, 7355, 7363, 7371] {
    assert_eq(asset_id("x.mov", patch(mov, at, b"\xff\xff\xff\xff")), None)
  }
  let mut requested = 0
  let mut timing_bytes = 0
  let mut touched_samples = false
  let id = @metadata.parse_ranges(Mov, mov.length(), (at, n) => {
    if at < 6417 && at + n > 36 {
      touched_samples = true
    }
    // Only the two header version/flag words, their clocks and the
    // stts delta are new. Keep the original metadata budget separate.
    if (at >= 6433 && at + n <= 6437) ||
      (at >= 6445 && at + n <= 6453) ||
      (at >= 6685 && at + n <= 6689) ||
      (at >= 6697 && at + n <= 6705) ||
      (at >= 7061 && at + n <= 7065) {
      timing_bytes += n
    } else {
      requested += n
    }
    mov[at:at + n]
  })
  assert_eq(id, "01900000-0000-4100-8000-000000000001")
  assert_true(requested < 512)
  assert_eq(timing_bytes, 28)
  assert_false(touched_samples)
}

///|
test "HEIC rejects unrelated descriptors, external extents and large lengths" {
  let bytes = read_bytes("fixtures/formats/synthetic.heic")
  for at in [8, 36, 129, 182, 211, 454, 474, 478, 482, 490, 502] {
    assert_eq(asset_id("x.heic", patch(bytes, at, b"\xff\xff\xff\xff")), None)
  }
}

///|
test "direct QuickTime metadata without FullBox flags, duplicate atom refused" {
  let mov = read_bytes("fixtures/original/IMG_001.MOV")
  // Rewrap the synthetic metadata as moov/meta and preserve its key table.
  let meta = b"\x00\x00\x00\xdemeta" + mov[7229:].to_owned()
  let prefix = mov[:6417].to_owned()
  let children = mov[6425:7209].to_owned()
  let direct = prefix + b"\x00\x00\x03\xf6moov" + children + meta
  assert_eq(
    asset_id("direct.mov", direct),
    Some("01900000-0000-4100-8000-000000000001"),
  )
  let conflict = prefix + b"\x00\x00\x04\xd4moov" + children + meta + meta
  assert_eq(asset_id("conflict.mov", conflict), None)
}

///|
test "header identity alone cannot stand in for the media role" {
  let jpg = read_bytes("fixtures/original/IMG_001.JPG")
  // Change SOF to a comment, or remove its dimensions while retaining Exif.
  assert_eq(asset_id("x.jpg", patch(jpg, 227, b"\xfe")), None)
  assert_eq(asset_id("x.jpg", patch(jpg, 231, b"\x00\x00")), None)
  // A lossless or repeated frame must not be hidden by the valid one.
  for marker in [b"\xc0", b"\xc3", b"\xcf"] {
    let extra = jpg[:227].to_owned() + marker + jpg[228:245].to_owned()
    assert_eq(asset_id("x.jpg", extra + jpg[226:].to_owned()), None)
  }
  let mov = read_bytes("fixtures/formats/avfoundation.MOV")
  assert_eq(asset_id("x.mov", patch(mov, 6793, b"soun")), None)
  let heic = read_bytes("fixtures/formats/synthetic.heic")
  // Corrupt just the primary HEVC extent, not the Exif item's range.
  for
    replacement in [
      b"\x7f\xff\xff\xff", b"\x00\x00\x01\xf6", b"\x00\x00\x00\x04",
    ] {
    assert_eq(asset_id("x.heic", patch(heic, 464, replacement)), None)
  }
  assert_eq(asset_id("x.heic", patch(heic, 468, b"\x00\x00\x00\x00")), None)
}

///|
test "Apple system exports form a pair but are not byte copies of the inputs" {
  let trees = enumerate("fixtures/formats", "fixtures/original")
  let report = verify_trees(trees[0], trees[1], false)
  assert_eq(report.original_pairs, 1)
  assert_eq(report.complete_byte_identical_pairs, 0)
  assert_true(report.files.all(row => row.status == BytesChanged))
}
