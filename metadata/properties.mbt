///|
priv struct ImageDimensions {
  primary : (Int32, Int32)
  tile : (Int32, Int32)?
}

///|
/// Read the HEVC configuration record's array boundaries only. Each
/// parameter set is length-prefixed. Never read the HEVC picture data.
fn check_configuration(config : Span) -> Unit raise MetadataError {
  guard config.num(0, 1) == 1 else { raise Unsupported }
  let arrays = config.num(22, 1)
  let mut rest = config.tail(23)
  let mut units = 0
  for _ in 0..<arrays {
    let count = rest.num(1, 2)
    guard count <= 4096 - units else { raise Unsupported }
    units += count
    rest = rest.tail(3)
    for _ in 0..<count {
      let length = rest.num(0, 2)
      guard length >= 2 else { raise Malformed }
      rest = rest.tail(2 + length)
    }
  }
  guard units > 0 && rest.length == 0 else { raise Malformed }
}

///|
/// ipma associates one-based ipco indexes with an item. The high bit
/// marks an essential property and is not part of the index. A property
/// elsewhere in the file cannot supply a missing size or configuration.
fn item_size(
  properties : Array[Box],
  links : Span,
  width : Int32,
  coded : Bool,
  checked : Map[Int32, Bool],
) -> (Int32, Int32) raise MetadataError {
  let essential = if width == 1 { 128 } else { 32768 }
  let mut size = None
  let mut configured = false
  for i in 0..<(links.length / width) {
    let raw = links.num(i * width, width)
    if raw == 0 {
      continue
    }
    let index = raw & (essential - 1)
    guard index > 0 && index <= properties.length() else { raise Malformed }
    let property = properties[index - 1]
    let body = property.body
    if property.kind == b"ispe" {
      guard size is None else { raise Ambiguous }
      guard body.num(0, 4) == 0 else { raise Unsupported }
      guard body.length == 12 else { raise Malformed }
      let x = body.num(4, 4)
      let y = body.num(8, 4)
      guard x > 0 && y > 0 else { raise Malformed }
      size = Some((x, y))
    } else if property.kind == b"hvcC" {
      guard coded && !configured else { raise Ambiguous }
      configured = true
      // All tiles may reference the same configuration record.
      if !checked.contains(index) {
        check_configuration(body)
        checked[index] = true
      }
    }
  }
  guard configured == coded && size is Some(result) else { raise Malformed }
  result
}

///|
/// Support one local property table with either item ID width and
/// either index width. Validate the primary and every referenced tile.
fn image_properties(
  fields : Array[Box],
  image : Int32,
  coded : Map[Int32, Bool],
  tiles : Map[Int32, Bool],
) -> ImageDimensions raise MetadataError {
  guard optional_box(fields, b"iprp") is Some(container) else {
    raise Malformed
  }
  let contents = boxes(container)
  guard optional_box(contents, b"ipco") is Some(values) &&
    optional_box(contents, b"ipma") is Some(table) else {
    raise Malformed
  }
  let properties = boxes(values)
  let version = table.num(0, 1)
  let flags = table.num(1, 3)
  guard version <= 1 && flags <= 1 else { raise Unsupported }
  let item_width = if version == 0 { 2 } else { 4 }
  let width = flags + 1
  let count = table.num(4, 4)
  guard count <= 4096 else { raise Unsupported }
  let mut rest = table.tail(8)
  let seen = Map([])
  let checked = Map([])
  let mut primary = None
  let mut tile = None
  let mut found = 0
  for _ in 0..<count {
    let id = rest.num(0, item_width)
    guard coded.get(id) is Some(is_coded) else { raise Malformed }
    guard !seen.contains(id) else { raise Ambiguous }
    seen[id] = true
    let bytes = rest.num(item_width, 1) * width
    let links = rest.part(item_width + 1, bytes)
    rest = rest.tail(item_width + 1 + bytes)
    if id == image || tiles.contains(id) {
      let size = item_size(properties, links, width, is_coded, checked)
      if id == image {
        primary = Some(size)
      } else {
        if tile is Some(previous) && previous != size {
          raise Unsupported
        }
        tile = Some(size)
        found += 1
      }
    }
  }
  guard rest.length == 0 && found == tiles.length() && primary is Some(value) else {
    raise Malformed
  }
  { primary: value, tile, }
}
