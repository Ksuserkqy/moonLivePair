///|
/// The caller selects a format. Each parser also checks the container itself.
#derive(Eq)
pub(all) enum Format {
  Jpeg
  Heic
  Mov
}

///|
/// A failure never yields a partial identifier. ReadError includes short reads.
pub suberror MetadataError {
  MissingIdentifier
  Malformed
  Unsupported
  Ambiguous
  ReadError
}

///|
/// Extract a canonical UUID from an in-memory file, without decoding media.
pub fn parse(format : Format, bytes : Bytes) -> String raise MetadataError {
  parse_ranges(format, bytes.length(), (offset, length) => {
    bytes[offset:offset + length]
  })
}

///|
/// Random access entry point. Return an empty view on I/O failure.
/// Large media payloads can be skipped. This is not a decoder or playback test.
pub fn parse_ranges(
  format : Format,
  size : Int32,
  read : (Int32, Int32) -> BytesView,
) -> String raise MetadataError {
  guard size >= 0 else { raise Unsupported }
  let file = Span::{ read, base: 0, length: size, }
  match format {
    Jpeg => jpeg(file)
    Heic => heic(file)
    Mov => mov(file)
  }
}

///|
/// Offsets are relative to the immediate parent, never the complete file.
/// Check via subtraction before adding any untrusted length to an offset.
priv struct Span {
  read : (Int32, Int32) -> BytesView
  base : Int32
  length : Int32
}

///|
fn Span::part(
  self : Span,
  at : Int32,
  size : Int32,
) -> Span raise MetadataError {
  guard at >= 0 && size >= 0 && at <= self.length - size else {
    raise Malformed
  }
  { ..self, base: self.base + at, length: size, }
}

///|
fn Span::tail(self : Span, at : Int32) -> Span raise MetadataError {
  guard at >= 0 && at <= self.length else { raise Malformed }
  self.part(at, self.length - at)
}

///|
fn Span::bytes(
  self : Span,
  at : Int32,
  size : Int32,
) -> BytesView raise MetadataError {
  let region = self.part(at, size)
  let bytes = (self.read)(region.base, size)
  guard bytes.length() == size else { raise ReadError }
  bytes
}

///|
/// Accept extended sizes only if representable as a nonnegative Int.
fn Span::num(
  self : Span,
  at : Int32,
  size : Int32,
  le~ : Bool = false,
) -> Int32 raise MetadataError {
  let b = self.bytes(at, size)
  let mut value = 0
  for i in 0..<size {
    guard value <= 0x007fffff else { raise Unsupported }
    value = value * 256 + b[if le { size - 1 - i } else { i }].to_int()
  }
  value
}

///|
fn uuid(field : Span) -> String raise MetadataError {
  guard field.length == 36 else { raise Malformed }
  let b = field.bytes(0, 36)
  for i, c in b {
    if i == 8 || i == 13 || i == 18 || i == 23 {
      guard c == 45 else { raise Malformed }
    } else {
      guard (c >= 48 && c <= 57) ||
        (c >= 65 && c <= 70) ||
        (c >= 97 && c <= 102) else {
        raise Malformed
      }
    }
  }
  let id = @utf8.decode_lossy(b).to_lower()
  guard id != "00000000-0000-0000-0000-000000000000" else {
    raise MissingIdentifier
  }
  id
}
