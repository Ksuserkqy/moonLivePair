///|
/// An extension selects a parser. Only validated container metadata can
/// establish identity. Keep the role even when metadata is unavailable.
pub fn identify(
  index : Int32,
  name : String,
  size : Int32,
  read : (Int32, Int32) -> BytesView,
) -> File {
  let lower = name.to_lower()
  let movie = lower.has_suffix(".mov")
  let format = if movie {
    @metadata.Mov
  } else if lower.has_suffix(".heic") {
    @metadata.Heic
  } else if lower.has_suffix(".jpeg") || lower.has_suffix(".jpg") {
    @metadata.Jpeg
  } else {
    return { index, name, movie, size, id: Err(Unsupported), }
  }
  let id = Ok(@metadata.parse_ranges(format, size, read)) catch {
    @metadata.MissingIdentifier => Err(NoIdentifier)
    @metadata.Malformed => Err(Malformed)
    @metadata.Unsupported => Err(Unsupported)
    @metadata.Ambiguous => Err(Ambiguous)
    @metadata.ReadError => Err(Unreadable)
  }
  { index, name, movie, size, id, }
}

///|
/// Compare every byte, bounded to two 256 KiB windows. A short read is
/// inconclusive, even if both readers return the same truncated data.
pub fn compare_ranges(
  size : Int32,
  left : (Int32, Int32) -> BytesView,
  right : (Int32, Int32) -> BytesView,
) -> Comparison {
  guard size > 0 else { return ReadFailed }
  let mut at = 0
  while at < size {
    let n = (size - at).min(262144)
    let a = left(at, n)
    let b = right(at, n)
    guard a.length() == n && b.length() == n else { return ReadFailed }
    if a != b {
      return Different
    }
    at += n
  }
  Identical
}

///|
priv struct Bucket {
  number : Int32
  mut photos : Int32
  mut movies : Int32
  mut exact : Int32
  mut review : Bool
}

///|
fn blank(file : File, group : Int32, status : Status) -> Evidence {
  {
    source: file.name,
    movie: file.movie,
    group,
    status,
    id_role_candidates: [],
    exact_copies: [],
    changed_copies: [],
    unreadable: [],
    shared_files: [],
  }
}

///|
fn check_file(
  file : File,
  group : Bucket,
  candidates : Array[File],
  compare : (File, File) -> Comparison,
) -> Evidence {
  // Repeated roles in the source have no unique original. Avoid a Cartesian
  // product of comparisons and never pick a winner based on directory order.
  let originals = if file.movie { group.movies } else { group.photos }
  if originals != 1 {
    return blank(file, group.number, Ambiguous)
  }
  let row = blank(file, group.number, Missing)
  for other in candidates {
    row.id_role_candidates.push(other.name)
    let result = if other.size != file.size {
      Different
    } else {
      compare(file, other)
    }
    match result {
      Identical => row.exact_copies.push(other.name)
      Different => row.changed_copies.push(other.name)
      ReadFailed => row.unreadable.push(other.name)
      Shared => row.shared_files.push(other.name)
    }
  }
  let status = if !row.exact_copies.is_empty() {
    group.exact += 1
    Exact
  } else if !row.unreadable.is_empty() {
    Unreadable
  } else if !row.shared_files.is_empty() {
    SameFile
  } else if !candidates.is_empty() {
    BytesChanged
  } else {
    Missing
  }
  if candidates.length() != 1 || status != Exact {
    group.review = true
  }
  { ..row, status, }
}

///|
/// A source row belongs in the denominator only for a unique pair.
/// Neither a successful single-file comparison nor a known ID suffices.
fn in_pair(groups : Array[Group], number : Int32) -> Bool {
  number > 0 &&
  number <= groups.length() &&
  groups[number - 1] is { photos: 1, movies: 1, .. }
}

///|
/// Linear indexing by identifier and role. Report in input order, with
/// deterministic group numbers assigned at first sight of an identifier.
/// With redact=true, callbacks and report labels receive O/B numbers.
/// Original names are used only for the local path collision warning.
pub fn verify(
  original : Array[File],
  backup : Array[File],
  compare : (File, File) -> Comparison,
  redact~ : Bool = false,
) -> Report {
  let by_id : Map[String, Bucket] = Map([])
  let ordered = []
  let mut review = original.is_empty()
  for file in original {
    guard file.id is Ok(id) else {
      review = true
      continue
    }
    let bucket = by_id.get_or_init(id, () => {
      let group = Bucket::{
        number: ordered.length() + 1,
        photos: 0,
        movies: 0,
        exact: 0,
        review: false,
      }
      ordered.push(group)
      group
    })
    if file.movie {
      bucket.movies += 1
    } else {
      bucket.photos += 1
    }
  }
  let candidates : Map[(String, Bool), Array[File]] = Map([])
  let recovery_clues = []
  let leads : Map[(Int32, Bool), Array[String]] = Map([])
  let unresolved_backup = []
  let unrelated_backup = []
  let unmatched : Map[String, BackupOnlyGroup] = Map([])
  let unmatched_order = []
  let backup_labels = []
  for i, input in backup {
    let file = if redact { { ..input, name: "B\{i+1}", } } else { input }
    backup_labels.push(file.name)
    match file.id {
      Err(status) => {
        unresolved_backup.push(Unresolved::{ name: file.name, status, })
        review = true
      }
      Ok(id) => {
        guard by_id.get(id) is Some(group) else {
          unrelated_backup.push(file.name)
          // An identifier absent from the source can still link two roles
          // to investigate. Never use these entries as byte references.
          let lead = unmatched.get_or_init(id, () => {
            let lead = BackupOnlyGroup::{ photos: [], movies: [], }
            unmatched_order.push(lead)
            lead
          })
          if file.movie {
            lead.movies.push(file.name)
          } else {
            lead.photos.push(file.name)
          }
          continue
        }
        let originals = if file.movie { group.movies } else { group.photos }
        if originals == 1 {
          candidates.get_or_init((id, file.movie), () => []).push(file)
        } else {
          // One clue per group and role, even for thousands of duplicate
          // originals. An absent reference can never prove byte identity.
          let labels = leads.get_or_init((group.number, file.movie), () => {
            let backups = []
            recovery_clues.push(RecoveryClue::{
              group: group.number,
              movie: file.movie,
              original_count: originals,
              backups,
            })
            backups
          })
          labels.push(file.name)
        }
      }
    }
  }
  let backup_only_groups = unmatched_order.filter(lead => {
    !lead.photos.is_empty() && !lead.movies.is_empty()
  })
  if !backup_only_groups.is_empty() {
    review = true
  }
  let files = original.mapi((i, input) => {
    let file = if redact { { ..input, name: "O\{i+1}", } } else { input }
    match file.id {
      Err(status) => blank(file, 0, status)
      Ok(id) =>
        check_file(
          file,
          by_id[id],
          candidates.get_or_default((id, file.movie), []),
          compare,
        )
    }
  })
  let mut pairs = 0
  let mut preserved = 0
  let groups = ordered.map(bucket => {
    let valid = bucket.photos == 1 && bucket.movies == 1
    let complete = valid && bucket.exact == 2
    if valid {
      pairs += 1
    }
    if complete {
      preserved += 1
    }
    let needs_review = !complete || bucket.review
    if needs_review {
      review = true
    }
    Group::{
      number: bucket.number,
      photos: bucket.photos,
      movies: bucket.movies,
      complete,
      review: needs_review,
    }
  })
  let unpaired_originals = []
  for row in files {
    if !in_pair(groups, row.group) {
      unpaired_originals.push(row.source)
    }
  }
  {
    original_files: original.length(),
    backup_files: backup.length(),
    backup_labels,
    original_pairs: pairs,
    unpaired_originals,
    complete_byte_identical_pairs: preserved,
    review,
    files,
    groups,
    recovery_clues,
    unresolved_backup,
    unrelated_backup,
    backup_only_groups,
    checklist: checklist(original, backup, backup_labels, files, groups),
  }
}
