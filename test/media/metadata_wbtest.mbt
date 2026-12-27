///|
/// Substitute one field without changing the length or any other bytes.
fn replaced(data : Bytes, at : Int32, value : Bytes) -> Bytes {
  data[:at].to_owned() + value + data[at + value.length():].to_owned()
}

///|
fn parse_error(
  format : @metadata.Format,
  data : Bytes,
) -> @metadata.MetadataError? {
  try {
    ignore(@metadata.parse(format, data))
    None
  } catch {
    e => Some(e)
  }
}

///|
test "every requested range must be read in full before returning an ID" {
  let cases : Array[(@metadata.Format, Bytes)] = [
    (Jpeg, jpeg),
    (Heic, still),
    (Heic, grid_still),
    (Mov, motion),
  ]
  for entry in cases {
    let (format, data) = entry
    let mut requests = 0
    let id = @metadata.parse_ranges(format, data.length(), (at, n) => {
      requests += 1
      data[at:at + n]
    })
    assert_eq(id, @metadata.parse(format, data))
    assert_true(requests > 0)
    // Fail each read in isolation, including the final identifier read.
    for missing in 0..<requests {
      let mut next = 0
      let result = Ok(
        @metadata.parse_ranges(format, data.length(), (at, n) => {
          let size = if next == missing { n - 1 } else { n }
          next += 1
          data[at:at + size]
        }),
      ) catch {
        e => Err(e)
      }
      assert_true(result is Err(@metadata.ReadError))
    }
  }
}

///|
test "JPEG padding is legal but Exif table references must remain valid" {
  let padded = jpeg[:20].to_owned() + b"\xff" + jpeg[20:].to_owned()
  assert_eq(@metadata.parse(Jpeg, padded), @metadata.parse(Jpeg, jpeg))
  for
    invalid in [
      replaced(jpeg, 21, b"\x00"), // not a marker outside the scan
      replaced(jpeg, 30, b"XX"), // invalid TIFF byte order
      replaced(jpeg, 37, b"\x07"), // points inside the header
      replaced(jpeg, 47, b"\x02"), // two Exif directories
      replaced(jpeg, 51, b"\x0a"), // value points inside the same IFD
      replaced(jpeg, 121, b"\x24"), // missing room for a terminator
    ] {
    let result = parse_error(Jpeg, invalid)
    assert_true(result is Some(@metadata.Malformed))
  }
  let absent = parse_error(Jpeg, replaced(jpeg, 40, b"\x00\x00"))
  assert_true(absent is Some(@metadata.MissingIdentifier))
}

///|
test "HEIC requires an unambiguous relationship to the primary picture" {
  for invalid in [replaced(still, 64, b"soun"), replaced(still, 161, b"mime")] {
    let result = parse_error(Heic, invalid)
    assert_true(result is Some(@metadata.Unsupported))
  }
  let detached = parse_error(Heic, replaced(still, 203, b"free"))
  assert_true(detached is Some(@metadata.MissingIdentifier))
  let another = parse_error(Heic, replaced(still, 212, b"\x03"))
  assert_true(another is Some(@metadata.Ambiguous))
}

///|
fn be32(n : Int32) -> Bytes {
  Bytes::makei(4, i => (n >> ((3 - i) * 8)).to_byte())
}

///|
test "HEIC property associations support both index widths and essential bits" {
  let expected = @metadata.parse(Heic, still)
  // Rebuild the same-size ipma with 32-bit IDs and two 15-bit property
  // indexes instead of the original 16-bit ID and six 7-bit indexes.
  let wide = replaced(
    still,
    425,
    b"\x01\x00\x00\x01" + be32(1) + be32(1) + b"\x02\x00\x03\x80\x06",
  )
  assert_eq(@metadata.parse(Heic, wide), expected)
  assert_eq(@metadata.parse(Heic, replaced(still, 437, b"\x00")), expected)
  for
    invalid in [
      replaced(wide, 439, b"\x07"), // dangling wide index
      replaced(wide, 437, b"\x03"), // third index would cross into iloc
      replaced(still, 217, b"free"), // missing iprp
      replaced(still, 225, b"free"), // missing ipco
      replaced(still, 421, b"free"), // missing ipma
      replaced(still, 429, be32(0)), // trailing entries
      replaced(still, 434, b"\x02"), // associations attached only to Exif
      replaced(still, 434, b"\x03"), // undeclared item
      replaced(still, 438, b"\x00"), // ispe exists but is unreferenced
      replaced(still, 438, b"\x80"), // essential zero index
      replaced(still, 440, b"\x07"), // nonexistent hvcC
      replaced(still, 264, b"free"), // missing ispe
      replaced(still, 272, be32(0)), // width
      replaced(still, 276, be32(0)), // height
      replaced(still, 309, b"free"), // no HEVC configuration
      replaced(still, 335, b"\x02"), // trailing array
      replaced(still, 339, b"\x00\x01"), // undersized NAL unit
      replaced(still, 339, b"\xff\xff"), // unit crosses hvcC boundary
    ] {
    assert_true(parse_error(Heic, invalid) is Some(@metadata.Malformed))
  }
  for
    invalid in [
      replaced(still, 425, b"\x02"), // ipma version
      replaced(still, 428, b"\x02"), // ipma flags
      replaced(still, 429, be32(4097)),
      replaced(still, 268, b"\x01"), // ispe version
      replaced(still, 313, b"\x02"), // hvcC version
      replaced(still, 337, b"\xff\xff"), // excessive unit count
      replaced(grid_still, 751, b"\x84"), // tile references canvas size
    ] {
    assert_true(parse_error(Heic, invalid) is Some(@metadata.Unsupported))
  }
  for
    duplicate in [
      replaced(still, 439, b"\x03"), // two size references
      replaced(still, 441, b"\x86"), // two codec references
      replaced(grid_still, 749, b"\x01"), // two records for tile 1
    ] {
    assert_true(parse_error(Heic, duplicate) is Some(@metadata.Ambiguous))
  }
}

///|
test "invalid HEIC geometry cannot count or justify removing a source" {
  for
    (good, bad) in [
      (still, replaced(still, 272, be32(0))),
      (still, replaced(still, 438, b"\x00")),
      (still, replaced(still, 440, b"\x00")),
      (grid_still, replaced(grid_still, 845, b"\x06\x41")), // width differs from ispe
      (grid_still, replaced(grid_still, 560, be32(399))), // four tiles cover 1596 < 1600
      (grid_still, replaced(grid_still, 564, be32(359))), // three tiles cover 1077 < 1080
      (grid_still, replaced(grid_still, 560, be32(2147483647))),
      (grid_still, replaced(grid_still, 824, b"\x00")), // last tile lacks hvcC
    ] {
    let source = [("x.heic", good), ("x.mov", motion)]
    let broken = [("x.heic", bad), ("x.mov", motion)]
    let both = @audit.verify_bytes(broken, broken)
    assert_true(both.review)
    assert_eq(both.original_pairs, 0)
    assert_eq(both.complete_byte_identical_pairs, 0)
    let result = @audit.verify_bytes(source, broken)
    assert_eq(result.original_pairs, 1)
    assert_eq(result.complete_byte_identical_pairs, 0)
    assert_eq(result.checklist.items[0].occupied_by, ["B1"])
    assert_eq(@audit.preview(result, ["O1"]).unwrap().decision, "block")
  }
}

///|
test "QuickTime metadata must be unique, movie-level and not fragmented" {
  let meta = motion[7349:].to_owned()
  let user = be32(8 + meta.length()) + b"udta" + meta
  let both = replaced(motion, 6417, be32(1104 + user.length())) + user
  let duplicate = parse_error(Mov, both)
  assert_true(duplicate is Some(@metadata.Ambiguous))
  for
    absent in [replaced(motion, 7353, b"free"), replaced(motion, 7415, b"net")] {
    let result = parse_error(Mov, absent)
    assert_true(result is Some(@metadata.MissingIdentifier))
  }
  for other in [motion + be32(8) + b"moof", replaced(motion, 7373, b"vide")] {
    let result = parse_error(Mov, other)
    assert_true(result is Some(@metadata.Unsupported))
  }
}

///|
/// Rebuild just the final stsz and offset atoms of the embedded MOV.
/// All mdat bytes precede moov, so offsets into media stay unchanged.
fn indexed_movie(sizes : Bytes, offsets : Bytes) -> Bytes {
  let mut movie = motion[:7289].to_owned() +
    sizes +
    offsets +
    motion[7349:].to_owned()
  let delta = movie.length() - motion.length()
  // Lengths of moov / trak / mdia / minf / stbl in this synthetic export.
  for item in [(6417, 1104), (6533, 816), (6737, 612), (6826, 523), (6946, 403)] {
    let (at, size) = item
    movie = replaced(movie, at, be32(size + delta))
  }
  movie
}

///|
test "32-bit and 64-bit MOV sample indexes agree and must cover every sample" {
  let sizes = motion[7289:7325].to_owned()
  let narrow = motion[7325:7349].to_owned()
  let wide = be32(32) +
    b"co64" +
    be32(0) +
    be32(2) +
    be32(0) +
    be32(36) +
    be32(0) +
    be32(5570)
  let fixed = be32(20) + b"stsz" + be32(0) + be32(10) + be32(4)
  let id = @metadata.parse(Mov, motion)
  assert_eq(indexed_movie(sizes, narrow), motion)
  assert_eq(@metadata.parse(Mov, indexed_movie(sizes, wide)), id)
  assert_eq(@metadata.parse(Mov, indexed_movie(fixed, narrow)), id)
  let doubled = indexed_movie(sizes, narrow + wide)
  assert_true(parse_error(Mov, doubled) is Some(@metadata.Ambiguous))
  let single = be32(20) + b"stco" + be32(0) + be32(1) + be32(36)
  for
    invalid in [
      indexed_movie(sizes, single), // two stsc runs for one chunk
      indexed_movie(replaced(fixed, 12, be32(2147483647)), narrow),
      replaced(motion, 6930, be32(2)), // missing second data reference
      replaced(motion, 7305, be32(3)), // trailing sample size
      replaced(motion, 7141, be32(2)), // stts covers three of four
      replaced(motion, 7269, be32(2)), // chunks cover three of four
    ] {
    assert_true(parse_error(Mov, invalid) is Some(@metadata.Malformed))
  }
}
