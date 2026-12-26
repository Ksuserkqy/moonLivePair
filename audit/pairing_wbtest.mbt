///|
fn photo(id : String) -> File {
  { index: 0, name: "still", movie: false, size: 1, id: Ok(id), }
}

///|
fn movie(id : String) -> File {
  { index: 1, name: "video", movie: true, size: 1, id: Ok(id), }
}

///|
test "unpaired or repeated originals never count as a complete group" {
  let image = photo("a")
  let clip = movie("a")
  let backup = [image, clip]
  for source in [[], [image], [clip], [image, image, clip], [clip, image, clip]] {
    let report = verify(source, backup, (_, _) => Identical)
    assert_eq(report.complete_byte_identical_pairs, 0)
    assert_eq(report.original_pairs, 0)
    assert_true(report.review)
  }
  let many = Array::make(1000, image)
  let mut comparisons = 0
  let report = verify(many, many, (_, _) => {
    comparisons += 1
    Identical
  })
  assert_eq(comparisons, 0)
  assert_true(report.files.all(row => row.status == Ambiguous))
}

///|
test "unknown metadata never matches even when both files look alike" {
  let bad = { ..photo("x"), id: Err(NoIdentifier), }
  let report = verify([bad], [bad, movie("other")], (_, _) => Identical)
  assert_eq(report.groups.length(), 0)
  assert_true(report.files[0].status == NoIdentifier)
  assert_eq(report.unresolved_backup[0].name, bad.name)
  assert_eq(report.unrelated_backup, ["video"])
  assert_true(report.review)
}

///|
test "one exact copy plus a second candidate is preserved but needs review" {
  let files = [photo("1"), movie("1")]
  let backup = [
    movie("1"),
    { ..photo("1"), name: "edited", size: 2, },
    photo("1"),
  ]
  let mut comparisons = 0
  let report = verify(files, backup, (_, _) => {
    comparisons += 1
    Identical
  })
  assert_eq(comparisons, 2)
  assert_eq(report.complete_byte_identical_pairs, 1)
  assert_true(report.review && report.groups[0].review)
  assert_eq(report.files[0].changed_copies, ["edited"])
  assert_eq(report.files[0].exact_copies, ["still"])
  let clean = verify(files, files, (_, _) => Identical)
  assert_false(clean.review)
}

///|
test "an alias or short read cannot satisfy a missing independent copy" {
  let files = [photo("x"), movie("x")]
  let report = verify(files, files, (x, _) => {
    if x.movie {
      Shared
    } else {
      ReadFailed
    }
  })
  assert_eq(report.complete_byte_identical_pairs, 0)
  assert_true(report.files[0].status == Unreadable)
  assert_true(report.files[1].status == SameFile)
  assert_true(report.review)
}

///|
test "chunked comparison checks final byte and rejects identical short reads" {
  let n = 2 * 262144 + 1
  let zeroes = Bytes::make(n, 0)
  let changed = Bytes::make(n - 1, 0) + b"\x01"
  let read = (at : Int32, len : Int32) => zeroes[at:at + len]
  let mut calls = 0
  let result = compare_ranges(n, read, (at, len) => {
    calls += 1
    changed[at:at + len]
  })
  assert_true(result is Different)
  assert_eq(calls, 3)
  assert_true(compare_ranges(n, read, read) is Identical)
  assert_true(
    compare_ranges(n, (_, _) => b""[:], (_, _) => b""[:]) is ReadFailed,
  )
}

///|
test "ID index avoids comparisons for unrelated files and keeps input order" {
  let files = []
  for i in 0..<1000 {
    files.push(photo(i.to_string()))
    files.push(movie(i.to_string()))
  }
  let mut checks = 0
  let report = verify(files, files.rev(), (a, b) => {
    checks += 1
    if a.id == b.id && a.movie == b.movie {
      Identical
    } else {
      Different
    }
  })
  assert_eq(checks, 2000)
  assert_eq(report.complete_byte_identical_pairs, 1000)
  assert_eq(report.files[1998].group, 1000)
  assert_false(report.review)
}

///|
test "every subset of two source pairs and six backup variants matches an independent oracle" {
  let original = [photo("a"), movie("a"), photo("b"), movie("b")]
  let pool = [
    photo("a"),
    movie("a"),
    photo("b"),
    movie("b"),
    { ..photo("a"), name: "renamed", },
    { ..movie("b"), name: "transcoded", },
  ]
  for source_mask in 0..<16 {
    for backup_mask in 0..<64 {
      let source = []
      let backup = []
      for i, x in original {
        if (source_mask & (1 << i)) != 0 {
          source.push(x)
        }
      }
      for i, x in pool {
        if (backup_mask & (1 << i)) != 0 {
          backup.push(x)
        }
      }
      // The extra photo (bit 4) is an exact copy. The extra movie (bit 5)
      // is a same-size edit and must never satisfy the second pair.
      let first = (source_mask & 3) == 3 &&
        (backup_mask & 17) != 0 &&
        (backup_mask & 2) != 0
      let second = (source_mask & 12) == 12 && (backup_mask & 12) == 12
      let expected = (if first { 1 } else { 0 }) + (if second { 1 } else { 0 })
      let report = verify(source, backup, (_, other) => {
        if other.name == "transcoded" {
          Different
        } else {
          Identical
        }
      })
      assert_eq(report.complete_byte_identical_pairs, expected)
    }
  }
}
