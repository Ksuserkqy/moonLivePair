///|
fn uint(buf : Bytes, at : Int32, n : Int32) -> Int32 {
  let mut v = 0
  for i in 0..<n {
    v = v * 256 + buf[at + i].to_int()
  }
  v
}

///|
/// 只处理样例中大端序的 Apple MakerNote。偏移相对于 Apple 标记。
fn jpeg_id(b : Bytes) -> Bytes? {
  guard b.find(b"Apple iOS\x00\x00\x01MM") is Some(base) else { return None }
  guard base + 16 <= b.length() else { return None }
  for i in 0..<uint(b, base + 14, 2) {
    let entry = base + 16 + 12 * i
    guard entry + 12 <= b.length() else { return None }
    if uint(b, entry, 2) == 17 &&
      uint(b, entry + 2, 2) == 2 &&
      uint(b, entry + 4, 4) == 37 {
      let offset = uint(b, entry + 8, 4)
      guard offset >= 0 && offset <= b.length() - base - 36 else { return None }
      return Some(b[base + offset:base + offset + 36].to_owned())
    }
  }
  None
}

///|
/// 按 mdta 的键序号在 ilst 里找值，仅支持所附 MOV 的常规短 box。
fn mov_id(b : Bytes) -> Bytes? {
  guard b.find(b"keys") is Some(keys) else { return None }
  guard keys + 12 <= b.length() else { return None }
  let mut p = keys + 12
  let mut idx = 0
  for i in 0..<uint(b, keys + 8, 4) {
    guard p + 8 <= b.length() else { return None }
    let n = uint(b, p, 4)
    guard n >= 8 && n <= b.length() - p else { return None }
    if b[p + 4:p + n].equal_to_bytes(
        b"mdtacom.apple.quicktime.content.identifier",
      ) {
      idx = i + 1
    }
    p += n
  }
  guard idx > 0 && p + 8 <= b.length() && b[p + 4:p + 8].equal_to_bytes(b"ilst") else {
    return None
  }
  let length = uint(b, p, 4)
  guard length >= 8 && length <= b.length() - p else { return None }
  let end = p + length
  p += 8
  while p + 8 <= end {
    let n = uint(b, p, 4)
    guard n >= 8 && n <= end - p else { return None }
    if uint(b, p + 4, 4) == idx &&
      n == 60 &&
      b[p + 12:p + 16].equal_to_bytes(b"data") {
      return Some(b[p + 24:p + 60].to_owned())
    }
    p += n
  }
  None
}

///|
struct Asset {
  name : String
  movie : Bool
  id : Bytes?
  bytes : Bytes
}

///|
fn status(a : Asset, dest : Array[Asset]) -> String {
  if a.id is None {
    return "标识未知"
  }
  let matches = dest.filter(x => x.movie == a.movie && x.id == a.id)
  if matches.is_empty() {
    return "未找到对应文件"
  }
  if matches.any(x => x.bytes == a.bytes) {
    return "原件存在"
  }
  "标识相同但内容已变"
}

///|
fn count_preserved(src : Array[Asset], dst : Array[Asset]) -> Int32 {
  let mut total = 0
  for s in src {
    if s.movie || s.id is None {
      continue
    }
    let videos = src.filter(x => x.movie && x.id == s.id)
    let pics = src.filter(x => !x.movie && x.id == s.id)
    if videos.length() == 1 &&
      pics.length() == 1 &&
      status(s, dst) == "原件存在" &&
      status(videos[0], dst) == "原件存在" {
      total += 1
    }
  }
  total
}
