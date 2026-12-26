///|
/// A host can supply any stable byte source. This example uses only
/// synthetic files embedded by moon at build time.
fn inspect_files(files : Array[(String, Bytes)]) -> Array[@audit.File] {
  let items = []
  for i, item in files {
    let (label, bytes) = item
    items.push(
      @audit.identify(i, label, bytes.length(), (at, n) => bytes[at:at + n]),
    )
  }
  items
}

///|
fn audit_buffers(
  source : Array[(String, Bytes)],
  backup : Array[(String, Bytes)],
) -> @audit.Report {
  @audit.verify(inspect_files(source), inspect_files(backup), (a, b) => {
    let left = source[a.index].1
    let right = backup[b.index].1
    @audit.compare_ranges(a.size, (at, n) => left[at:at + n], (at, n) => {
      right[at:at + n]
    })
  })
}

///|
fn main {
  let source = [("photo.heic", still), ("clip.mov", motion)]
  let copies = [("renamed.mov", motion), ("copy.HEIC", still)]
  let changed = [("renamed.mov", motion), ("photo.jpg", jpeg)]
  let intact = audit_buffers(source, copies)
  let different = audit_buffers(source, changed)
  let tiled = [("grid.heic", grid_still), ("clip.mov", motion)]
  let grid = audit_buffers(tiled, tiled)
  println("Renamed copies: \{intact.complete_byte_identical_pairs} complete")
  println(
    "Same ID, different still: \{different.complete_byte_identical_pairs} complete",
  )
  println("12-tile HEIC: \{grid.complete_byte_identical_pairs} complete")
  if @audit.preview(intact, ["O1", "B1"]) is Some(plan) {
    println(
      "Exclude O1 and B1: \{plan.decision}, \{plan.split_groups.length()} split",
    )
  }
}
