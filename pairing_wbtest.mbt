///|
test "three source pairs, one preserved" {
  let a = scan("original")
  let b = scan("backup")
  assert_eq(count_preserved(a, a), 3)
  assert_eq(count_preserved(a, b), 1)
  assert_eq(status(a[2], b), "未找到对应文件")
  assert_eq(status(a[5], b), "标识相同但内容已变")
}

///|
test "ignore absent metadata" {
  assert_true(jpeg_id(b"Apple iOS") is None)
  assert_true(mov_id(b"keys") is None)
}

///|
test "renaming is harmless but matching filenames do not prove identity" {
  let a = scan("original")
  let b = scan("backup")
  let first = a[1]
  assert_true(b.any(x => x.name == first.name && x.id != first.id))
  assert_true(
    b.any(x => {
      x.name != first.name && x.id == first.id && x.bytes == first.bytes
    }),
  )
}
