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
fn print_report(report : @audit.Report) -> Unit {
  println("LivePair · 只读核验")
  println(
    "原始目录 \{report.original_files} 个文件，备份目录 \{report.backup_files} 个文件。",
  )
  println(
    "完整保留原始字节的组合有 \{report.complete_byte_identical_pairs} 组，原始配对共 \{report.original_pairs} 组。",
  )
  for group in report.groups {
    let result = if group.complete { "字节完整" } else { "未确认完整" }
    let warning = if group.review { " · 需复核" } else { "" }
    println(
      "第 \{group.number} 组（\{group.photos} 图 / \{group.movies} 视频）  \{result}\{warning}",
    )
  }
  for row in report.files {
    let group = if row.group == 0 { "未分组" } else { "#\{row.group}" }
    println("  \{group} \{printable(row.source)}  \{describe(row.status)}")
    if !row.exact_copies.is_empty() {
      println(
        "     相同副本  \{row.exact_copies.map(printable).join("、")}",
      )
    }
    if !row.changed_copies.is_empty() {
      println(
        "     字节不同  \{row.changed_copies.map(printable).join("、")}",
      )
    }
    if !row.shared_files.is_empty() {
      println(
        "     与原件共用文件  \{row.shared_files.map(printable).join("、")}",
      )
    }
    if !row.unreadable.is_empty() {
      println("     读取失败  \{row.unreadable.map(printable).join("、")}")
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
  if !report.unrelated_backup.is_empty() {
    println(
      "另有 \{report.unrelated_backup.length()} 个备份文件的标识不在原始目录中。",
    )
  }
  for item in report.unresolved_backup {
    println(
      "  备份待复核  \{printable(item.name)}  \{describe(item.status)}",
    )
  }
  println(
    "仅核验配对字段和文件字节，未验证实况播放。请保留原件。",
  )
}

///|
fn usage() -> Unit {
  println(
    (
      #|LivePair · 本地只读核验
      #|moon run . -- [--json] [--strict] [--show-names] [原始目录 备份目录]
      #|
      #|不指定目录时演示随仓库提供的合成样本。
      #|指定两个互不包含的目录时递归读取 JPG、JPEG、HEIC 和 MOV。
      #|默认用 O1、B1 等编号隐藏本地路径，跳过目录内的符号链接。
      #|--show-names  显示相对路径。仅限本地查看，不要公开分享报告。
      #|--json        输出版本化 JSON 报告。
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
}

///|
fn run(args : ArrayView[String]) -> Int32 {
  let mut strict = false
  let mut json = false
  let mut names = false
  let mut positional = false
  let paths = []
  for arg in args {
    if positional {
      paths.push(arg)
      continue
    }
    match arg {
      "--help" | "-h" => {
        usage()
        return 0
      }
      "--strict" => strict = true
      "--show-names" => names = true
      "--json" => json = true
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
  let demo = paths.is_empty()
  if demo {
    paths.append(["fixtures/original", "fixtures/backup"])
    names = true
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
  let audit = verify_trees(left, right, names)
  guard left.stable() && right.stable() else {
    diagnostic(
      "扫描期间目录或文件发生变化，已放弃报告。请在文件稳定后重试。",
    )
    return 2
  }
  let skipped_files = left.ignored() + right.ignored()
  let skipped_links = left.links() + right.links()
  let review = audit.review || skipped_files > 0 || skipped_links > 0
  if json {
    let report = ScanReport::{
      schema_version: 1,
      demo,
      redacted: !names,
      skipped_files,
      skipped_links,
      review,
      audit,
    }
    println(Json::Json(report).stringify())
  } else {
    print_report(audit)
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
