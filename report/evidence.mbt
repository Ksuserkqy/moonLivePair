///|
/// Emit the evidence and review reasons one line at a time, without a
/// trailing newline. Pass the original report from the audit package.
/// Labels keep the scan's privacy settings and controls are escaped.
pub fn write_audit(report : @audit.Report, emit : (String) -> Unit) -> Unit {
  emit("LivePair · 只读核验")
  emit(
    "原始目录 \{report.original_files} 个文件，备份目录 \{report.backup_files} 个文件。",
  )
  emit(
    "完整保留原始字节的组合有 \{report.complete_byte_identical_pairs} 组，原始配对共 \{report.original_pairs} 组。",
  )
  if !report.unpaired_originals.is_empty() {
    emit(
      "另有 \{report.unpaired_originals.length()} 个原件无法唯一配对，未计入组数，请逐项复核。",
    )
  }
  for group in report.groups {
    let result = if group.complete { "字节完整" } else { "未确认完整" }
    let warning = if group.review { " · 需复核" } else { "" }
    emit(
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
    emit("  \{group} \{name}  \{describe(row.status)}\{warning}")
    if !row.exact_copies.is_empty() {
      emit("     相同副本  \{row.exact_copies.map(copy_label).join("、")}")
    }
    if !row.changed_copies.is_empty() {
      emit(
        "     字节不同  \{row.changed_copies.map(copy_label).join("、")}",
      )
    }
    if !row.shared_files.is_empty() {
      emit(
        "     与原件共用文件  \{row.shared_files.map(copy_label).join("、")}",
      )
    }
    if !row.unreadable.is_empty() {
      emit("     读取失败  \{row.unreadable.map(copy_label).join("、")}")
    }
    if row.id_role_candidates.length() > 1 {
      emit(
        "     同标识同角色有 \{row.id_role_candidates.length()} 个候选，请复核。",
      )
    }
  }
  if report.original_files == 0 {
    emit("未发现可核验的原件，请检查输入目录和格式。")
  }
  for clue in report.recovery_clues {
    let role = if clue.movie { "视频" } else { "静态图" }
    let reason = if clue.original_count == 0 {
      "原始端缺少对应\{role}"
    } else {
      "原始端有 \{clue.original_count} 份对应\{role}"
    }
    emit(
      "  第 \{clue.group} 组找回线索  \{clue.backups.map(copy_label).join("、")}",
    )
    emit(
      "     \{reason}，仅标识关联，未核验字节。请保留并复核。",
    )
  }
  if !report.unrelated_backup.is_empty() {
    emit(
      "另有 \{report.unrelated_backup.length()} 个备份文件的标识不在原始目录中。",
    )
  }
  if !report.backup_only_groups.is_empty() {
    emit(
      "其中有 \{report.backup_only_groups.length()} 组仅备份端线索。没有原件参照，未核验字节，请全部保留并复核。",
    )
    for i, lead in report.backup_only_groups {
      emit("  L\{i + 1}  静态图  \{lead.photos.map(copy_label).join("、")}")
      emit("      视频  \{lead.movies.map(copy_label).join("、")}")
    }
  }
  for item in report.unresolved_backup {
    emit(
      "  备份待复核  \{copy_label(item.name)}  \{describe(item.status)}",
    )
  }
  emit(
    "仅核验配对字段和文件字节，未验证实况播放。请保留原件。",
  )
}

///|
/// Emit a read-only cleanup preview, one line per call. A review outcome
/// still requires independent checks of storage and playback.
pub fn write_impact(impact : @audit.Impact, emit : (String) -> Unit) -> Unit {
  emit("只读预演 · 未改动任何文件")
  if !impact.selected_originals.is_empty() {
    emit(
      "  假设移除原件  \{impact.selected_originals.map(printable).join("、")}",
    )
  }
  if !impact.selected_backups.is_empty() {
    emit(
      "  假设移除备份  \{impact.selected_backups.map(printable).join("、")}",
    )
  }
  emit(
    "  预演后原始端完整 \{impact.remaining_original_pairs} 组，备份端完整 \{impact.remaining_backup_pairs} 组。",
  )
  if !impact.lost_roles.is_empty() {
    emit(
      "  将失去最后一份已核验的相同字节  \{impact.lost_roles.map(printable).join("、")}",
    )
  }
  if !impact.lost_backup_roles.is_empty() {
    emit(
      "  将失去最后一个相同备份的原件  \{impact.lost_backup_roles.map(printable).join("、")}",
    )
  }
  if !impact.split_groups.is_empty() {
    emit(
      "  两个角色将分散在不同目录，组号 \{impact.split_groups.map(n => n.to_string()).join("、")}",
    )
  }
  if !impact.lost_backup_groups.is_empty() {
    emit(
      "  备份将不再完整，组号 \{impact.lost_backup_groups.map(n => n.to_string()).join("、")}",
    )
  }
  if !impact.unverified_originals.is_empty() ||
    !impact.unverified_backups.is_empty() {
    emit(
      "  选择中含有无法确认归属或没有相同原件证据的文件。",
    )
  }
  if impact.decision == "block" {
    emit("阻止清理。请保留文件，先补齐原件或核实歧义。")
  } else {
    emit(
      "未发现上述损失。仍需人工核对设备独立性和实况播放，请保留原件。",
    )
  }
}
