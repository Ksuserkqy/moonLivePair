///|
/// JS 只负责在本地读取样本。目录中仅使用 JPG 与 MOV。
extern "js" fn files(dir : String) -> FixedArray[String] =
  #| (dir) => process.getBuiltinModule("fs").readdirSync(dir).filter(x=>/\.(JPG|MOV)$/.test(x)).sort()

///|
extern "js" fn read_bytes(path : String) -> Bytes =
  #| (path) => new Uint8Array(process.getBuiltinModule("fs").readFileSync(path))

///|
fn scan(dir : String) -> Array[Asset] {
  let folder = "fixtures/" + dir
  let result = []
  for name in files(folder) {
    let bytes = read_bytes(folder + "/" + name)
    let movie = name.has_suffix(".MOV")
    let id = if movie { mov_id(bytes) } else { jpeg_id(bytes) }
    result.push(Asset::{ name, movie, id, bytes, })
  }
  result
}
