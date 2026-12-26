///|
fn identify_files(
  items : FixedArray[Input],
  offset : Int32,
  total : Int32,
) -> Array[@audit.File] {
  let result = []
  let mut next_tick = 0.0
  for i, item in items {
    let reader = item.reader()
    let file = @audit.identify(i, item.label(), item.size(), (at, len) => {
      reader.read(at, len)[:]
    })
    result.push(file)
    let now = clock_ms()
    if now >= next_tick && offset + i + 1 < total {
      progress(offset + i + 1, total)
      next_tick = now + 100.0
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
  let a = identify_files(original, 0, total)
  let b = identify_files(backup, original.length(), total)
  progress(total, total)
  let mut next_tick = 0.0
  let mut shown_blocks = false
  @audit.verify(
    a,
    b,
    (source, copy) => {
      let x = original[source.index].reader()
      let y = backup[copy.index].reader()
      @audit.compare_ranges(
        source.size,
        (at, n) => {
          // All earlier chunks matched. The current chunk has not yet
          // been read, so never count it before comparison succeeds.
          let now = clock_ms()
          if now >= next_tick || (!shown_blocks && at >= 1048576) {
            comparing(source.index + 1, copy.index + 1, at, source.size)
            next_tick = now + 100.0
            if at >= 1048576 {
              shown_blocks = true
            }
          }
          x.read(at, n)[:]
        },
        (at, n) => y.read(at, n)[:],
      )
    },
    redact=!names,
  )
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
    skipped => {
      guard current is Some(audit) else { return "" }
      @report.checklist_text(audit, skipped_files=skipped)
    },
  )
}
