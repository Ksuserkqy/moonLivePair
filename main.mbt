///|
fn describe(status : @audit.Status) -> String {
  match status {
    Exact => "原始字节一致"
    Missing => "未找到同标识、同角色的文件"
    BytesChanged => "标识相同但内容已变"
    NoIdentifier => "缺少配对标识"
    Malformed => "元数据结构异常"
    Unsupported => "布局或大小暂不支持"
    Ambiguous => "标识或原件角色有歧义"
    Unreadable => "读取失败，无法核验"
    SameFile => "指向同一文件，不计作副本"
  }
}

///|
/// Escape controls even for explicitly requested labels, so a filename
/// cannot forge a second terminal line or insert ANSI escape sequences.
extern "js" fn printable(label : String) -> String =
  #| s => s.replace(/[\x00-\x1f\x7f-\x9f\u2028-\u202e\u2066-\u2069]/gu,
  #|   c => "\\u" + c.charCodeAt(0).toString(16).padStart(4,"0"))

///|
fn numbered(code : String, label : String) -> String {
  if label == code {
    code
  } else {
    "\{code} \{printable(label)}"
  }
}

///|
fn print_report(report : @audit.Report) -> Unit {
  println("LivePair · 只读核验")
  println(
    "原始目录 \{report.original_files} 个文件，备份目录 \{report.backup_files} 个文件。",
  )
  println(
    "完整保留原始字节的组合有 \{report.complete_byte_identical_pairs} 组，原始配对共 \{report.original_pairs} 组。",
  )
  if !report.unpaired_originals.is_empty() {
    println(
      "另有 \{report.unpaired_originals.length()} 个原件无法唯一配对，未计入组数，请逐项复核。",
    )
  }
  for group in report.groups {
    let result = if group.complete { "字节完整" } else { "未确认完整" }
    let warning = if group.review { " · 需复核" } else { "" }
    println(
      "第 \{group.number} 组（\{group.photos} 图 / \{group.movies} 视频）  \{result}\{warning}",
    )
  }
  let labels = Map([])
  let unpaired = Map([])
  for name in report.unpaired_originals {
    unpaired[name] = true
  }
  for i, label in report.backup_labels {
    labels[label] = numbered("B\{i+1}", label)
  }
  let copy_label = (name : String) => labels[name]
  for i, row in report.files {
    let name = numbered("O\{i+1}", row.source)
    let group = if row.group == 0 { "未分组" } else { "#\{row.group}" }
    let warning = if unpaired.contains(row.source) {
      " · 未成对"
    } else {
      ""
    }
    println("  \{group} \{name}  \{describe(row.status)}\{warning}")
    if !row.exact_copies.is_empty() {
      println(
        "     相同副本  \{row.exact_copies.map(copy_label).join("、")}",
      )
    }
    if !row.changed_copies.is_empty() {
      println(
        "     字节不同  \{row.changed_copies.map(copy_label).join("、")}",
      )
    }
    if !row.shared_files.is_empty() {
      println(
        "     与原件共用文件  \{row.shared_files.map(copy_label).join("、")}",
      )
    }
    if !row.unreadable.is_empty() {
      println(
        "     读取失败  \{row.unreadable.map(copy_label).join("、")}",
      )
    }
    if row.id_role_candidates.length() > 1 {
      println(
        "     同标识同角色有 \{row.id_role_candidates.length()} 个候选，请复核。",
      )
    }
  }
  if report.original_files == 0 {
    println("未发现可核验的原件，请检查输入目录和格式。")
  }
  for clue in report.recovery_clues {
    let role = if clue.movie { "视频" } else { "静态图" }
    let reason = if clue.original_count == 0 {
      "原始端缺少对应\{role}"
    } else {
      "原始端有 \{clue.original_count} 份对应\{role}"
    }
    println(
      "  第 \{clue.group} 组找回线索  \{clue.backups.map(copy_label).join("、")}",
    )
    println(
      "     \{reason}，仅标识关联，未核验字节。请保留并复核。",
    )
  }
  if !report.unrelated_backup.is_empty() {
    println(
      "另有 \{report.unrelated_backup.length()} 个备份文件的标识不在原始目录中。",
    )
  }
  if !report.backup_only_groups.is_empty() {
    println(
      "其中有 \{report.backup_only_groups.length()} 组仅备份端线索。没有原件参照，未核验字节，请全部保留并复核。",
    )
    for i, lead in report.backup_only_groups {
      println(
        "  L\{i + 1}  静态图  \{lead.photos.map(copy_label).join("、")}",
      )
      println("      视频  \{lead.movies.map(copy_label).join("、")}")
    }
  }
  for item in report.unresolved_backup {
    println(
      "  备份待复核  \{copy_label(item.name)}  \{describe(item.status)}",
    )
  }
  println(
    "仅核验配对字段和文件字节，未验证实况播放。请保留原件。",
  )
}

///|
fn print_checklist(report : @audit.Report) -> Unit {
  let list = report.checklist
  let source_codes = Map([])
  let backup_codes = Map([])
  for i, row in report.files {
    source_codes[row.source] = numbered("O\{i+1}", row.source)
  }
  for i, label in report.backup_labels {
    backup_codes[label] = numbered("B\{i+1}", label)
  }
  println("LivePair · 只读补备份清单（当前扫描）")
  println(
    "已配对原件中有 \{list.items.length()} 个需要补存，原始内容共 \{list.total_bytes} 字节。",
  )
  for item in list.items {
    println(
      "  第 \{item.group} 组  \{source_codes[item.source]}  \{item.bytes} 字节  \{describe(item.reason)}",
    )
    if !item.occupied_by.is_empty() {
      let labels = item.occupied_by.map(label => backup_codes[label])
      println(
        "     同路径已有文件  \{labels.join("、")}。请勿覆盖。",
      )
    }
  }
  for name in list.retry {
    println(
      "  请先重试  \{source_codes[name]}  读取失败，未计入补存总量。",
    )
  }
  if !report.backup_only_groups.is_empty() {
    println(
      "另有 \{report.backup_only_groups.length()} 组仅备份端线索，未计入补存量。请保留并查看完整报告。",
    )
  }
  println(
    "另有 \{report.unpaired_originals.length()} 个未成对原件，\{report.unresolved_backup.length()} 个备份无法识别或读取。",
  )
  println(
    "仅估算已配对原件的补存量。请保留现有文件，另存到独立位置后重新核验。未写入任何媒体。",
  )
}

///|
fn print_impact(impact : @audit.Impact) -> Unit {
  println("只读预演 · 未改动任何文件")
  if !impact.selected_originals.is_empty() {
    println(
      "  假设移除原件  \{impact.selected_originals.map(printable).join("、")}",
    )
  }
  if !impact.selected_backups.is_empty() {
    println(
      "  假设移除备份  \{impact.selected_backups.map(printable).join("、")}",
    )
  }
  println(
    "  预演后原始端完整 \{impact.remaining_original_pairs} 组，备份端完整 \{impact.remaining_backup_pairs} 组。",
  )
  if !impact.lost_roles.is_empty() {
    println(
      "  将失去最后一份已核验的相同字节  \{impact.lost_roles.map(printable).join("、")}",
    )
  }
  if !impact.lost_backup_roles.is_empty() {
    println(
      "  将失去最后一个相同备份的原件  \{impact.lost_backup_roles.map(printable).join("、")}",
    )
  }
  if !impact.split_groups.is_empty() {
    println(
      "  两个角色将分散在不同目录，组号 \{impact.split_groups.map(n => n.to_string()).join("、")}",
    )
  }
  if !impact.lost_backup_groups.is_empty() {
    println(
      "  备份将不再完整，组号 \{impact.lost_backup_groups.map(n => n.to_string()).join("、")}",
    )
  }
  if !impact.unverified_originals.is_empty() ||
    !impact.unverified_backups.is_empty() {
    println(
      "  选择中含有无法确认归属或没有相同原件证据的文件。",
    )
  }
  if impact.decision == "block" {
    println(
      "阻止清理。请保留文件，先补齐原件或核实歧义。",
    )
  } else {
    println(
      "未发现上述损失。仍需人工核对设备独立性和实况播放，请保留原件。",
    )
  }
}

///|
fn usage() -> Unit {
  println(
    (
      #|LivePair · 本地只读核验
      #|moon run . -- [选项] [原始目录 备份目录]
      #|
      #|不指定目录时演示随仓库提供的合成样本。
      #|指定两个互不包含的目录时递归读取 JPG、JPEG、HEIC 和 MOV。
      #|默认用 O1、B1 等编号隐藏本地路径，跳过目录内的符号链接。
      #|--show-names  显示相对路径。仅限本地查看，不要公开分享报告。
      #|--json        输出版本化 JSON 报告。
      #|--checklist   聚焦待补存原件、字节数与同路径冲突。JSON 始终含清单。
      #|--preview originals  预演移除原始目录中全部已扫描媒体。
      #|--preview O1,B3      预演移除指定编号的文件，仅生成报告。
      #|--strict      任一项目需复核时返回 1。参数、目录或扫描错误返回 2。
      #|--            之后的参数均为目录名。
      #|不写入媒体文件，不验证实况播放。
    ),
  )
}

///|
#derive(ToJson)
priv struct ScanReport {
  schema_version : Int32
  demo : Bool
  redacted : Bool
  skipped_files : Int32
  skipped_links : Int32
  review : Bool
  audit : @audit.Report
  preview : Json
}

///|
fn run(args : ArrayView[String]) -> Int32 {
  let mut strict = false
  let mut json = false
  let mut checklist = false
  let mut names = false
  let mut positional = false
  let paths = []
  let mut plan = None
  let mut expecting_plan = false
  for arg in args {
    if expecting_plan {
      plan = Some(arg)
      expecting_plan = false
      continue
    }
    if positional {
      paths.push(arg)
      continue
    }
    match arg {
      "--help" | "-h" => {
        usage()
        return 0
      }
      "--preview" if plan is None => expecting_plan = true
      "--strict" => strict = true
      "--show-names" => names = true
      "--json" => json = true
      "--checklist" => checklist = true
      "--" => positional = true
      _ if arg.has_prefix("-") => {
        diagnostic(
          "未知选项。请运行 moon run . -- --help 查看用法。",
        )
        return 2
      }
      _ => paths.push(arg)
    }
  }
  if expecting_plan {
    diagnostic(
      "请为 --preview 提供 originals 或逗号分隔的文件编号。",
    )
    return 2
  }
  let demo = paths.is_empty()
  if demo {
    paths.append(["fixtures/original", "fixtures/backup"])
  }
  guard paths.length() == 2 else {
    diagnostic("请同时提供原始目录与备份目录。")
    return 2
  }
  let trees = enumerate(paths[0], paths[1])
  guard trees.length() == 2 else {
    diagnostic(
      "无法扫描。请确认两个目录均可读取、互不包含且指向不同位置。",
    )
    return 2
  }
  let left = trees[0]
  let right = trees[1]
  if demo {
    guard public_demo_labels(left, right) else {
      diagnostic(
        "媒体清单与公开样例不符。请在仓库根目录运行，或显式传入两个目录进行匿名核验。",
      )
      return 2
    }
    names = true
  }
  let audit = verify_trees(left, right, names)
  guard left.stable() && right.stable() else {
    diagnostic(
      "扫描期间目录或文件发生变化，已放弃报告。请在文件稳定后重试。",
    )
    return 2
  }
  let skipped_files = left.ignored() + right.ignored()
  let skipped_links = left.links() + right.links()
  let preview = match plan {
    None => None
    Some(spec) => {
      let tokens = if spec == "originals" {
        Array::makei(audit.original_files, i => "O\{i+1}")
      } else {
        spec.split(",").map(x => x.to_owned()).collect()
      }
      guard @audit.preview(audit, tokens) is Some(impact) else {
        diagnostic(
          "预演编号为空、重复或不在本次扫描中。请先核对本次报告。",
        )
        return 2
      }
      Some(impact)
    }
  }
  let review = audit.review ||
    skipped_files > 0 ||
    skipped_links > 0 ||
    preview is Some(_)
  if json {
    let report = ScanReport::{
      schema_version: 1,
      demo,
      redacted: !names,
      skipped_files,
      skipped_links,
      review,
      audit,
      preview: match preview {
        Some(impact) => Json::Json(impact)
        None => @json.null
      },
    }
    println(Json::Json(report).stringify())
  } else {
    if checklist {
      print_checklist(audit)
    } else {
      print_report(audit)
      if !audit.checklist.items.is_empty() {
        println("可用 --checklist 查看补存量和同路径冲突。")
      }
    }
    if !names {
      println(
        "已隐藏文件名。O 为原件，B 为备份。可用 --show-names 在本地查看相对路径。",
      )
    }
    if skipped_files + skipped_links > 0 {
      println(
        "未核验其他格式或特殊文件 \{skipped_files} 个，跳过符号链接 \{skipped_links} 个。",
      )
    }
    if preview is Some(impact) {
      print_impact(impact)
    }
    if review {
      println("存在需人工复核的项目。")
    }
  }
  if strict && review {
    1
  } else {
    0
  }
}

///|
fn main {
  finish(run(@env.args()[2:]))
}
