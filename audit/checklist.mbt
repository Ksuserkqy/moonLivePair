///|
/// Read-only inventory of original roles lacking an exact backup.
/// Paths are advisory only and never used to identify a pair.
#derive(ToJson)
pub(all) struct BackupItem {
  source : String
  group : Int32
  movie : Bool
  reason : Status
  bytes : Int32
  occupied_by : Array[String]
}

///|
/// Keep aggregate sizes exact when a JSON consumer only supports doubles.
#derive(ToJson)
pub(all) struct Checklist {
  items : Array[BackupItem]
  total_bytes : String
  retry : Array[String]
}

///|
/// Work only from the current scan. No hypothetical preview, media reads
/// or destination writes. Unknown or repeated originals cannot be promoted
/// to actionable entries. A failed comparison needs a retry first.
fn checklist(
  original : Array[File],
  backup : Array[File],
  backup_labels : Array[String],
  files : Array[Evidence],
  groups : Array[Group],
) -> Checklist {
  let pending = []
  let occupied : Map[String, Array[String]] = Map([])
  let retry = []
  for i, row in files {
    guard in_pair(groups, row.group) else { continue }
    match row.status {
      Missing | BytesChanged | SameFile => {
        let path = original[i].name.to_lower()
        let labels = occupied.get_or_init(path, () => [])
        pending.push((i, labels))
      }
      Unreadable => retry.push(row.source)
      _ => ()
    }
  }
  if !pending.is_empty() {
    for i, file in backup {
      if occupied.get(file.name.to_lower()) is Some(labels) {
        labels.push(backup_labels[i])
      }
    }
  }
  let mut total = 0L
  let items = pending.map(pair => {
    let (i, occupied_by) = pair
    let row = files[i]
    let bytes = original[i].size
    total += bytes.to_int64()
    BackupItem::{
      source: row.source,
      group: row.group,
      movie: row.movie,
      reason: row.status,
      bytes,
      occupied_by,
    }
  })
  { items, total_bytes: total.to_string(), retry, }
}
