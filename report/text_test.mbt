///|
fn medium(label : String, movie : Bool, id : String) -> @audit.File {
  { index: 0, name: label, movie, size: 99, id: Ok(id), }
}

///|
test "each status has a distinct wire value and an explanation" {
  let cases : Array[(@audit.Status, String, String)] = [
    (Exact, "exact", "原始字节一致"),
    (Missing, "missing", "未找到同标识、同角色的文件"),
    (BytesChanged, "bytes_changed", "标识相同但内容已变"),
    (NoIdentifier, "missing_identifier", "缺少配对标识"),
    (Malformed, "malformed", "元数据结构异常"),
    (Unsupported, "unsupported", "布局或大小暂不支持"),
    (Ambiguous, "ambiguous", "标识或原件角色有歧义"),
    (Unreadable, "unreadable", "读取失败，无法核验"),
    (SameFile, "same_file", "指向同一文件，不计作副本"),
  ]
  for entry in cases {
    let (status, wire, explanation) = entry
    assert_eq(Json::Json(status).stringify(), Json::Json(wire).stringify())
    assert_eq(@report.describe(status), explanation)
  }
}

///|
test "plain text neutralizes line breaks, terminal and bidi controls only" {
  let plain = "相册/过年 🎆.HEIC"
  assert_eq(@report.printable(plain), plain)
  assert_eq(@report.numbered("O1", plain), "O1 相册/过年 🎆.HEIC")
  assert_eq(@report.numbered("B8", "B8"), "B8")
  assert_eq(
    @report.printable(
      "a\n\r\t\u{001b}\u{0085}\u{061c}\u{200e}\u{2028}\u{202e}\u{2066}b",
    ),
    "a\\u000a\\u000d\\u0009\\u001b\\u0085\\u061c\\u200e\\u2028\\u202e\\u2066b",
  )
}

///|
test "anonymous checklist accounts for pending, unresolved and backup-only files" {
  let originals = [
    medium("private/family.jpg", false, "known"),
    medium("private/family.mov", true, "known"),
    medium("private/other.jpg", false, "single"),
  ]
  let backup = [
    medium("PRIVATE/FAMILY.JPG", false, "lost"),
    medium("private/other.mov", true, "lost"),
    medium("private/family.mov", true, "known"),
    {
      ..medium("private/unreadable.mov", true, "unknown"),
      id: Err(@audit.Unreadable),
    },
  ]
  let audit = @audit.verify(
    originals,
    backup,
    (_, _) => @audit.ReadFailed,
    redact=true,
  )
  let text = @report.checklist_text(audit, skipped_files=3)
  assert_true(text.contains("原始内容共 99 字节"))
  assert_true(text.contains("第 1 组  O1  静态图  99 字节"))
  assert_true(text.contains("同路径已有文件  B1。请勿覆盖"))
  assert_true(text.contains("请先重试  O2"))
  assert_true(text.contains("未成对  O3"))
  assert_true(text.contains("备份待复核  B4  读取失败"))
  assert_true(text.contains("L1  静态图  B1  视频  B2"))
  assert_true(text.contains("未核验其他格式或特殊文件 3 个"))
  assert_false(text.contains("private"))
  assert_false(text.contains("PRIVATE"))
  assert_false(text.contains("known"))
  assert_false(text.contains("lost"))
  ignore(@audit.preview(audit, ["O1", "B2"]))
  assert_eq(@report.checklist_text(audit, skipped_files=3), text)
}

///|
test "named output keeps retry and conflict paths on one line each" {
  let originals = [
    medium("img\n01.jpg", false, "a"),
    medium("clip.mov", true, "a"),
  ]
  let copies = [
    medium("IMG\n01.JPG", false, "b"),
    medium("edited.mov", true, "a"),
  ]
  let audit = @audit.verify(originals, copies, (_, _) => @audit.ReadFailed)
  let text = @report.checklist_text(audit)
  assert_true(text.contains("O1 img\\u000a01.jpg"))
  assert_true(text.contains("B1 IMG\\u000a01.JPG"))
  assert_true(text.contains("请先重试  O2 clip.mov"))
  assert_false(text.contains("img\n01.jpg"))
  assert_false(text.contains("未核验其他格式"))
}

///|
test "a zero-byte estimate can still have unresolved originals" {
  let unknown = {
    ..medium("original.jpg", false, "missing"),
    id: Err(@audit.NoIdentifier),
  }
  let audit = @audit.verify(
    [unknown],
    [],
    (_, _) => @audit.Identical,
    redact=true,
  )
  let text = @report.checklist_text(audit)
  assert_true(text.contains("原始内容共 0 字节"))
  assert_true(text.contains("未成对  O1"))
  assert_true(text.contains("请保留现有文件"))
  assert_false(text.contains("original.jpg"))
}
