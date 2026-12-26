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
fn check_grid(descriptor : Span, count : Int32) -> Unit raise MetadataError {
  guard descriptor.num(0, 1) == 0 else { raise Unsupported }
  let flags = descriptor.num(1, 1)
  guard flags <= 1 else { raise Unsupported }
  let size = if flags == 1 { 4 } else { 2 }
  let rows = descriptor.num(2, 1) + 1
  let columns = descriptor.num(3, 1) + 1
  guard rows * columns == count &&
    descriptor.length == 4 + 2 * size &&
    descriptor.num(4, size) > 0 &&
    descriptor.num(4 + size, size) > 0 else {
    raise Malformed
  }
}

///|
/// Walk sorted item extents and top-level boxes once. An extent must fit
/// entirely within a single mdat body and cannot alias another item.
fn check_media(
  root : Array[Box],
  media : Array[Span],
) -> Unit raise MetadataError {
  media.sort_by_key(item => item.base)
  let mut index = 0
  let mut last_end = 0
  for item in media {
    guard item.base >= last_end else { raise Malformed }
    while index < root.length() &&
          root[index].body.base + root[index].body.length <= item.base {
      index += 1
    }
    guard index < root.length() else { raise Malformed }
    let box = root[index]
    last_end = item.base + item.length
    guard box.kind == b"mdat" &&
      item.base >= box.body.base &&
      last_end <= box.body.base + box.body.length else {
      raise Malformed
    }
  }
}
