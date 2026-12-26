///|
/// Extensions select a parser, never a match. Unreadable metadata must
/// remain unknown, including when two files have identical filenames.
fn asset_id(name : String, bytes : Bytes) -> String? {
  let name = name.to_lower()
  let format = if name.has_suffix(".mov") {
    @metadata.Mov
  } else if name.has_suffix(".heic") {
    @metadata.Heic
  } else {
    @metadata.Jpeg
  }
  Some(@metadata.parse(format, bytes)) catch {
    _ => None
  }
}

///|
struct Asset {
  name : String
  movie : Bool
  id : String?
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
