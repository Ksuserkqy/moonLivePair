///|
/// Only accept an Exif item explicitly associated with the primary image.
/// The Exif offset in a HEIF item is relative to the end of its 4-byte field.
fn heic(file : Span) -> String raise MetadataError {
  let root = container(file, false)
  let meta = required_box(root, b"meta")
  guard meta.num(0, 4) == 0 else { raise Unsupported }
  let fields = boxes(meta.tail(4))
  guard required_box(fields, b"hdlr").bytes(8, 4) == b"pict" else {
    raise Unsupported
  }
  let primary = required_box(fields, b"pitm")
  guard primary.num(0, 4) == 0 else { raise Unsupported }
  let image = primary.num(4, 2)
  let info = required_box(fields, b"iinf")
  guard info.num(0, 4) == 0 else { raise Unsupported }
  let items = boxes(info.tail(6))
  guard items.length() == info.num(4, 2) else { raise Malformed }
  let mut exif = None
  let ids = Map([])
  for item in items {
    let body = item.body
    guard item.kind == b"infe" && body.num(0, 1) == 2 else { raise Unsupported }
    let id = body.num(4, 2)
    guard id != 0 && !ids.contains(id) else { raise Ambiguous }
    let kind = body.bytes(8, 4)
    ids[id] = true
    if id == image {
      guard (kind == b"hvc1" || kind == b"grid") && body.num(6, 2) == 0 else {
        raise Unsupported
      }
    }
    if kind == b"Exif" {
      guard exif is None else { raise Ambiguous }
      guard body.num(6, 2) == 0 else { raise Unsupported }
      exif = Some(id)
    }
  }
  guard ids.contains(image) else { raise Malformed }
  guard exif is Some(id) else { raise MissingIdentifier }
  let refs = required_box(fields, b"iref")
  guard refs.num(0, 4) == 0 else { raise Unsupported }
  let mut described = false
  for link in boxes(refs.tail(4)) {
    if link.kind == b"cdsc" && link.body.num(0, 2) == id {
      guard !described &&
        link.body.length == 6 &&
        link.body.num(2, 2) == 1 &&
        link.body.num(4, 2) == image else {
        raise Ambiguous
      }
      described = true
    }
  }
  guard described else { raise MissingIdentifier }
  let (item, picture, inline) = locate(
    file,
    required_box(fields, b"iloc"),
    id,
    image,
    optional_box(fields, b"idat"),
  )
  guard in_media(root, item) && (inline || in_media(root, picture)) else {
    raise Malformed
  }
  guard picture.base + picture.length <= item.base ||
    item.base + item.length <= picture.base else {
    raise Malformed
  }
  tiff(item.tail(4).tail(item.num(0, 4)))
}

///|
fn in_media(root : Array[Box], item : Span) -> Bool {
  root.any(box => {
    box.kind == b"mdat" &&
    item.base >= box.body.base &&
    item.base + item.length <= box.body.base + box.body.length
  })
}

///|
/// Require single local extents for both the Exif and primary items.
/// A primary image may also use idat. Never follow external references.
fn locate(
  file : Span,
  loc : Span,
  wanted : Int32,
  image : Int32,
  idat : Span?,
) -> (Span, Span, Bool) raise MetadataError {
  let version = loc.num(0, 1)
  guard version <= 1 && loc.num(1, 3) == 0 else { raise Unsupported }
  let widths = loc.num(4, 2)
  let offset_size = widths >> 12
  let length_size = (widths >> 8) & 15
  let base_size = (widths >> 4) & 15
  let index_size = widths & 15
  for width in [offset_size, length_size, base_size, index_size] {
    guard width == 0 || width == 4 || width == 8 else { raise Unsupported }
  }
  guard length_size > 0 && (version == 1 || index_size == 0) else {
    raise Unsupported
  }
  let count = loc.num(6, 2)
  guard count <= 4096 else { raise Unsupported }
  let mut rest = loc.tail(8)
  let mut result = None
  let mut primary = None
  let seen = Map([])
  for _ in 0..<count {
    let id = rest.num(0, 2)
    guard !seen.contains(id) else { raise Ambiguous }
    seen[id] = true
    let construction = if version == 1 { rest.num(2, 2) } else { 0 }
    let fields = rest.tail(if version == 1 { 4 } else { 2 })
    let n = fields.num(2 + base_size, 2)
    let extents = fields.tail(4 + base_size)
    let stride = index_size + offset_size + length_size
    if id == wanted || id == image {
      guard fields.num(0, 2) == 0 && n == 1 else { raise Unsupported }
      let base = if base_size == 0 { 0 } else { fields.num(2, base_size) }
      let offset = if offset_size == 0 {
        0
      } else {
        extents.num(index_size, offset_size)
      }
      let len = extents.num(index_size + offset_size, length_size)
      guard len > 0 else { raise Malformed }
      let parent = match (construction, idat) {
        (0, _) => file
        (1, Some(data)) if id == image => data
        _ => raise Unsupported
      }
      let span = parent.tail(base).part(offset, len)
      if id == wanted {
        result = Some(span)
      } else {
        primary = Some((span, construction == 1))
      }
    }
    rest = extents.tail(n * stride)
  }
  guard rest.length == 0 && primary is Some((picture, inline)) else {
    raise Malformed
  }
  guard result is Some(item) else { raise MissingIdentifier }
  (item, picture, inline)
}
