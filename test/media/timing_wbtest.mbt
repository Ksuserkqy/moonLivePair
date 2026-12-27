///|
/// Widen the media header, preserving the rest of the Apple export.
/// mdat precedes moov, so the chunk offsets are unchanged.
fn wide_time(movie : Bytes, high : Int32) -> Bytes {
  let header = be32(44) +
    b"mdhd\x01\x00\x00\x00" +
    be32(0) +
    movie[6757:6761].to_owned() +
    be32(0) +
    movie[6761:6769].to_owned() +
    be32(high) +
    movie[6769:6777].to_owned()
  let mut result = movie[:6745].to_owned() + header + movie[6777:].to_owned()
  for (at, length) in [(6417, 1104), (6533, 816), (6737, 612)] {
    result = replaced(result, at, be32(length + 12))
  }
  result
}

///|
test "MOV uses media ticks before edits, including version 1 and variable deltas" {
  let id = @metadata.parse(Mov, motion)
  // The fixture presents one second from 24,576 ticks at 16,384 Hz.
  // Its movie duration (1,000 movie ticks) must not replace the media duration.
  assert_eq(@metadata.parse(Mov, wide_time(motion, 0)), id)
  let last_only = replaced(replaced(motion, 7145, be32(0)), 7153, be32(24576))
  assert_eq(@metadata.parse(Mov, last_only), id)
  // The two runs cover three samples and one sample respectively.
  // Four 2^30 deltas must total 2^32, not zero after truncation.
  let large = replaced(
    replaced(replaced(motion, 6769, be32(0)), 7145, be32(1073741824)),
    7153,
    be32(1073741824),
  )
  assert_eq(@metadata.parse(Mov, wide_time(large, 1)), id)
  assert_true(
    parse_error(Mov, wide_time(large, 2)) is Some(@metadata.Malformed),
  )
  // A large unsigned sample delta still fits the 64-bit calculation.
  let unsigned = replaced(last_only, 7153, b"\x80\x00\x00\x01")
  assert_eq(
    @metadata.parse(Mov, replaced(unsigned, 6769, b"\x80\x00\x00\x01")),
    id,
  )
}

///|
test "zero clocks and inconsistent sample timelines cannot verify a backup" {
  let good = [("x.heic", still), ("x.mov", motion)]
  for
    invalid in [
      replaced(motion, 6429, b"free"), // no movie header
      replaced(motion, 6445, be32(0)), // zero movie time scale
      replaced(motion, 6449, be32(0)), // zero movie duration
      replaced(motion, 6749, b"free"), // no media header
      replaced(motion, 6753, b"\x01"), // version 1 without room for 64-bit fields
      replaced(motion, 6765, be32(0)), // zero media time scale
      replaced(motion, 6769, be32(0)), // no media duration
      replaced(motion, 6769, be32(24575)), // one tick too short
      replaced(motion, 7145, be32(0)), // first run loses 12,288 ticks
      replaced(motion, 7153, be32(12289)), // one tick too long
      replaced(wide_time(motion, 0), 6773, be32(0)), // wide header time scale
    ] {
    assert_true(parse_error(Mov, invalid) is Some(@metadata.Malformed))
    let bad = [("x.heic", still), ("x.mov", invalid)]
    let both = @audit.verify_bytes(bad, bad)
    assert_true(both.review)
    assert_eq(both.original_pairs, 0)
    assert_eq(both.complete_byte_identical_pairs, 0)
    let copy = @audit.verify_bytes(good, bad)
    assert_eq(copy.original_pairs, 1)
    assert_eq(copy.complete_byte_identical_pairs, 0)
    assert_eq(copy.unresolved_backup[0].name, "B2")
    assert_eq(copy.checklist.items[0].occupied_by, ["B2"])
    assert_eq(@audit.preview(copy, ["O2"]).unwrap().decision, "block")
  }
  for
    unsupported in [
      replaced(motion, 6433, b"\x02"),
      replaced(motion, 6756, b"\x01"),
      replaced(motion, 6769, b"\xff\xff\xff\xff"),
      wide_time(motion, 1048576),
    ] {
    assert_true(parse_error(Mov, unsupported) is Some(@metadata.Unsupported))
  }
}
