///|
/// Moon embeds the synthetic files at build time. No filesystem at runtime.
fn main {
  let { still, motion, jpeg, grid_still, } = @media.samples()
  let source = [("photo.heic", still), ("clip.mov", motion)]
  let copies = [("renamed.mov", motion), ("copy.HEIC", still)]
  let changed = [("renamed.mov", motion), ("photo.jpg", jpeg)]
  let intact = @audit.verify_bytes(source, copies)
  let different = @audit.verify_bytes(source, changed)
  let tiled = [("grid.heic", grid_still), ("clip.mov", motion)]
  let grid = @audit.verify_bytes(tiled, tiled)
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
