///|
/// Verify two ordered sets of (relative name, file bytes) already in memory.
/// An extension selects the parser. Pairing uses the embedded identifier
/// and role, followed by byte comparison. No host or filesystem is needed.
///
/// Labels default to O1, O2, … and B1, B2, … in input order. Use
/// `redact=false` only for unique, shareable labels. Path conflicts are
/// computed before redaction. Bytes alone cannot prove storage independence.
/// For large files or hard-link checks, use `identify` and `verify` instead.
pub fn verify_bytes(
  original : Array[(String, Bytes)],
  backup : Array[(String, Bytes)],
  redact~ : Bool = true,
) -> Report {
  fn inspect_files(files : Array[(String, Bytes)]) -> Array[File] {
    files.mapi((index, entry) => {
      let (name, bytes) = entry
      identify(index, name, bytes.length(), (at, n) => bytes[at:at + n])
    })
  }
  verify(
    inspect_files(original),
    inspect_files(backup),
    (a, b) => {
      let left = original[a.index].1
      let right = backup[b.index].1
      compare_ranges(a.size, (at, n) => left[at:at + n], (at, n) => {
        right[at:at + n]
      })
    },
    redact~,
  )
}
