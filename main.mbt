///|
fn main {
  let a = scan("original")
  let b = scan("backup")
  for s in a {
    println("\{s.name}  \{status(s,b)}")
  }
  println(
    "两端分别有 \{a.length()} 和 \{b.length()} 个文件。完整保留原件的组合有 \{count_preserved(a,b)} 组。",
  )
}
