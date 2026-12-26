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
      println(@report.checklist_text(audit, skipped_files~))
    } else {
      @report.write_audit(audit, println)
      if !audit.checklist.items.is_empty() {
        println("可用 --checklist 查看补存量和同路径冲突。")
      }
    }
    if !names {
      println(
        "已隐藏文件名。O 为原件，B 为备份。可用 --show-names 在本地查看相对路径。",
      )
    }
    if checklist && skipped_links > 0 {
      println("跳过符号链接 \{skipped_links} 个。")
    } else if !checklist && skipped_files + skipped_links > 0 {
      println(
        "未核验其他格式或特殊文件 \{skipped_files} 个，跳过符号链接 \{skipped_links} 个。",
      )
    }
    if preview is Some(impact) {
      @report.write_impact(impact, println)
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
