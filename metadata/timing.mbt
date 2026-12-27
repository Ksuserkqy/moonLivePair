///|
/// Unlike byte offsets, time values can exceed signed 32 bits. A supported
/// track has at most 2^20 samples, each with at most 2^32 - 1 ticks.
fn ticks(
  data : Span,
  offset : Int32,
  width : Int32,
) -> Int64 raise MetadataError {
  let mut value = 0L
  for _, byte in data.bytes(offset, width) {
    guard value < 1L << 44 else { raise Unsupported }
    value = value * 256L + byte.to_int().to_int64()
  }
  value
}

///|
/// FullBox version 1 widens the creation/modification and duration fields.
/// Both movie and media headers need a usable time scale. Their durations
/// need not match because edits may trim a track on the movie timeline.
fn clock_duration(
  fields : Array[Box],
  movie~ : Bool,
) -> Int64 raise MetadataError {
  let kind = if movie { b"mvhd" } else { b"mdhd" }
  guard optional_box(fields, kind) is Some(header) else { raise Malformed }
  let version = header.num(0, 1)
  guard version <= 1 && header.num(1, 3) == 0 else { raise Unsupported }
  let length = if movie { 100 } else { 24 }
  guard header.length == length + version * 12 else { raise Malformed }
  let scale = 12 + version * 8
  guard ticks(header, scale, 4) > 0 else { raise Malformed }
  let duration = ticks(header, scale + 4, 4 + version * 4)
  guard duration > 0 else { raise Malformed }
  guard version != 0 || duration != 0xffffffffL else { raise Unsupported }
  duration
}

///|
/// Compare the unedited media timeline, in integer ticks. A single zero
/// delta can be valid. The total must cover the declared media duration.
fn check_timing(
  timing : Span,
  samples : Int32,
  duration : Int64,
) -> Unit raise MetadataError {
  let mut left = samples
  let mut elapsed = 0L
  for i in 0..<(timing.length / 8) {
    let count = timing.num(i * 8, 4)
    guard count > 0 && count <= left else { raise Malformed }
    left -= count
    elapsed += count.to_int64() * ticks(timing, i * 8 + 4, 4)
  }
  guard left == 0 && elapsed == duration else { raise Malformed }
}
