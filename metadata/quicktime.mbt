///|
/// QuickTime permits moov/meta and moov/udta/meta. A second metadata
/// container would make the choice ambiguous, even if one is readable.
fn mov(file : Span) -> String raise MetadataError {
  let root = container(file, true)
  let movie = boxes(required_box(root, b"moov"))
  // Validate the local video ranges before accepting a movie-level ID.
  // Fragmented movies require another index and are outside this subset.
  guard !root.any(box => box.kind == b"moof") &&
    !movie.any(box => box.kind == b"mvex") else {
    raise Unsupported
  }
  ignore(clock_duration(movie, movie=true))
  let chunks = []
  let mut samples = 0
  for child in movie {
    if child.kind == b"trak" {
      let track = boxes(child.body)
      let media = boxes(required_box(track, b"mdia"))
      if required_box(media, b"hdlr").bytes(8, 4) == b"vide" {
        samples += video_chunks(
          file,
          required_box(media, b"minf"),
          chunks,
          samples,
          clock_duration(media, movie=false),
        )
      }
    }
  }
  guard !chunks.is_empty() else { raise Malformed }
  check_media(root, chunks)
  let direct = optional_box(movie, b"meta")
  let nested = match optional_box(movie, b"udta") {
    Some(user) => optional_box(boxes(user), b"meta")
    None => None
  }
  let meta = match (direct, nested) {
    (Some(m), None) | (None, Some(m)) => m
    (None, None) => raise MissingIdentifier
    _ => raise Ambiguous
  }
  // ISO FullBox has version/flags, classic QuickTime starts with a child.
  let fields = boxes(if meta.num(0, 4) == 0 { meta.tail(4) } else { meta })
  guard required_box(fields, b"hdlr").bytes(8, 4) == b"mdta" else {
    raise Unsupported
  }
  let keys = required_box(fields, b"keys")
  guard keys.num(0, 4) == 0 else { raise Unsupported }
  let entries = boxes(keys.tail(8))
  guard entries.length() == keys.num(4, 4) else { raise Malformed }
  let key : Bytes = b"com.apple.quicktime.content.identifier"
  let mut index = 0
  for i, item in entries {
    if item.kind == b"mdta" &&
      item.body.length == key.length() &&
      item.body.bytes(0, key.length()).equal_to_bytes(key) {
      guard index == 0 else { raise Ambiguous }
      index = i + 1
    }
  }
  guard index > 0 else { raise MissingIdentifier }
  let item = required_box(
    boxes(required_box(fields, b"ilst")),
    Bytes::makei(4, i => (index >> ((3 - i) * 8)).to_byte()),
  )
  let data = required_box(boxes(item), b"data")
  guard data.num(0, 4) == 1 else { raise Unsupported }
  uuid(data.tail(8))
}
