///|
/// Walk JPEG markers only up to the first scan. A signature inside entropy
/// data, XMP or a comment cannot claim to be the image's Exif segment.
fn jpeg(file : Span) -> String raise MetadataError {
  // Inspect EOI first. Seeking to the tail between SOI and APP1 would
  // evict the header from the single read-ahead window on both hosts.
  guard file.length >= 4 &&
    file.num(file.length - 2, 2) == 0xffd9 &&
    file.num(0, 2) == 0xffd8 else {
    raise Malformed
  }
  let mut rest = file.part(2, file.length - 4)
  let mut found = None
  let mut components = 0
  for _ in 0..<4096 {
    guard rest.num(0, 1) == 255 else { raise Malformed }
    let tag = rest.num(1, 1)
    if tag == 255 {
      rest = rest.tail(1)
      continue
    }
    guard tag >= 0xc0 && (tag < 0xd0 || tag > 0xd9) else { raise Malformed }
    let n = rest.num(2, 2)
    let payload = rest.part(4, n - 2)
    // Require a frame with dimensions and a matching scan header before
    // using Exif as evidence for the still-image role.
    if tag == 0xc0 || tag == 0xc1 || tag == 0xc2 {
      guard components == 0 else { raise Ambiguous }
      components = payload.num(5, 1)
      guard components > 0 &&
        payload.length == 6 + components * 3 &&
        payload.num(1, 2) > 0 &&
        payload.num(3, 2) > 0 else {
        raise Malformed
      }
    }
    if tag == 0xda {
      let count = payload.num(0, 1)
      guard count > 0 &&
        count <= components &&
        payload.length == 4 + count * 2 &&
        rest.length > n + 2 else {
        raise Malformed
      }
      guard found is Some(id) else { raise MissingIdentifier }
      return id
    }
    if tag == 0xe1 &&
      payload.length >= 6 &&
      payload.bytes(0, 6) == b"Exif\x00\x00" {
      guard found is None else { raise Ambiguous }
      found = Some(tiff(payload.tail(6)))
    }
    rest = rest.tail(n + 2)
  }
  raise Unsupported
}

///|
fn byte_order(header : Span) -> Bool raise MetadataError {
  let order = header.bytes(0, 2)
  if order == b"II" {
    return true
  }
  guard order == b"MM" else { raise Malformed }
  false
}

///|
/// Require exactly one correctly typed entry. The trailing next-IFD pointer
/// must fit too. External values cannot point back into their own table.
fn entry(
  parent : Span,
  offset : Int32,
  le : Bool,
  tag : Int32,
  typ : Int32,
) -> (Int32, Int32) raise MetadataError {
  let n = parent.num(offset, 2, le~)
  let table = parent.part(offset + 2, n * 12 + 4)
  let mut found = None
  for i in 0..<n {
    if table.num(i * 12, 2, le~) == tag {
      guard found is None else { raise Ambiguous }
      guard table.num(i * 12 + 2, 2, le~) == typ else { raise Malformed }
      let count = table.num(i * 12 + 4, 4, le~)
      let start = table.num(i * 12 + 8, 4, le~)
      guard start >= offset + 2 + table.length else { raise Malformed }
      found = Some((count, start))
    }
  }
  guard found is Some(pair) else { raise MissingIdentifier }
  pair
}

///|
/// TIFF IFD0 -> ExifIFD -> MakerNote. Apple offsets and byte order are
/// independent of the TIFF header. Tag 17 is ASCII including the final NUL.
fn tiff(data : Span) -> String raise MetadataError {
  let le = byte_order(data)
  guard data.num(2, 2, le~) == 42 else { raise Malformed }
  let root = data.num(4, 4, le~)
  guard root >= 8 else { raise Malformed }
  let (count, exif) = entry(data, root, le, 0x8769, 4)
  guard count == 1 else { raise Malformed }
  let (size, offset) = entry(data, exif, le, 0x927c, 7)
  let note = data.part(offset, size)
  guard note.bytes(0, 12) == b"Apple iOS\x00\x00\x01" else { raise Unsupported }
  let (n, pos) = entry(note, 14, byte_order(note.tail(12)), 17, 2)
  guard n == 37 else { raise Malformed }
  let id = note.part(pos, n)
  guard id.num(36, 1) == 0 else { raise Malformed }
  uuid(id.part(0, 36))
}
