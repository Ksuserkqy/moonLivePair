///|
test "estimate only the missing roles, even when one has several changed candidates" {
  let source = [
    { ..photo("a"), name: "album/Still.JPG", size: 2000000000, },
    { ..movie("a"), name: "clip.mov", size: 2000000000, },
    photo("b"),
  ]
  let copies = [
    { ..photo("c"), name: "ALBUM/still.jpg", },
    { ..photo("a"), name: "other/still.jpg", },
    { ..photo("a"), name: "changed.jpg", },
    { ..movie("bad"), name: "clip.MOV", id: Err(Malformed), },
  ]
  let report = verify(source, copies, (_, _) => Identical, redact=true)
  let list = report.checklist
  assert_eq(list.items.length(), 2)
  assert_eq(list.total_bytes, "4000000000")
  assert_eq(list.items[0].source, "O1")
  assert_eq(list.items[0].occupied_by, ["B1"])
  assert_true(list.items[0].reason is BytesChanged)
  assert_eq(list.items[1].occupied_by, ["B4"])
  assert_true(list.items[1].reason is Missing)
  assert_eq(report.files[0].changed_copies, ["B2", "B3"])
  assert_eq(report.unpaired_originals, ["O3"])
  assert_eq(report.unrelated_backup, ["B1"])
  assert_eq(report.unresolved_backup[0].name, "B4")
  assert_eq(list.retry, [])
}

///|
test "a failed read requires retry and a shared source requires a separate backup" {
  let files = [photo("a"), movie("a")]
  let report = verify(
    files,
    files,
    (a, b) => {
      if a.movie && a.name == "O2" && b.name == "B2" {
        Shared
      } else {
        ReadFailed
      }
    },
    redact=true,
  )
  let list = report.checklist
  assert_eq(list.items.length(), 1)
  assert_eq(list.items[0].source, "O2")
  assert_true(list.items[0].reason is SameFile)
  assert_eq(list.items[0].occupied_by, ["B2"])
  assert_eq(list.retry, ["O1"])
  assert_eq(list.total_bytes, "1")
}

///|
test "exact evidence, even with another change, never creates a copy suggestion" {
  let files = [photo("a"), movie("a")]
  let edited = { ..photo("a"), name: "edited", size: 2, }
  let report = verify(files, [..files, edited], (_, _) => Identical)
  assert_true(report.review)
  assert_eq(report.checklist.items.length(), 0)
  assert_eq(report.checklist.total_bytes, "0")
  assert_eq(report.checklist.retry, [])
  assert_true(preview(report, ["B1", "B2"]) is Some(_))
  assert_eq(report.checklist.items.length(), 0)
}
