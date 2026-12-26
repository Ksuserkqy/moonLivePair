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
