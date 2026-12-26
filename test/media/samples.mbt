///|
/// Synthetic inputs shared by the portable regressions and memory example.
/// The build embeds only these four files. This package stays in the repo.
pub struct Samples {
  still : Bytes
  motion : Bytes
  jpeg : Bytes
  grid_still : Bytes
}

///|
pub fn samples() -> Samples {
  { still, motion, jpeg, grid_still, }
}
