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
    assert_eq(report.unpaired_originals, source.map(x => x.name))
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
  assert_eq(report.recovery_clues.length(), 1)
  assert_eq(report.recovery_clues[0].original_count, 1000)
  assert_eq(report.recovery_clues[0].backups.length(), 1000)
}

///|
test "a missing or ambiguous original yields leads, never comparison evidence" {
  let original = [movie("a"), photo("b"), { ..photo("b"), name: "alt", }]
  let backup = [
    { ..movie("b"), name: "B1", },
    { ..photo("a"), name: "B2", },
    { ..photo("b"), name: "B3", },
    { ..movie("c"), name: "B4", },
    { ..movie("b"), name: "B5", },
    { ..photo("d"), name: "B6", id: Err(Malformed), },
  ]
  let mut calls = 0
  let report = verify(original, backup, (_, _) => {
    calls += 1
    Identical
  })
  assert_eq(calls, 0)
  assert_true(report.review)
  assert_eq(report.complete_byte_identical_pairs, 0)
  assert_eq(report.recovery_clues.length(), 3)
  let first = report.recovery_clues[0]
  assert_eq(first.group, 2)
  assert_true(first.movie)
  assert_eq(first.original_count, 0)
  assert_eq(first.backups, ["B1", "B5"])
  assert_eq(report.recovery_clues[1].backups, ["B2"])
  assert_eq(report.recovery_clues[2].original_count, 2)
  assert_eq(report.recovery_clues[2].backups, ["B3"])
  assert_eq(report.unrelated_backup, ["B4"])
  assert_eq(report.unresolved_backup[0].name, "B6")
  let plan = preview(report, ["B1", "B2", "B3", "B5"]).unwrap()
  assert_eq(plan.decision, "block")
  assert_eq(plan.unverified_backups, ["B1", "B2", "B3", "B5"])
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
test "only the backup has both roles: keep variants without comparing or counting them" {
  let source = [photo("known"), movie("known")]
  let backup = [
    movie("first"),
    photo("single"),
    photo("second"),
    movie("second"),
    photo("first"),
    photo("first"),
    photo("known"),
    movie("known"),
    { ..movie("single"), id: Err(NoIdentifier), },
  ]
  let mut comparisons = 0
  let report = verify(
    source,
    backup,
    (_, _) => {
      comparisons += 1
      Identical
    },
    redact=true,
  )
  assert_eq(comparisons, 2)
  assert_eq(report.backup_only_groups.length(), 2)
  assert_eq(report.backup_only_groups[0].movies, ["B1"])
  assert_eq(report.backup_only_groups[0].photos, ["B5", "B6"])
  assert_eq(report.backup_only_groups[1].movies, ["B4"])
  assert_eq(report.backup_only_groups[1].photos, ["B3"])
  assert_eq(report.unrelated_backup, ["B1", "B2", "B3", "B4", "B5", "B6"])
  assert_eq(report.unresolved_backup[0].name, "B9")
  assert_eq(report.original_pairs, 1)
  assert_eq(report.complete_byte_identical_pairs, 1)
  assert_eq(report.checklist.total_bytes, "0")
  assert_true(report.review)
  let plan = preview(report, ["B1", "B5"]).unwrap()
  assert_eq(plan.unverified_backups, ["B1", "B5"])
  assert_eq(plan.decision, "block")
  assert_eq(plan.remaining_backup_pairs, 1)
  // A one-to-many clue is a single group, never a list of pair products.
  let many = Array::make(1000, photo("many"))
  many.append(Array::make(1000, movie("many")))
  let leads = verify([], many, (_, _) => Identical, redact=true)
  assert_eq(leads.backup_only_groups.length(), 1)
  assert_eq(leads.backup_only_groups[0].photos.length(), 1000)
  assert_eq(leads.backup_only_groups[0].movies.length(), 1000)
  assert_eq(leads.complete_byte_identical_pairs, 0)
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
      let mut backup_only = 0
      if (source_mask & 3) == 0 &&
        (backup_mask & 17) != 0 &&
        (backup_mask & 2) != 0 {
        backup_only += 1
      }
      if (source_mask & 12) == 0 &&
        (backup_mask & 4) != 0 &&
        (backup_mask & 40) != 0 {
        backup_only += 1
      }
      assert_eq(report.backup_only_groups.length(), backup_only)
      if backup_only > 0 {
        assert_true(report.review)
      }
      let mut needs_copy = 0
      if (source_mask & 3) == 3 {
        if (backup_mask & 17) == 0 {
          needs_copy += 1
        }
        if (backup_mask & 2) == 0 {
          needs_copy += 1
        }
      }
      if (source_mask & 12) == 12 {
        if (backup_mask & 4) == 0 {
          needs_copy += 1
        }
        if (backup_mask & 8) == 0 {
          needs_copy += 1
        }
      }
      assert_eq(report.checklist.items.length(), needs_copy)
      assert_eq(report.checklist.total_bytes, needs_copy.to_string())
      let mut accounted = report.unresolved_backup.length() +
        report.unrelated_backup.length()
      for clue in report.recovery_clues {
        accounted += clue.backups.length()
      }
      for row in report.files {
        accounted += row.id_role_candidates.length()
      }
      assert_eq(accounted, report.backup_files)
      assert_eq(
        report.original_pairs * 2 + report.unpaired_originals.length(),
        report.original_files,
      )
    }
  }
}

///|
test "a complete pair cannot hide a matching orphan or a damaged original" {
  let unique = [photo("a"), movie("a")]
  let orphan = { ..photo("b"), name: "orphan", }
  let damaged = { ..movie("c"), name: "damaged", id: Err(Malformed), }
  let source = [..unique, orphan, damaged]
  let report = verify(source, [..unique, orphan], (_, _) => Identical)
  assert_eq(report.original_pairs, 1)
  assert_eq(report.complete_byte_identical_pairs, 1)
  assert_true(report.files[2].status == Exact)
  assert_eq(report.unpaired_originals, ["orphan", "damaged"])
  assert_true(report.review)
  let plan = preview(report, ["O3", "O4"]).unwrap()
  assert_eq(plan.unverified_originals, report.unpaired_originals)
  assert_eq(plan.decision, "block")
}

///|
test "all nonempty plans for a pair and two duplicate photos agree with role counts" {
  let original = [photo("x"), movie("x")]
  let backup = [photo("x"), movie("x"), { ..photo("x"), name: "duplicate", }]
  let report = verify(original, backup, (_, _) => Identical)
  for mask in 1..<32 {
    let selected = []
    for i, token in ["O1", "O2", "B1", "B2", "B3"] {
      if (mask & (1 << i)) != 0 {
        selected.push(token)
      }
    }
    let plan = preview(report, selected).unwrap()
    let still_left = (mask & 21) != 21
    let video_left = (mask & 10) != 10
    let original_pair = (mask & 3) == 0
    let backup_pair = (mask & 20) != 20 && (mask & 8) == 0
    assert_eq(plan.lost_roles.is_empty(), still_left && video_left)
    assert_eq(plan.remaining_original_pairs == 1, original_pair)
    assert_eq(plan.remaining_backup_pairs == 1, backup_pair)
    assert_eq(
      !plan.split_groups.is_empty(),
      still_left && video_left && !original_pair && !backup_pair,
    )
    assert_eq(plan.decision, if backup_pair { "review" } else { "block" })
  }
  // Multiple simulations on one report are independent.
  assert_eq(report.complete_byte_identical_pairs, 1)
  assert_eq(report.files[0].exact_copies, ["still", "duplicate"])
}

///|
test "preview refuses partial token sets and never approves uncertain selections" {
  let source = [photo("a"), movie("a"), photo("b")]
  let report = verify(source, [photo("a"), movie("c")], (_, _) => Identical)
  for bad in [[], ["O1", "O0"], ["B1", "B1"], ["O4"], ["B3"], ["still"]] {
    assert_true(preview(report, bad) is None)
  }
  let plan = preview(report, ["B1"]).unwrap()
  assert_eq(plan.lost_backup_roles, ["still"])
  assert_eq(plan.lost_backup_groups, [])
  assert_eq(plan.decision, "block")
  let unknown = preview(report, ["O3", "B2"]).unwrap()
  assert_eq(unknown.unverified_originals, ["still"])
  assert_eq(unknown.unverified_backups, ["video"])
  assert_eq(unknown.decision, "block")
}
