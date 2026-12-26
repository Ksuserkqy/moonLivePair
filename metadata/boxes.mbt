///|
priv struct Box {
  kind : Bytes
  body : Span
}

///|
/// A box cannot escape its parent. Size zero means end of file only at
/// the top level. Keep a hard limit on the number of children per table.
fn boxes(parent : Span, top~ : Bool = false) -> Array[Box] raise MetadataError {
  let mut rest = parent
  let out = []
  while rest.length > 0 {
    guard out.length() < 4096 else { raise Unsupported }
    let kind = rest.bytes(4, 4).to_owned()
    let (n, header) = match rest.num(0, 4) {
      0 if top => (rest.length, 8)
      1 => (rest.num(8, 8), 16)
      size => (size, 8)
    }
    guard n >= header else { raise Malformed }
    out.push({ kind, body: rest.part(header, n - header), })
    rest = rest.tail(n)
  }
  out
}

///|
fn optional_box(
  children : Array[Box],
  name : Bytes,
) -> Span? raise MetadataError {
  let mut found = None
  for child in children {
    if child.kind == name {
      guard found is None else { raise Ambiguous }
      found = Some(child.body)
    }
  }
  found
}

///|
fn required_box(
  children : Array[Box],
  name : Bytes,
) -> Span raise MetadataError {
  guard optional_box(children, name) is Some(body) else {
    raise MissingIdentifier
  }
  body
}

///|
fn container(file : Span, movie : Bool) -> Array[Box] raise MetadataError {
  let root = boxes(file, top=true)
  let ftyp = required_box(root, b"ftyp")
  guard ftyp.length >= 8 && ftyp.length % 4 == 0 else { raise Malformed }
  let brand = ftyp.bytes(0, 4)
  if movie {
    guard brand == b"qt  " else { raise Unsupported }
  } else {
    guard brand == b"heic" || brand == b"heix" else { raise Unsupported }
  }
  guard root.any(x => x.kind == b"mdat" && x.body.length > 0) else {
    raise Malformed
  }
  root
}
