///|
/// The no-argument demo can be run from an arbitrary working directory.
/// A directory called "fixtures" alone is never consent to show its names.
/// This allowlist controls display only, never metadata matching.
fn public_demo_labels(left : Tree, right : Tree) -> Bool {
  let originals = [
    "IMG_001.JPG", "IMG_001.MOV", "IMG_002.JPG", "IMG_002.MOV", "IMG_003.JPG", "IMG_003.MOV",
  ]
  let backups = [
    "IMG_001.JPG", "IMG_001.MOV", "IMG_002.JPG", "IMG_003.JPG", "IMG_003.MOV", "renamed.MOV",
  ]
  for (tree, labels) in [(left, originals), (right, backups)] {
    let files = tree.entries()
    guard files.length() == labels.length() else { return false }
    for i, entry in files {
      guard entry.name() == labels[i] else { return false }
    }
  }
  true
}

///|
/// Parse metadata using short-lived handles. Replace names before they
/// reach the report unless the user explicitly requests relative labels.
fn inspect_tree(
  tree : Tree,
  prefix : String,
  names : Bool,
) -> Array[@audit.File] {
  let files = []
  for i, entry in tree.entries() {
    let handle = entry.open_read()
    let file = @audit.identify(i, entry.name(), entry.size(), (at, len) => {
      handle.read(at, len, false)[:]
    })
    let id = if handle.close() { file.id } else { Err(@audit.Unreadable) }
    let name = if names { file.name } else { "\{prefix}\{i + 1}" }
    files.push({ ..file, name, id, })
  }
  files
}

///|
fn verify_trees(left : Tree, right : Tree, names : Bool) -> @audit.Report {
  let original = inspect_tree(left, "O", names)
  let backup = inspect_tree(right, "B", names)
  @audit.verify(original, backup, (a, b) => {
    let source = left.entries()[a.index]
    let copy = right.entries()[b.index]
    if source.shares_file(copy) {
      return @audit.Shared
    }
    let x = source.open_read()
    let y = copy.open_read()
    let result = @audit.compare_ranges(
      a.size,
      (at, n) => x.read(at, n, true)[:],
      (at, n) => y.read(at, n, true)[:],
    )
    let x_ok = x.close()
    let y_ok = y.close()
    if x_ok && y_ok {
      result
    } else {
      @audit.ReadFailed
    }
  })
}
