# LivePair 核验报告、预演与补备份清单

从 [audit 核验包](../audit/README.mbt.md) 的报告生成中文核验结果、预演与补备份清单。该包只处理内存中的证据，不访问文件、终端或浏览器。将 `Ksuserkqy/livepair/audit` 和 `Ksuserkqy/livepair/report` 一起加入调用包的导入列表。

## 逐行处理核验结果

`write_audit` 和 `write_impact` 每次向回调传入一行，不附加换行符。传入 `println` 即可直接输出。也可以把回调接到自己的用户界面或测试断言上，无需拼接整份报告。

```mbt check
///|
test "keep unverified inputs in an anonymous preview" {
  let files = [("private/clip.mov", b"bad")]
  let scan = @audit.verify_bytes(files, files)
  let impact = @audit.preview(scan, ["O1"]).unwrap()
  let lines = []
  @report.write_audit(scan, line => lines.push(line))
  @report.write_impact(impact, line => lines.push(line))
  let text = lines.join("\n")
  assert_true(text.contains("O1"))
  assert_true(text.contains("阻止清理"))
  assert_false(text.contains("private"))
}
```

## 获取清单正文

```mbt check
///|
test "an estimate of zero still lists unpaired originals" {
  let file = @audit.identify(0, "local.jpg", 3, (at, n) => b"bad"[at:at + n])
  let scan = @audit.verify([file], [], (_, _) => @audit.ReadFailed, redact=true)
  let text = @report.checklist_text(scan, skipped_files=1)
  assert_true(text.contains("未成对  O1"))
  assert_true(text.contains("原始内容共 0 字节"))
  assert_false(text.contains("local.jpg"))
}
```

## 输出约定

- 传入核验包原样返回的报告。清单会保留其中的标签。需要匿名输出时，请在核验阶段设置 `redact=true`。
- `skipped_files` 由宿主提供，仅写入未核验数量。符号链接、文件独立性、模拟状态等宿主信息可另行附加。
- 未成对原件、读取失败和仅备份端线索另行列出。备份字节估算只使用 `report.checklist.total_bytes`。
- `printable` 把文件名中的换行、控制符和文字方向控制符转成可见文本。请用 JSON 取得原始报告字段，不要从展示文本反推文件路径。

命令行调用见 [main.mbt](https://github.com/Ksuserkqy/moonLivePair/blob/main/main.mbt)，离线端调用见 [Worker](https://github.com/Ksuserkqy/moonLivePair/blob/main/web/worker/main.mbt)。网页仅在打开清单时请求正文。导出使用 Worker 中的本次报告，无法读取页面临时显示的路径。
