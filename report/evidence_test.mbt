///|
fn audit_lines(report : @audit.Report) -> String {
  let lines = []
  @report.write_audit(report, line => lines.push(line))
  lines.join("\n")
}

///|
fn impact_lines(report : @audit.Report, selection : Array[String]) -> String {
  let lines = []
  @report.write_impact(@audit.preview(report, selection).unwrap(), line => {
    lines.push(line)
  })
  lines.join("\n")
}

///|
test "anonymous report distinguishes matching, changed, shared and unreadable candidates" {
  let original = [
    medium("private/still", false, "session"),
    medium("private/motion", true, "session"),
  ]
  let backups = [
    medium("private/copy", false, "session"),
    medium("private/edit", false, "session"),
    medium("private/alias", false, "session"),
    medium("private/unreadable", false, "session"),
    medium("private/movie", true, "session"),
  ]
  let result = @audit.verify(
    original,
    backups,
    (_, copy) => {
      match copy.name {
        "B2" => Different
        "B3" => Shared
        "B4" => ReadFailed
        _ => Identical
      }
    },
    redact=true,
  )
  let text = audit_lines(result)
  assert_true(text.contains("字节完整 · 需复核"))
  assert_true(text.contains("相同副本  B1"))
  assert_true(text.contains("字节不同  B2"))
  assert_true(text.contains("与原件共用文件  B3"))
  assert_true(text.contains("读取失败  B4"))
  assert_true(text.contains("同标识同角色有 4 个候选"))
  assert_false(text.contains("private"))
  assert_false(text.contains("session"))
  let lost = impact_lines(result, ["O1", "B1"])
  assert_true(
    lost.contains("将失去最后一份已核验的相同字节  O1"),
  )
  assert_true(lost.contains("将失去最后一个相同备份的原件  O1"))
  assert_true(lost.contains("备份将不再完整，组号 1"))
  assert_true(lost.contains("阻止清理"))
  assert_false(lost.contains("private"))
  let split = impact_lines(result, ["O1", "B5"])
  assert_true(split.contains("两个角色将分散在不同目录，组号 1"))
  let review = impact_lines(result, ["O2"])
  assert_true(
    review.contains("仍需人工核对设备独立性和实况播放"),
  )
  assert_false(review.contains("阻止清理"))
  assert_eq(audit_lines(result), text)
}

///|
test "recovery clues, unknown originals and foreign pairs do not imply a copy" {
  let invalid = {
    ..medium("bad\nlabel", false, "none"),
    id: Err(@audit.Malformed),
  }
  let original = [
    medium("p", false, "partial"),
    medium("p2", false, "partial"),
    invalid,
  ]
  let backups = [
    medium("photo", false, "partial"),
    medium("video", true, "partial"),
    medium("other-photo", false, "outside"),
    medium("other-video", true, "outside"),
    invalid,
  ]
  let result = @audit.verify(original, backups, (_, _) => Identical)
  let text = audit_lines(result)
  assert_true(text.contains("原始端有 2 份对应静态图"))
  assert_true(text.contains("原始端缺少对应视频"))
  assert_true(text.contains("未分组 O3 bad\\u000alabel"))
  assert_true(text.contains("L1  静态图  B3 other-photo"))
  assert_true(text.contains("视频  B4 other-video"))
  assert_true(text.contains("备份待复核  B5 bad\\u000alabel"))
  assert_false(text.contains("bad\nlabel"))
  let plan = impact_lines(result, ["O3", "B5"])
  assert_true(plan.contains("无法确认归属"))
  assert_true(plan.contains("bad\\u000alabel"))
  assert_false(plan.contains("bad\nlabel"))
  let empty = audit_lines(@audit.verify_bytes([], []))
  assert_true(empty.contains("未发现可核验的原件"))
  assert_true(empty.contains("未验证实况播放"))
}
