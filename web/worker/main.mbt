///|
fn identify_files(
  items : FixedArray[Input],
  names : Bool,
  prefix : String,
  offset : Int32,
  total : Int32,
) -> Array[@audit.File] {
  let result = []
  for i, item in items {
    let reader = item.reader()
    let file = @audit.identify(i, item.label(), item.size(), (at, len) => {
      reader.read(at, len)[:]
    })
    let name = if names { file.name } else { "\{prefix}\{i+1}" }
    result.push({ ..file, name, })
    if i % 16 == 0 {
      progress(offset + i + 1, total)
    }
  }
  result
}

///|
/// Thin host adapter. No matching or risk rules are duplicated in the UI.
fn scan(
  original : FixedArray[Input],
  backup : FixedArray[Input],
  names : Bool,
) -> @audit.Report {
  let total = original.length() + backup.length()
  let a = identify_files(original, names, "O", 0, total)
  let b = identify_files(backup, names, "B", original.length(), total)
  progress(total, total)
  @audit.verify(a, b, (source, copy) => {
    let x = original[source.index].reader()
    let y = backup[copy.index].reader()
    @audit.compare_ranges(source.size, (at, n) => x.read(at, n)[:], (at, n) => {
      y.read(at, n)[:]
    })
  })
}

///|
fn main {
  let mut current = None
  listen(
    (original, backup, names) => {
      let report = scan(original, backup, names)
      current = Some(report)
      Json::Json(report).stringify()
    },
    tokens => {
      guard current is Some(report) else { return "null" }
      guard @audit.preview(report, Array::from_fixed_array(tokens))
        is Some(impact) else {
        return "null"
      }
      Json::Json(impact).stringify()
    },
  )
}
