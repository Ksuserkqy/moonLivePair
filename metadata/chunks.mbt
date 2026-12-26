///|
/// A QuickTime sample table has a version/flags word, a count, then
/// fixed-width records. Divide the bounded payload before trusting count.
fn records(table : Span, width : Int32) -> Span raise MetadataError {
  guard table.num(0, 4) == 0 else { raise Unsupported }
  let count = table.num(4, 4)
  let rows = table.tail(8)
  guard count > 0 && rows.length % width == 0 && rows.length / width == count else {
    raise Malformed
  }
  rows
}

///|
fn entries(table : Span) -> Array[Box] raise MetadataError {
  guard table.num(0, 4) == 0 else { raise Unsupported }
  let items = boxes(table.tail(8))
  guard !items.is_empty() && items.length() == table.num(4, 4) else {
    raise Malformed
  }
  items
}

///|
/// Follow only self-contained video descriptions. Data references are
/// checked in memory. No URL, alias or external filename is ever opened.
fn video_descriptions(
  info : Array[Box],
  table : Array[Box],
) -> Int32 raise MetadataError {
  let data = boxes(required_box(info, b"dinf"))
  let refs = entries(required_box(data, b"dref"))
  let descriptions = entries(required_box(table, b"stsd"))
  for description in descriptions {
    let body = description.body
    guard body.length >= 78 && body.num(24, 2) > 0 && body.num(26, 2) > 0 else {
      raise Malformed
    }
    let index = body.num(6, 2)
    guard index > 0 && index <= refs.length() else { raise Malformed }
    let source = refs[index - 1]
    guard (source.kind == b"url " || source.kind == b"alis") &&
      source.body.length == 4 &&
      source.body.num(0, 4) == 1 else {
      raise Unsupported
    }
  }
  descriptions.length()
}

///|
/// Expand stsc only up to the verified chunk count. All indexes are 1-based.
fn samples_per_chunk(
  rows : Span,
  chunks : Int32,
  descriptions : Int32,
) -> Array[Int32] raise MetadataError {
  let runs = rows.length / 12
  guard runs <= chunks else { raise Malformed }
  let counts = []
  for i in 0..<runs {
    let at = i * 12
    let first = rows.num(at, 4)
    let samples = rows.num(at + 4, 4)
    let index = rows.num(at + 8, 4)
    let limit = if i + 1 == runs { chunks + 1 } else { rows.num(at + 12, 4) }
    guard first == counts.length() + 1 &&
      limit > first &&
      limit <= chunks + 1 &&
      samples > 0 &&
      index > 0 &&
      index <= descriptions else {
      raise Malformed
    }
    for _ in first..<limit {
      counts.push(samples)
    }
  }
  counts
}

///|
/// Validate classic, non-fragmented video samples without reading their
/// payload. Cap aggregate work per movie, including multiple video tracks.
fn video_chunks(
  file : Span,
  minf : Span,
  output : Array[Span],
  previous_samples : Int32,
) -> Int32 raise MetadataError {
  let info = boxes(minf)
  let table = boxes(required_box(info, b"stbl"))
  let descriptions = video_descriptions(info, table)
  let (positions, width) = match
    (optional_box(table, b"stco"), optional_box(table, b"co64")) {
    (Some(t), None) => (records(t, 4), 4)
    (None, Some(t)) => (records(t, 8), 8)
    (None, None) => raise Malformed
    _ => raise Ambiguous
  }
  let chunks = positions.length / width
  guard chunks <= 65536 - output.length() else { raise Unsupported }
  let offsets = []
  for i in 0..<chunks {
    offsets.push(positions.num(i * width, width))
  }
  let runs = records(required_box(table, b"stsc"), 12)
  let counts = samples_per_chunk(runs, chunks, descriptions)
  guard optional_box(table, b"stz2") is None else { raise Unsupported }
  let sizes = required_box(table, b"stsz")
  guard sizes.num(0, 4) == 0 else { raise Unsupported }
  let unit = sizes.num(4, 4)
  let total = sizes.num(8, 4)
  guard total <= 1048576 - previous_samples else { raise Unsupported }
  let expected = if unit == 0 { 12 + total * 4 } else { 12 }
  guard total > 0 && sizes.length == expected else { raise Malformed }
  let timing = records(required_box(table, b"stts"), 8)
  let mut left = total
  for i in 0..<(timing.length / 8) {
    let count = timing.num(i * 8, 4)
    guard count > 0 && count <= left else { raise Malformed }
    left -= count
  }
  guard left == 0 else { raise Malformed }
  let mut seen = 0
  for i, count in counts {
    guard count <= total - seen else { raise Malformed }
    let mut bytes = 0
    if unit > 0 {
      guard unit <= file.length / count else { raise Malformed }
      bytes = count * unit
    } else {
      for j in seen..<(seen + count) {
        let n = sizes.num(12 + j * 4, 4)
        guard n > 0 && n <= file.length - bytes else { raise Malformed }
        bytes += n
      }
    }
    output.push(file.part(offsets[i], bytes))
    seen += count
  }
  guard seen == total else { raise Malformed }
  total
}
