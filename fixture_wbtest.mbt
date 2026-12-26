///|
extern "js" fn read_bytes(path : String) -> Bytes =
  #| (path) => new Uint8Array(process.getBuiltinModule("fs").readFileSync(path))

///|
/// In-memory adapter for fixture tests only.
struct Asset {
  file : @audit.File
  bytes : Bytes
}

///|
fn asset(index : Int32, name : String, bytes : Bytes) -> Asset {
  let file = @audit.identify(index, name, bytes.length(), (at, n) => {
    bytes[at:at + n]
  })
  { file, bytes, }
}

///|
fn verify(original : Array[Asset], backup : Array[Asset]) -> @audit.Report {
  @audit.verify(original.map(x => x.file), backup.map(x => x.file), (a, b) => {
    let left = original[a.index].bytes
    let right = backup[b.index].bytes
    @audit.compare_ranges(a.size, (at, n) => left[at:at + n], (at, n) => {
      right[at:at + n]
    })
  })
}
