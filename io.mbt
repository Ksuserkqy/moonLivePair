///|
/// JS 只负责在本地读取样本。扩展名只用于选择容器解析器。
extern "js" fn files(dir : String) -> FixedArray[String] =
  #| (dir) => process.getBuiltinModule("fs").readdirSync(dir).filter(x=>/\.(JPE?G|HEIC|MOV)$/i.test(x)).sort()

///|
extern "js" fn read_bytes(path : String) -> Bytes =
  #| (path) => new Uint8Array(process.getBuiltinModule("fs").readFileSync(path))

///|
fn scan(dir : String) -> Array[Asset] {
  let folder = "fixtures/" + dir
  let result = []
  for name in files(folder) {
    let bytes = read_bytes(folder + "/" + name)
    let movie = name.to_upper().has_suffix(".MOV")
    let id = asset_id(name, bytes)
    result.push(Asset::{ name, movie, id, bytes, })
  }
  result
}
