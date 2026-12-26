# 一分钟复现 LivePair

只需一份离线 HTML 就能体验前三步。若要亲自选择目录，再准备仓库里的 [original](../fixtures/original/) 和 [backup](../fixtures/backup/) 两个合成文件夹。

从 [main 成功运行的 Actions](https://github.com/Ksuserkqy/moonLivePair/actions/workflows/verify.yml?query=branch%3Amain) 下载 `LivePair-offline` 并解压，或在已安装 MoonBit 与 Node.js 24 的仓库根目录运行 `node scripts/build-web.mjs`。用桌面 Chrome 打开 `LivePair.html`，可以断网。

| 时间 | 操作 | 可核对的结果 |
| --- | --- | --- |
| 0–20 秒 | 按顺序看三组明细 | B6 改名后仍与 O2 一致。B3 虽叫 IMG_002.JPG，却属于第 1 组。B5 的标识没变，视频字节已不同 |
| 20–30 秒 | 看默认风险，清空选择后只勾 B1 | 全选原件会失去 IMG_002.JPG 和 IMG_003.MOV。仅排除 B1 时，还有 B3 保留相同原图 |
| 30–40 秒 | 再勾 B3，然后点击“拆分第 1 组” | 排除两份备份图后，备份完整组由 1 降到 0。换成排除 O1 和 B6 后，图和视频各留在一端 |
| 40–60 秒 | 切换到“本地目录”，分别选择两个合成目录，开始核验并全选原件 | 默认只见本轮编号。导出 JSON，检查 `preview.lost_roles` 是 `["O3","O6"]` |

**结论**　数量相同、名字相同、标识相同都可能掩盖丢失。先保留原件，补齐第 2 组的原图和第 3 组的原视频，另行核实重复候选、设备独立性和实际播放。工具不会执行清理。

## 从终端独立验证

```sh
moon run .
moon run . -- --preview originals
moon run . -- --json --preview O1,B6
moon run examples/memory --target wasm-gc
bash scripts/check.sh
```

第三条命令会得到空的 `lost_roles` 和 `split_groups=[1]`。两种预演都应得到 `decision=block`，原因不同。第四条使用嵌入内存的 HEIC、JPG 和 MOV，独立于目录读取器。

## 如何判断实现是否可靠

| 问题 | 可以检查的代码和证据 |
| --- | --- |
| 怎样避免把视频载荷中的字符串当作标识？ | [解析器](../metadata/README.md)只在指定容器布局中取值。[截断与错位测试](../pairing_wbtest.mbt)逐一拒绝五份样例的截断前缀 |
| 两边字节一样，但图块缺失时能看出来吗？ | [跨后端测试](../examples/memory/main_wbtest.mbt)使用 12 块网格 HEIC。任一必要图块的引用或存放范围无效时，整组不计为完整 |
| 只有 MOV 的配对字段正确，视频索引却已损坏呢？ | [采样表检查](../metadata/chunks.mbt)核对采样总数、视频块范围及本地引用。指向文件外的块、区间重叠和外部数据引用都会触发复核 |
| 为什么第 1 组完整还要复核？ | [核验核心](../audit/pairing.mbt)分别记录原件覆盖和候选歧义。原始端角色重复时不任选一份。备份端一对多时保留每份证据 |
| 会不会只比较开头？ | [分块实测](benchmarks.md)将两段同长视频的差异放在最后一字节。验证程序还会检查读取量 |
| 两端报告能否对得上？ | [浏览器测试](../test/browser.cjs)在断网 Chromium 导出 JSON，与 CLI 比对配对证据和预演结果。浏览器无法确认文件身份，顶层始终提示复核 |
| 哪部分可以复用？ | [MoonBit 调用示例](../audit/README.mbt.md)在 JS、Wasm GC 和 Native 测试。文件系统与浏览器只需提供读取器 |

公开样例均为合成数据。macOS [系统框架测试](../metadata/README.md#与-apple-框架交叉核对)验证了特定布局的字段读取，尚未验证真实设备的导出覆盖率或实况回放。若要生成同一顺序的字幕视频，见[录制说明](offline.md#生成一分钟演示视频)。
