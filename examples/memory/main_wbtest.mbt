///|
test "embedded HEIC/MOV survive renaming and splitting is detectable" {
  let source = [("photo.heic", still), ("clip.mov", motion)]
  let report = audit_buffers(source, [
    ("renamed.mov", motion),
    ("copy.HEIC", still),
  ])
  assert_eq(report.original_pairs, 1)
  assert_eq(report.complete_byte_identical_pairs, 1)
  assert_false(report.review)
  assert_eq(report.files[0].exact_copies, ["copy.HEIC"])
  let plan = @audit.preview(report, ["O1", "B1"]).unwrap()
  assert_eq(plan.decision, "block")
  assert_eq(plan.split_groups, [1])
  assert_eq(plan.lost_roles, [])
}

///|
test "equivalent identifiers in converted JPEG and HEIC do not establish an exact copy" {
  let source = [("photo.heic", still), ("clip.mov", motion)]
  let report = audit_buffers(source, [
    ("renamed.mov", motion),
    ("photo.jpg", jpeg),
  ])
  assert_eq(report.original_pairs, 1)
  assert_eq(report.complete_byte_identical_pairs, 0)
  assert_eq(report.files[0].changed_copies, ["photo.jpg"])
  assert_true(report.review)
}

///|
test "a large JPEG requires a readable end marker and skips the media payload" {
  let size = 2147483647
  fn inspect_tail(tail : Bytes) -> @audit.File {
    @audit.identify(0, "large.jpg", size, (at, n) => {
      if at == size - 2 && n == 2 {
        tail[:]
      } else if at >= 0 && at <= jpeg.length() - 2 - n {
        jpeg[at:at + n]
      } else {
        b""[:]
      }
    })
  }
  assert_true(
    inspect_tail(b"\xff\xd9").id is Ok("01900000-0000-4100-8000-000000000001"),
  )
  assert_true(inspect_tail(b"\xff\x00").id is Err(@audit.Malformed))
  assert_true(inspect_tail(b"\xff").id is Err(@audit.Unreadable))
}

///|
test "a video track with broken chunk references cannot establish a pair" {
  // The Apple fixture has four samples in two chunks. Only mutate metadata
  // in memory, preserving the content identifier and the track handler.
  fn edit(at : Int32, replacement : Bytes) -> Bytes {
    motion[:at].to_owned() +
    replacement +
    motion[at + replacement.length():].to_owned()
  }
  let original = [("photo.heic", still), ("movie.mov", motion)]
  let changed = [("photo.heic", still), ("movie.mov", edit(40, b"\x61"))]
  assert_true(
    audit_buffers(original, changed).files[1].status == @audit.BytesChanged,
  )
  for
    broken in [
      edit(6942, b"\x00\x00\x00\x00"), // external media data
      edit(6984, b"\x00\x02"), // absent data reference
      edit(7002, b"\x00\x00"), // empty video frame
      edit(7137, b"\xff\xff\xff\xff"), // overflowing timing entry count
      edit(7141, b"\x00\x00\x00\x05"), // timing count disagrees with sizes
      edit(7265, b"\x00\x00\x00\x02"), // skipped the first chunk
      edit(7269, b"\x00\x00\x00\x05"), // more samples than sizes
      edit(7273, b"\x00\x00\x00\x02"), // absent description
      edit(7277, b"\x00\x00\x00\x01"), // duplicate first chunk
      edit(7281, b"\x00\x00\x00\x00"), // empty run
      edit(7305, b"\x7f\xff\xff\xff"), // excessive sample count
      edit(7309, b"\x00\x00\x00\x00"), // empty video sample
      edit(7309, b"\x7f\xff\xff\xff"), // impossible sum
      edit(7329, b"free"), // omitted offset table
      edit(7337, b"\x00\x00\x00\x01"), // truncated offset count
      edit(7341, b"\x00\x00\x00\x08"), // inside ftyp
      edit(7345, b"\x00\x00\x00\x24"), // overlaps the first chunk
      edit(7345, b"\x00\x00\x15\xc3"), // crosses the end of mdat
      edit(7345, b"\x00\x01\x00\x00"), // outside the file
    ] {
    let bad = [("photo.heic", still), ("movie.mov", broken)]
    let both = audit_buffers(bad, bad)
    assert_eq(both.original_pairs, 0)
    assert_eq(both.complete_byte_identical_pairs, 0)
    assert_true(both.review)
    let copy = audit_buffers(original, bad)
    assert_eq(copy.original_pairs, 1)
    assert_eq(copy.complete_byte_identical_pairs, 0)
    assert_eq(copy.unresolved_backup.length(), 1)
  }
}

///|
test "a 12-tile Apple HEIC needs every reference and extent, even for identical copies" {
  fn audit_grid(input : Bytes, copy : Bytes) -> @audit.Report {
    audit_buffers([("photo.heic", input), ("film.mov", motion)], [
      ("different-name.heic", copy),
      ("clip.mov", motion),
    ])
  }
  let intact = audit_grid(grid_still, grid_still)
  assert_eq(intact.complete_byte_identical_pairs, 1)
  assert_false(intact.review)
  // Fixed offsets are for fixtures/grid/synthetic-grid.heic only.
  // Keep the Exif and the enclosing file size intact in every variant.
  fn edit(at : Int32, replacement : Bytes) -> Bytes {
    grid_still[:at].to_owned() +
    replacement +
    grid_still[at + replacement.length():].to_owned()
  }
  let changed = edit(1253, b"\x11")
  let different = audit_grid(grid_still, changed)
  assert_eq(different.complete_byte_identical_pairs, 0)
  assert_true(different.files[0].status == @audit.BytesChanged)
  for
    broken in [
      edit(455, b"free"), // no dimg link
      edit(459, b"\x00\x0c"), // linked to a different item
      edit(461, b"\xff\xff"), // excessive reference count
      edit(463, b"\x00\x2a"), // no such item
      edit(463, b"\x00\x02"), // duplicate tile
      edit(463, b"\x00\x0d"), // grid refers to itself
      edit(463, b"\x00\x0e"), // Exif cannot be a tile
      edit(159, b"\x00\x01"), // protected tile
      edit(841, b"\x01"), // unsupported grid version
      edit(842, b"\x01"), // declared width needs a longer descriptor
      edit(843, b"\x05"), // rows and references disagree
      edit(845, b"\x00\x00"), // zero output width
      edit(865, b"\x00\x20"), // missing location
      edit(867, b"\x00\x01"), // unsupported tile construction
      edit(869, b"\x00\x01"), // external reference
      edit(873, b"\x7f\xff\xff\xff"), // outside file
      edit(873, b"\x00\x00\x04\x51"), // overlaps Exif
      edit(873, b"\x00\x00\x0b\x75"), // overlaps second tile
      edit(873, b"\x00\x00\x00\x04"), // inside a header
      edit(877, b"\x00\x00\x00\x00"), // empty extent
      edit(877, b"\xff\xff\xff\xff"), // oversized extent
    ] {
    let both = audit_grid(broken, broken)
    assert_eq(both.original_pairs, 0)
    assert_eq(both.complete_byte_identical_pairs, 0)
    assert_true(both.review)
    let backup = audit_grid(grid_still, broken)
    assert_eq(backup.original_pairs, 1)
    assert_eq(backup.complete_byte_identical_pairs, 0)
    assert_eq(backup.unresolved_backup.length(), 1)
  }
}
