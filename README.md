# LivePair

[![Verify](https://github.com/Ksuserkqy/moonLivePair/actions/workflows/verify.yml/badge.svg)](https://github.com/Ksuserkqy/moonLivePair/actions/workflows/verify.yml)

[English](README.en.md) · [一分钟复现](https://github.com/Ksuserkqy/moonLivePair/blob/main/docs/demo.md) · [v0.3.1 验收指南](https://github.com/Ksuserkqy/moonLivePair/blob/v0.3.1/docs/verification.md) · [Mooncakes](https://mooncakes.io/docs/Ksuserkqy/livepair) · [更新记录](https://github.com/Ksuserkqy/moonLivePair/blob/main/CHANGELOG.md) · [参与改进](https://github.com/Ksuserkqy/moonLivePair/blob/main/CONTRIBUTING.md)

**两边各有 6 个文件，为什么 3 组实况里只有 1 组保留了原始字节？**

实况照片的静态图和短视频在导出后可能分开保存。LivePair 用 MoonBit 在本地逐组核对原始字节，还能预演一次清理会让哪些照片或视频失去最后一份已确认的副本。

**全程本地只读。核验通过仅表示找到了相同字节，不能证明实况能播放，也不能据此删除原件。**

## 先看三组样例

下载 [LivePair.html](https://github.com/Ksuserkqy/moonLivePair/releases/latest/download/LivePair.html)，用桌面 Chrome 直接打开。三组样例已内置，可以断网使用。也可以先看[一分钟演示](https://github.com/Ksuserkqy/moonLivePair/releases/latest/download/LivePair-demo.mp4)。

要练习选择目录，请从[最新发布页](https://github.com/Ksuserkqy/moonLivePair/releases/latest)下载 `LivePair-v*.zip` 并完整解压。包内有同一份网页、两套合成目录、演示视频和预编译的命令行工具。安装 Node.js 24 后，在解压出的 `LivePair` 目录运行 `node livepair.js --checklist` 即可查看补备份清单。

也可以在本地运行 `node scripts/build-kit.mjs` 生成带合成目录的演示包，或用 `node scripts/build-web.mjs` 只生成单文件。需要 MoonBit 和 Node.js 24。

打开后先观察移除全部原件的风险，再点击“拆分第 1 组”。打开“补备份清单”并点击“模拟补齐并复核”，观察完整备份如何从 1 组增至 3 组。最后切换到“本地目录”核验自己的导出文件。见[离线演示说明](https://github.com/Ksuserkqy/moonLivePair/blob/main/docs/offline.md)。

![三组合成实况照片的字节核验与只读清理预演](https://raw.githubusercontent.com/Ksuserkqy/moonLivePair/main/docs/offline-demo.png)

## 在 MoonBit 项目中使用

通过 [Mooncakes](https://mooncakes.io/docs/Ksuserkqy/livepair) 安装 `Ksuserkqy/livepair`。库支持 JS、Wasm GC 和 Native，只依赖 MoonBit Core。已有项目可直接运行 `moon add Ksuserkqy/livepair@0.3.1`。从空目录试用时，先[安装 MoonBit](https://www.moonbitlang.com/download/)，再创建一个示例模块。

```sh
mkdir livepair-example
cd livepair-example
printf '%s\n' 'name = "demo/backup_check"' 'version = "0.1.0"' > moon.mod
moon add Ksuserkqy/livepair@0.3.1
```

创建 `moon.pkg`。

```moonbit
import {
  "Ksuserkqy/livepair/audit",
  "Ksuserkqy/livepair/report",
}

pkgtype(kind: "executable")
```

创建 `main.mbt`。下面故意给两端相同的截断视频，检查它能否被误判为完整备份。

```moonbit
///|
fn main {
  let files = [("clip.mov", b"bad")]
  let scan = @audit.verify_bytes(files, files)
  println("完整组数 \{scan.complete_byte_identical_pairs}")
  println(@report.describe(scan.files[0].status))
  let plan = @audit.preview(scan, ["O1"]).unwrap()
  println(plan.decision)
}
```

运行 `moon run . --target wasm-gc`，预期输出如下。

```text
完整组数 0
元数据结构异常
block
```

把两组 `(相对文件名, Bytes)` 分别传给 `verify_bytes` 即可核对已有的内存文件。默认隐藏名称。处理大文件或硬链接时，请参考[分块读取和文件身份检查](audit/README.mbt.md)。[元数据包](metadata/README.md)可单独解析标识。[报告包](report/README.mbt.md)可生成只读清单，或用 `@report.write_audit(scan, println)` 和 `@report.write_impact(plan, println)` 逐行输出核验和预演结果。

## 从源码运行

网页、命令行、合成样例和完整测试随 GitHub 仓库提供。安装 [MoonBit 稳定工具链](https://www.moonbitlang.com/download/) 和 Node.js 24.x（至少 24.4.0）。**要求 `moonc` ≥ `1.0.0-rc3`**。请在下方版本输出中查看 `moonc` 这一行。版本过低时运行 `moon upgrade` 再检查。默认使用 JavaScript 后端。

```sh
git clone https://github.com/Ksuserkqy/moonLivePair.git
cd moonLivePair
moon version --all --no-path
moon run .
moon test
moon run examples/memory --target wasm-gc
```

[原始目录](https://github.com/Ksuserkqy/moonLivePair/tree/main/fixtures/original/)和[备份目录](https://github.com/Ksuserkqy/moonLivePair/tree/main/fixtures/backup/)各有 3 张 JPG 和 3 个 MOV。实际只有 **1 组**完整保留了原件。

| 原始组 | 备份中的情况 | 核验结果 |
| --- | --- | --- |
| IMG_001 | 视频改名为 renamed.MOV，两个原始文件均可找到，图片有两份 | 字节完整，需复核 |
| IMG_002 | 同名 JPG 被另一张照片替代 | 缺少原图 |
| IMG_003 | 视频转码后仍带有原标识 | 内容已变 |

[预期结果](https://github.com/Ksuserkqy/moonLivePair/blob/main/fixtures/expected.json)逐项列出同标识候选和完全相同的副本。

## 核验自己的两个目录

```sh
moon run . -- --help
moon run . -- private/original private/backup
moon run . -- --json --strict private/original private/backup
```

把示例路径换成实际目录。程序递归读取文件，要求两端目录可读且互不包含。建议先在两个单独导出的测试目录中试用。个人样本只放在 Git 已忽略的 `private/` 或仓库外。

- 默认隐藏真实目录名、文件名和配对标识。原件以 O 编号，备份以 B 编号。加 `--show-names` 可在本机查看相对路径，请勿公开这份报告。
- `--json` 输出[机器可读报告](https://github.com/Ksuserkqy/moonLivePair/blob/main/docs/cli.md)。`--strict` 让待复核结果返回退出码 1。输入无效或目录在核验时发生变化则返回 2，放弃整份报告。
- 目录内的符号链接、其他格式和特殊文件只计数，不参与配对。指向原件的硬链接不算独立副本。单个文件上限为 2,147,483,647 字节。

## 哪些原件要补存

在离线页点击“补备份清单”。点击组号回到原件，点击同路径备份编号可查看冲突文件属于哪组。本地目录默认隐藏名称。在清单里选择“临时显示相对路径”即可找到文件，关闭清单后恢复隐藏，导出的 TXT 和 JSON 仍只包含编号。

```sh
moon run . -- --checklist
moon run . -- --checklist private/original private/backup
```

样例中要补存第 2 组原图 O3 和第 3 组视频 O6，共 9,240 字节。**请勿直接覆盖同路径文件**。B3 是第 1 组的静态图副本，B5 是转码视频。建议把原件另存到独立位置，保留现有版本并重新核验。

清单只计算已唯一配对且缺少原始字节副本的文件。读取失败需先重试，未成对原件另行复核。清单根据当前扫描生成，不随清理预演改变。工具不会执行复制。

## 预演一次清理

```sh
moon run . -- --preview originals
moon run . -- --preview O1,B6
```

第一条假设移除全部已扫描原件。演示中的 `IMG_002.JPG` 和 `IMG_003.MOV` 将失去最后一份已确认的原始字节。第二条模拟分别移除一张原图和一个备份视频。此时第 1 组的图和视频都还在，却分散在两个目录里，任一端都无法单独凑齐这一组。

`O` 和 `B` 编号仅对应本次排序结果。预演只输出报告，没有执行清理的选项。即使没有发现损失，也应保留原件，人工复核。

## 配对方法

[Apple 的配对说明](https://developer.apple.com/documentation/avfoundation/avcapturephotosettings/livephotomoviemetadata)介绍了静态图与视频共享的内容标识。程序分别读取 JPEG / HEIC 的 Apple MakerNote 和 MOV 的 QuickTime 元数据，用标识和文件角色查找候选，再逐字节核对内容。原始目录中同一标识只有一图一视频、且两者都有相同副本时，才计作一组完整备份。

“字节完整”和“需复核”是两个独立判断。第 1 组的静态图有两份完全相同的副本，仍需核对一对多关系。原件缺失一侧或同一角色重复时，整组不会计入完整数。无标识文件逐个列出，不会相互配对。

即使所有已配对的组都保留了原始字节，也要查看**未成对原件**。例如另一张静态图在备份中有完全相同的副本，却没有对应视频。它会单独列入 `unpaired_originals`，在页面顶部可以直接筛选。

如果原始端只剩静态图，备份中却有同标识的视频，页面和 CLI 会在该组列出**找回线索**。同一角色有多份原件时也会列出对应备份。缺少唯一的原件作参照，这些文件不能计入完整备份，预演排除其中任何一份都会提示保留。

原始端整组都找不到时，页面和 CLI 会单列[仅备份端线索](https://github.com/Ksuserkqy/moonLivePair/blob/main/docs/cli.md#仅备份端线索)。例如备份里有同标识的两张图和一段视频，点击线索编号 L1 即可一起查看三份文件。请保留所有版本。线索不会增加完整组数，也不计入补存量。

- [audit/pairing.mbt](audit/pairing.mbt) 建立按标识和角色划分的索引，区分候选、字节相同、字节变化和读取失败。大小相等的文件以 256 KiB 为一块对比，直至发现差异或完成最后一块。
- [pairing.mbt](https://github.com/Ksuserkqy/moonLivePair/blob/main/pairing.mbt) 将本地目录接入核验包，按需打开候选文件。
- [io.mbt](https://github.com/Ksuserkqy/moonLivePair/blob/main/io.mbt) 通过 Node.js 读取文件区间并检查目录快照，[main.mbt](https://github.com/Ksuserkqy/moonLivePair/blob/main/main.mbt) 输出逐文件结果。[report](report/README.mbt.md) 为 CLI 和离线页生成同一份清单正文。
- [pairing_wbtest.mbt](https://github.com/Ksuserkqy/moonLivePair/blob/main/pairing_wbtest.mbt) 验证改名、同名冲突、缺失标识与转码情况。

## 支持范围

扩展名不区分大小写。程序不会上传、改写或删除照片。合成样例没有完整的实况播放信息。

| 扩展名 | 元数据入口 |
| --- | --- |
| JPG、JPEG | JPEG APP1 Exif → TIFF IFD0 → Exif IFD → Apple MakerNote 17。另核对帧头与首个扫描头的分量及采样参数 |
| HEIC | heic / heix 主品牌 → 主图关联的 Exif 项 → TIFF → 同一 MakerNote。核对图像尺寸与 HEVC 配置关联。网格主图另查每块引用、存放范围及能否覆盖画面 |
| MOV | QuickTime qt 主品牌 → moov 下的 meta 或 udta/meta → mdta keys、ilst 和 data。另核对时间基准、采样总时长和视频块范围 |

只接受规范 UUID。标识缺失、冲突、读取失败或超出支持范围时均需人工复核。[独立 MoonBit 解析包](metadata/README.md) 记录了布局限制和参考来源。合成 HEIC 和 MOV 另有 [ImageIO 与 AVFoundation 交叉测试](metadata/README.md#与-apple-框架交叉核对)。尚未覆盖各种真实设备导出。

[核验包](audit/README.mbt.md) 与 [元数据包](metadata/) 均无 Node.js 依赖。运行 `moon run examples/memory --target wasm-gc` 可在纯 MoonBit 示例中验证 HEIC 与 MOV 改名、同标识换图和分散存放。[合成媒体验证](https://github.com/Ksuserkqy/moonLivePair/tree/main/test/media)与示例共用四份输入。CI 在 JS、Wasm GC 与 Native 上运行核心测试，枚举 1024 种原件与备份子集组合，也覆盖分块尾字节、短读及重复原件。

## 大目录和大文件

运行 `node scripts/benchmark.mjs` 可复现 1,000 组改名备份、32 组 1 MiB JPEG 的头部预读，以及两段 128 MiB 视频仅末字节不同的情况。脚本记录定位读取量、耗时和进程峰值内存。详见[测试方法与实测结果](https://github.com/Ksuserkqy/moonLivePair/blob/main/docs/benchmarks.md)。

## 一键验收

```sh
bash scripts/check.sh
```

脚本运行格式与零警告检查、JS 与 Wasm GC 测试、合成演示、发布构建、命令行集成测试和小规模读取量回归，并生成离线 HTML、核对演示包内的两套目录。请安装 MoonBit 和 Node.js 24.x（集成测试使用 [24.4.0 起提供的临时目录接口](https://nodejs.org/docs/latest-v24.x/api/fs.html#fsmkdtempdisposablesyncprefix-options)）。本地验收无需联网或安装 npm 包。

单独运行 `node scripts/coverage.mjs` 可查看三个 MoonBit 库包的行覆盖率。每次使用独立构建目录，逐包检查是否达到 95%，并核对源文件清单。CLI、浏览器、示例和测试文件不计入这个比例。对照[测试范围与复现方法](https://github.com/Ksuserkqy/moonLivePair/blob/main/CONTRIBUTING.md#测试范围)查看各层的检查方式。

[GitHub Actions](https://github.com/Ksuserkqy/moonLivePair/blob/main/.github/workflows/verify.yml) 在 Linux、macOS、Windows 上构建并测试 JS、Wasm GC、Native 三个后端，分别运行调试与发布模式。macOS 另用 ImageIO 和 AVFoundation 核对合成文件。Linux 负责检查公开接口、打包和断网 Chromium 测试，比对离线页和 CLI 的报告。命令行与浏览器 Worker 仅使用 JS 后端。

在仓库运行 `node test/package.mjs` 可离线核对 Mooncakes 包，需要 `unzip`。脚本会解压实际发布包，在独立模块中运行本页代码和四个合成文件的正反例。有 C 工具链时可加 `--native`。使用 `--registry` 时从 Mooncakes 安装标明的版本，需要联网。更多检查见[贡献指南](https://github.com/Ksuserkqy/moonLivePair/blob/main/CONTRIBUTING.md)。

## 许可证

LivePair 的源代码采用 [MIT 许可证](LICENSE)，可在 [OSI 许可证目录](https://opensource.org/license/mit)查阅。配对与容器解析逻辑使用 MoonBit 独立实现，所参考的格式文档与开源资料见[参考来源](metadata/README.md#参考)。

Mooncakes 包仅依赖 MoonBit Core。离线页内置项目许可、Core 的 Apache 2.0 许可和声明，完整版 ZIP 同时附带原文。Playwright 和 FFmpeg 仅用于验证和录制。[发布附件构建与校验](https://github.com/Ksuserkqy/moonLivePair/blob/main/docs/offline.md#构建-github-release-附件)说明如何复现。
