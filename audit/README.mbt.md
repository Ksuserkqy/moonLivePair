# 在 MoonBit 中核验一组备份

包 `Ksuserkqy/livepair/audit` 可以直接核验内存里的字节，也可以接入分块读取器。它不访问文件系统。仓库中的[内存示例](https://github.com/Ksuserkqy/moonLivePair/blob/main/examples/memory/main.mbt)在三个后端运行同一份代码。

```sh
moon run examples/memory --target wasm-gc
moon run examples/memory --target js
moon run examples/memory --target native
```

示例在构建时嵌入四个合成文件。运行时只访问内存。去掉文件名和排序线索后，一对 HEIC 和 MOV 仍能在备份中找到。把备份图换成同标识的 JPEG 后，这组就不再完整。预演排除原图与备份视频时，图和视频各留在一端。

```text
Renamed copies: 1 complete
Same ID, different still: 0 complete
12-tile HEIC: 1 complete
Exclude O1 and B1: block, 1 split
```

## 直接核验字节

将两个按输入顺序排列的 `Array[(String, Bytes)]` 传给 `verify_bytes`。每一项包含相对文件名和完整内容。默认用 O、B 编号隐藏名称，输出不会包含配对标识。只有在需要显示唯一且可公开的相对名称时才传入 `redact=false`。

```mbt check
///|
test "the same truncated movie on both sides still needs review" {
  let input = [("clip.mov", b"\x00\x00\x00\x14ftypqt  ")]
  let result = @audit.verify_bytes(input, input)
  assert_eq(result.complete_byte_identical_pairs, 0)
  assert_eq(result.unpaired_originals, ["O1"])
  assert_true(result.review)
  let plan = @audit.preview(result, ["O1"]).unwrap()
  assert_eq(plan.decision, "block")
}
```

该接口适合已经读入内存的媒体。若输入来自同一个底层文件，单凭两个字节缓冲区无法识别硬链接。大文件和要求检查文件身份的宿主请使用下方接口。

## 接入自己的读取器

在同一模块的新包 `moon.pkg` 中导入 `"Ksuserkqy/livepair/audit"`。下面的代码块也由 `moon test audit` 执行。

1. 对每一端的文件顺序调用 `identify`。序号用来找回对应的读取器，文件名只选择解析器。报告前可换成匿名标签。同一端内标签应唯一。

```mbt check
///|
test "unreadable data does not create a candidate" {
  let item = @audit.identify(0, "sample.mov", 4096, (_, _) => b""[:])
  assert_true(item.id is Err(@audit.Unreadable))
  let report = @audit.verify([item], [item], (_, _) => @audit.Identical)
  assert_true(report.review)
  assert_eq(report.files[0].id_role_candidates, [])
}
```

2. 把两组 `File` 传给 `verify`。仅当标识、角色和长度相同且原件角色唯一时，包才会调用比较回调。若宿主检测到同一个底层文件，返回 `Shared`。否则用 `compare_ranges` 比较，回调返回对应偏移的完整区间。读取或快照检查失败时应返回 `ReadFailed`。

```mbt check
///|
test "read the whole candidate or report a failure" {
  let left = b"abc"
  let read = (at : Int32, len : Int32) => left[at:at + len]
  assert_true(@audit.compare_ranges(3, read, read) is @audit.Identical)
  assert_true(
    @audit.compare_ranges(3, read, (_, _) => b"abd"[:]) is @audit.Different,
  )
  assert_true(
    @audit.compare_ranges(3, read, (_, _) => b"ab"[:]) is @audit.ReadFailed,
  )
}
```

3. 使用 `verify` 原样返回的报告调用 `preview`。选择按输入顺序编号，`O1` 对应第一个原件，`B1` 对应第一个备份。空、重复或未知选择返回 `None`。预演复用证据，不会再次请求文件。新一轮扫描需要使用新的编号。

## 生成匿名清单

可以给 `verify` 传入 `redact=true`。请保留两端输入的相对路径，供核验包检查同路径冲突。比较回调收到的 `name` 和报告标签都会改为 O、B 编号，宿主仍可通过 `index` 读取对应字节。文件名不会参与配对或证明内容相同。

结果中的 `checklist.items` 来自当前扫描，`checklist.total_bytes` 是十进制字符串。清单和预演均不提供写入操作。详细约定见[报告说明](https://github.com/Ksuserkqy/moonLivePair/blob/main/docs/cli.md#只读补备份清单)。

## 成本与责任边界

给定 n 个原件与 m 个备份，按标识和角色分桶的期望时间与索引空间为 O(n + m)。每个备份最多进入一次比较。遇到重复原始角色时直接标为歧义。目录排序、元数据读取和比较字节数另计，多个候选可能重复读取同一原件。证据随候选数增长，比较过程每次只请求两块各不超过 256 KiB 的数据。

库无法判断调用者提供的数据源是否独立、是否在扫描中发生变化，或实况在照片应用中能否播放。宿主需单独说明这些限制。参见 [CLI 适配](https://github.com/Ksuserkqy/moonLivePair/blob/main/pairing.mbt)、[浏览器适配](https://github.com/Ksuserkqy/moonLivePair/blob/main/web/worker/main.mbt) 和 [公开接口](pkg.generated.mbti)。
