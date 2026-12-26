///|
/// Keep a path on a single line in a plain-text report. Escaping the
/// directional controls also protects the surrounding file numbers.
pub fn printable(label : String) -> String {
  let out = StringBuilder()
  for c in label {
    let n = c.to_int()
    if n < 0x20 ||
      (n >= 0x7f && n <= 0x9f) ||
      n == 0x61c ||
      n == 0x200e ||
      n == 0x200f ||
      (n >= 0x2028 && n <= 0x202e) ||
      (n >= 0x2066 && n <= 0x2069) {
      out.write_string("\\u")
      out.write_string(n.to_string(radix=16).pad_start(4, '0'))
    } else {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
pub fn numbered(code : String, label : String) -> String {
  if label == code {
    code
  } else {
    "\{code} \{printable(label)}"
  }
}

///|
pub fn describe(status : @audit.Status) -> String {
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
/// Render only the verified report's labels. There is no path lookup or
/// simulated selection here. Both storage hosts add their own scope notes.
pub fn checklist_text(
  report : @audit.Report,
  skipped_files~ : Int32 = 0,
) -> String {
  let list = report.checklist
  let originals = Map([])
  let backups = Map([])
  for i, row in report.files {
    originals[row.source] = numbered("O\{i+1}", row.source)
  }
  for i, label in report.backup_labels {
    backups[label] = numbered("B\{i+1}", label)
  }
  let lines = [
    "LivePair · 只读补备份清单（当前扫描）",
    "已配对原件中有 \{list.items.length()} 个需要补存，原始内容共 \{list.total_bytes} 字节。",
  ]
  for item in list.items {
    let role = if item.movie { "视频" } else { "静态图" }
    lines.push(
      "  第 \{item.group} 组  \{originals[item.source]}  \{role}  \{item.bytes} 字节  \{describe(item.reason)}",
    )
    if !item.occupied_by.is_empty() {
      let labels = item.occupied_by.map(label => backups[label])
      lines.push(
        "     同路径已有文件  \{labels.join("、")}。请勿覆盖。",
      )
    }
  }
  for name in list.retry {
    lines.push(
      "  请先重试  \{originals[name]}  读取失败，未计入补存总量。",
    )
  }
  if !report.backup_only_groups.is_empty() {
    lines.push(
      "另有 \{report.backup_only_groups.length()} 组仅备份端线索未计入。没有原件参照，请保留所有版本。",
    )
    for i, group in report.backup_only_groups {
      let photos = group.photos.map(label => backups[label])
      let movies = group.movies.map(label => backups[label])
      lines.push(
        "  L\{i+1}  静态图  \{photos.join("、")}  视频  \{movies.join("、")}",
      )
    }
  }
  lines.push(
    "另有 \{report.unpaired_originals.length()} 个未成对原件，\{report.unresolved_backup.length()} 个备份无法识别或读取。",
  )
  for name in report.unpaired_originals {
    lines.push("  未成对  \{originals[name]}")
  }
  for item in report.unresolved_backup {
    lines.push(
      "  备份待复核  \{backups[item.name]}  \{describe(item.status)}",
    )
  }
  if skipped_files > 0 {
    lines.push(
      "本次未核验其他格式或特殊文件 \{skipped_files} 个。",
    )
  }
  lines.push(
    "仅估算已配对原件的补存量。请保留现有文件，另存到独立位置后重新核验。未写入任何媒体。",
  )
  lines.push(
    "编号仅适用于本次扫描。字节一致不能证明实况可播放。",
  )
  lines.join("\n")
}
