///|
/// The storage adapter owns the files. Only the opaque index is needed to
/// reopen one. A display label can be anonymous and never influences matching.
pub(all) struct File {
  index : Int32
  name : String
  movie : Bool
  size : Int32
  id : Result[String, Status]
}

///|
#derive(Eq)
pub(all) enum Status {
  Exact
  Missing
  BytesChanged
  NoIdentifier
  Malformed
  Unsupported
  Ambiguous
  Unreadable
  SameFile
}

///|
pub impl ToJson for Status with fn to_json(self) {
  match self {
    Exact => "exact"
    Missing => "missing"
    BytesChanged => "bytes_changed"
    NoIdentifier => "missing_identifier"
    Malformed => "malformed"
    Unsupported => "unsupported"
    Ambiguous => "ambiguous"
    Unreadable => "unreadable"
    SameFile => "same_file"
  }
}

///|
/// The storage adapter must report an alias of the same physical file as
/// Shared. A shared file is never independent evidence of a backup.
pub(all) enum Comparison {
  Identical
  Different
  ReadFailed
  Shared
}

///|
/// Report fields deliberately omit identifiers, file handles and absolute paths.
/// Group zero denotes an unidentifiable original. Never join unknowns together.
#derive(ToJson)
pub(all) struct Evidence {
  source : String
  movie : Bool
  group : Int32
  status : Status
  id_role_candidates : Array[String]
  exact_copies : Array[String]
  changed_copies : Array[String]
  unreadable : Array[String]
  shared_files : Array[String]
}

///|
#derive(ToJson)
pub(all) struct Group {
  number : Int32
  photos : Int32
  movies : Int32
  complete : Bool
  review : Bool
}

///|
#derive(ToJson)
pub(all) struct Unresolved {
  name : String
  status : Status
}

///|
/// The backup has an ID known to the source, but that role has no
/// unique reference. Keep the leads separate from byte evidence.
#derive(ToJson)
pub(all) struct RecoveryClue {
  group : Int32
  movie : Bool
  original_count : Int32
  backups : Array[String]
}

///|
/// Both roles exist in the backup, but no original has the identifier.
/// Keep all variants together. Only an original can supply byte evidence.
#derive(ToJson)
pub(all) struct BackupOnlyGroup {
  photos : Array[String]
  movies : Array[String]
}

///|
#derive(ToJson)
pub(all) struct Report {
  original_files : Int32
  backup_files : Int32
  backup_labels : Array[String]
  original_pairs : Int32
  unpaired_originals : Array[String]
  complete_byte_identical_pairs : Int32
  review : Bool
  files : Array[Evidence]
  groups : Array[Group]
  recovery_clues : Array[RecoveryClue]
  unresolved_backup : Array[Unresolved]
  unrelated_backup : Array[String]
  backup_only_groups : Array[BackupOnlyGroup]
  checklist : Checklist
}
