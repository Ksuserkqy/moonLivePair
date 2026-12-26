///|
/// JPEG T.81 B.2.2. Map a component ID to its declaration order and
/// number of blocks in an interleaved minimum coded unit.
priv struct JpegFrame {
  marker : Int32
  components : Map[Int32, (Int32, Int32)]
}

///|
fn jpeg_frame(marker : Int32, body : Span) -> JpegFrame raise MetadataError {
  let count = body.num(5, 1)
  guard count > 0 &&
    (marker != 0xc2 || count <= 4) &&
    body.length == 6 + count * 3 &&
    body.num(1, 2) > 0 &&
    body.num(3, 2) > 0 else {
    raise Malformed
  }
  let precision = body.num(0, 1)
  guard precision == 8 || (marker != 0xc0 && precision == 12) else {
    raise Malformed
  }
  let components = Map([])
  let entries = body.bytes(6, count * 3)
  for i in 0..<count {
    let id = entries[3 * i].to_int()
    let sampling = entries[3 * i + 1].to_int()
    let h = sampling >> 4
    let v = sampling & 15
    guard !components.contains(id) &&
      h >= 1 &&
      h <= 4 &&
      v >= 1 &&
      v <= 4 &&
      entries[3 * i + 2] <= 3 else {
      raise Malformed
    }
    components[id] = (i, h * v)
  }
  { marker, components, }
}

///|
/// JPEG T.81 B.2.3. The first scan must reference a strictly ordered
/// subset of this frame's components. No entropy-coded bytes are read.
fn jpeg_first_scan(frame : JpegFrame, body : Span) -> Unit raise MetadataError {
  let count = body.num(0, 1)
  guard count > 0 && count <= 4 && body.length == 4 + count * 2 else {
    raise Malformed
  }
  let entries = body.bytes(1, count * 2)
  let limit = if frame.marker == 0xc0 { 1 } else { 3 }
  let mut previous = -1
  let mut blocks = 0
  for i in 0..<count {
    let id = entries[2 * i].to_int()
    guard frame.components.get(id) is Some((order, size)) && order > previous else {
      raise Malformed
    }
    previous = order
    blocks += size
    let tables = entries[2 * i + 1].to_int()
    guard tables >> 4 <= limit && (tables & 15) <= limit else {
      raise Malformed
    }
    if frame.marker == 0xc2 && (tables & 15) != 0 {
      raise Malformed
    }
  }
  guard count == 1 || blocks <= 10 else { raise Malformed }
  let params = body.num(body.length - 3, 3)
  if frame.marker == 0xc2 {
    // Initial progressive DC scan: Ss = Se = Ah = 0, Al in 0..13.
    guard params <= 13 else { raise Malformed }
  } else {
    // Sequential DCT: all 64 coefficients, no successive approximation.
    guard params == 0x003f00 else { raise Malformed }
  }
}
