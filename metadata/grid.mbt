///|
/// The image grid descriptor and the dimg references must describe the
/// same grid. Only direct, distinct, unprotected hvc1 inputs are supported.
fn grid_tiles(
  link : Span,
  coded : Map[Int32, Bool],
) -> Map[Int32, Bool] raise MetadataError {
  let count = link.num(2, 2)
  guard count <= 4096 else { raise Unsupported }
  guard count > 0 && link.length == 4 + 2 * count else { raise Malformed }
  let tiles = Map([])
  for i in 0..<count {
    let target = link.num(4 + i * 2, 2)
    guard coded.get(target) is Some(valid) else { raise Malformed }
    guard valid else { raise Unsupported }
    guard !tiles.contains(target) else { raise Ambiguous }
    tiles[target] = true
  }
  tiles
}

///|
fn check_grid(
  descriptor : Span,
  count : Int32,
  dimensions : ImageDimensions,
) -> Unit raise MetadataError {
  guard descriptor.num(0, 1) == 0 else { raise Unsupported }
  let flags = descriptor.num(1, 1)
  guard flags <= 1 else { raise Unsupported }
  let size = if flags == 1 { 4 } else { 2 }
  let rows = descriptor.num(2, 1) + 1
  let columns = descriptor.num(3, 1) + 1
  guard rows * columns == count && descriptor.length == 4 + 2 * size else {
    raise Malformed
  }
  let width = descriptor.num(4, size)
  let height = descriptor.num(4 + size, size)
  guard dimensions.primary == (width, height) &&
    dimensions.tile is Some((tile_width, tile_height)) else {
    raise Malformed
  }
  // The last row and column may be cropped. Divide positive dimensions
  // instead of multiplying a potentially large tile size by the count.
  guard (width - 1) / tile_width + 1 == columns &&
    (height - 1) / tile_height + 1 == rows else {
    raise Malformed
  }
}
