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
