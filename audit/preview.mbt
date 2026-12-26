///|
/// Only a counterfactual report. Even if all bytes remain, there is no
/// "safe to delete" outcome. Playback and storage independence are unknown.
#derive(ToJson)
pub(all) struct Impact {
  decision : String
  selected_originals : Array[String]
  selected_backups : Array[String]
  remaining_original_pairs : Int32
  remaining_backup_pairs : Int32
  lost_roles : Array[String]
  lost_backup_roles : Array[String]
  split_groups : Array[Int32]
  lost_backup_groups : Array[Int32]
  unverified_originals : Array[String]
  unverified_backups : Array[String]
}

///|
priv struct Remaining {
  mut originals : Int32
  mut backups : Int32
  mut lost : Bool
}

///|
/// Tokens refer only to this report's sorted rows, never filesystem paths.
/// Refuse partial selections on unknown or repeated tokens. Only exact copies
/// of members of unambiguous original pairs can contribute to coverage.
pub fn preview(report : Report, selection : Array[String]) -> Impact? {
  guard !selection.is_empty() else { return None }
  let requested = Map([])
  for token in selection {
    guard !requested.contains(token) else { return None }
    requested[token] = true
  }
  let selected_originals = []
  let selected_backups = []
  let excluded = Map([])
  let labels = Map([])
  for i, label in report.backup_labels {
    // Duplicate display labels cannot identify a specific copy to omit.
    guard !labels.contains(label) else { return None }
    labels[label] = true
    if requested.contains("B\{i + 1}") {
      selected_backups.push(label)
      excluded[label] = true
    }
  }
  let unverified_originals = []
  let known = Map([])
  let lost_roles = []
  let lost_backup_roles = []
  let remaining = report.groups.map(_ => Remaining::{
    originals: 0,
    backups: 0,
    lost: false,
  })
  for i, row in report.files {
    let removed = requested.contains("O\{i + 1}")
    if removed {
      selected_originals.push(row.source)
    }
    guard row.group > 0 &&
      report.groups[row.group - 1] is { photos: 1, movies: 1, .. } else {
      if removed {
        unverified_originals.push(row.source)
      }
      continue
    }
    let state = remaining[row.group - 1]
    let mut has_backup = false
    for copy in row.exact_copies {
      known[copy] = true
      if !excluded.contains(copy) {
        has_backup = true
      }
    }
    if !removed {
      state.originals += 1
    }
    if has_backup {
      state.backups += 1
    }
    if !has_backup && !row.exact_copies.is_empty() {
      lost_backup_roles.push(row.source)
    }
    if removed && !has_backup {
      state.lost = true
      lost_roles.push(row.source)
    }
  }
  guard selected_originals.length() + selected_backups.length() ==
    selection.length() else {
    return None
  }
  let unverified_backups = selected_backups.filter(name => !known.contains(name))
  let split_groups = []
  let lost_backup_groups = []
  let mut original_count = 0
  let mut backup_count = 0
  for i, group in report.groups {
    if group.photos != 1 || group.movies != 1 {
      continue
    }
    let state = remaining[i]
    if state.originals == 2 {
      original_count += 1
    }
    if state.backups == 2 {
      backup_count += 1
    } else if group.complete {
      lost_backup_groups.push(group.number)
    }
    if !state.lost && state.originals < 2 && state.backups < 2 {
      split_groups.push(group.number)
    }
  }
  let blocked = !lost_roles.is_empty() ||
    !lost_backup_roles.is_empty() ||
    !split_groups.is_empty() ||
    !lost_backup_groups.is_empty() ||
    !unverified_originals.is_empty() ||
    !unverified_backups.is_empty()
  Some({
    decision: if blocked {
      "block"
    } else {
      "review"
    },
    selected_originals,
    selected_backups,
    remaining_original_pairs: original_count,
    remaining_backup_pairs: backup_count,
    lost_roles,
    lost_backup_roles,
    split_groups,
    lost_backup_groups,
    unverified_originals,
    unverified_backups,
  })
}
