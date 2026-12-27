# 复现 LivePair v0.3.1

先用随仓库提供的合成目录回答一个问题。两边文件数量相同，能否找回每一组的原始图像和视频？

## 从固定版本开始

安装 [MoonBit](https://www.moonbitlang.com/download/) 和 [Node.js 24](https://nodejs.org/en/download)。检查 `moonc` ≥ `1.0.0-rc3`，Node.js 使用 24.4.0 或更新的 24.x。已拿到源码快照时，直接从仓库根目录的版本检查开始。

```sh
git clone --branch v0.3.1 --depth 1 https://github.com/Ksuserkqy/moonLivePair.git
cd moonLivePair
moon version --all --no-path
node --version
moon run .
moon run . -- --checklist
moon run . -- --preview O1,B6
moon run examples/memory --target wasm-gc
```

| 输入 | 应观察到的结果 |
| --- | --- |
| 原件 6 份，备份 6 份 | 3 组中只有第 1 组保留全部原始字节。图有两份相同副本，仍需复核 |
| 补存清单 | O3 的同名备份实际属于第 1 组。O6 的视频已被转码。两项共 9,240 字节，B3 与 B5 占用了原路径 |
| 同时排除 O1 和 B6 | 两个角色仍存在，分散在两个目录。预演阻止清理，不修改文件 |
| 内存示例 | 改名后完整 1 组，同标识换图完整 0 组，网格 HEIC 完整 1 组。最后输出 `block, 1 split` |

可以逐项对照[合成样例预期](../fixtures/expected.json)。只看演示时，下载[固定版离线页](https://github.com/Ksuserkqy/moonLivePair/releases/download/v0.3.1/LivePair.html)，在桌面 Chrome 打开，按[一分钟演示](demo.md)操作即可。

## 从输入追到结论

1. [metadata](../metadata/README.md) 先确定容器和配对字段的位置。即使原始端与备份端完全相同，结构矛盾也要复核。例如[图块总宽少 4 像素](../test/media/metadata_wbtest.mbt)，或[视频采样总时长差 1 个时间单位](../test/media/timing_wbtest.mbt)。
2. [audit](../audit/pairing.mbt) 按标识与角色缩小候选范围。要求原件唯一成对，再分块比较所有字节。[配对测试](../audit/pairing_wbtest.mbt)覆盖 1,024 种原件和候选子集组合。预演另有 31 种非空选择的穷举检查。
3. [report](../report/README.mbt.md) 将证据转换为清单和说明。CLI 的[文件系统适配器](../io.mbt)检查硬链接和快照变化。[离线 Worker](../web/worker/main.mbt) 使用同一核验逻辑，无法独立确认文件身份，始终提示复核。

## 运行检查

```sh
bash scripts/check.sh
```

这一层不联网。脚本检查工具链、格式、零警告、JS 和 Wasm GC 测试、行覆盖率、发布构建、CLI、读取量以及两套演示目录。v0.3.1 在 rc3 下有 63 项 JS 测试，Wasm GC 和 Native 各 52 项，CLI 集成测试 18 项。各后端共享部分用例。三个库包在 JS 下命中 718/718 个可计数行，未计入宿主和交互界面。

有 C 工具链和 `unzip` 时，可继续执行以下命令。最后一条需要联网，在单独的临时模块里通过 `moon add Ksuserkqy/livepair@0.3.1` 安装公开版本，运行 README 和合成媒体用例。

```sh
moon check --target all --deny-warn
moon build --release --target all --deny-warn
moon test --target js,wasm-gc,native --deny-warn
moon test --target js,wasm-gc,native --release --deny-warn
node test/package.mjs --native
node test/package.mjs --registry --native
```

[GitHub Actions](https://github.com/Ksuserkqy/moonLivePair/actions/workflows/verify.yml) 在 Linux、macOS 和 Windows 上运行三后端测试。可在提交旁找到对应的运行记录。Linux 另跑断网浏览器回归，macOS 通过 ImageIO 与 AVFoundation 独立检查合成导出。CI 检查本地打包内容，公开安装检查在发布后单独执行。

## 核对来源和范围

[公开仓库](https://github.com/Ksuserkqy/moonLivePair) · [版本差异](https://github.com/Ksuserkqy/moonLivePair/compare/v0.3.0...v0.3.1) · [更新记录](../CHANGELOG.md) · [Mooncakes](https://mooncakes.io/docs/Ksuserkqy/livepair) · [MIT](../LICENSE) · [格式参考](../metadata/README.md#参考)

程序只读。它核实受支持结构中的配对证据和文件字节。真实设备导出兼容性、存储设备独立性和实况播放需要另行核对。请保留原件。
