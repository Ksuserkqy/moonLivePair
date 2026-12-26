# 离线核验页

## 直接打开

用桌面 Chrome 打开下载好的 [LivePair.html](https://github.com/Ksuserkqy/moonLivePair/releases/latest/download/LivePair.html)。如需下方的两套合成目录，请到[最新发布页](https://github.com/Ksuserkqy/moonLivePair/releases/latest)下载 `LivePair-v*.zip`，解压后打开其中的同名网页。网页无需网络、服务器或开发工具。

要试用尚未发布的改动，可从 [main 的验证记录](https://github.com/Ksuserkqy/moonLivePair/actions/workflows/verify.yml?query=branch%3Amain) 下载 `LivePair-demo-kit` 或单文件产物 `LivePair-offline`。这些构建产物保留 30 天，下载可能需要登录，包内不含 CLI 和视频。

也可以在本地构建。安装好 MoonBit 和 Node.js 24 后，在项目根目录运行以下命令。

```sh
node scripts/build-web.mjs
```

打开生成的 `_build/LivePair.html`。构建脚本只读取固定的合成媒体清单，打包前核对内容摘要。演示媒体变更会使构建停止，请先确认文件来源和预期结果。请勿直接打开源码模板 `web/index.html`。

## 两套合成目录

运行 `node scripts/build-kit.mjs` 会在 `_build/` 下生成一个全新的演示目录，路径见最后一行。打开其中的 HTML，先体验内置演示，再进入“本地目录”。[操作说明](kit.txt)也在包内的 README.txt 中。

| 原始目录 | 备份目录 | 可以验证的结果 |
| --- | --- | --- |
| `fixtures/original` | `fixtures/backup` | 两端各 6 个文件，1 / 3 组完整。预演移除全部原件会失去 O3 和 O6 |
| `heic/original` | `heic/backup` | 0 / 1 组完整。原视频改名后字节相同，同标识的网格 HEIC 与原图不同。L1 包含 B3、B4、B5，预演排除 B5 会阻止清理 |

演示包的第二套目录只存在于生成结果中。文件均取自已核实的合成样本，构建不会遍历其他本地目录。CI 先用命令行对照[预期清单](../fixtures/expected.json)，再用断网浏览器打开相同的 HTML 和这两套目录，比对报告后上传。

## 试验三个问题

1. **如果现在清空原始目录会怎样？** 打开页面时已勾选样例的六个原始文件，预演会提示两项风险。点击“清空选择”恢复原状。
2. **有两个相同副本时能否移除其中之一？** 只勾选 B1，仍有 B3 保留相同字节。再勾选 B3，会看到第 1 组的备份从完整变为不完整。工具不会批准或执行清理。
3. **字节都在，为什么仍然有风险？** 点击“拆分第 1 组”。O1 和 B6 同时被排除，剩下的静态图和视频分散在两端，任一端都无法单独恢复这组文件。

导出的 JSON 包含本次核验与当前预演。筛选只改变显示范围，隐藏的勾选项仍然参与计算。切换来源会清空当前结果。

## 查看补备份清单

点击“补备份清单”，查看当前扫描中需要另行补存的原件和原始字节总数。每页最多显示六项，导出 TXT 时包含全部项目，还会附上未成对原件和备份待复核项。若有其他格式文件未核验，正文会标出数量。清理预演的勾选不会改变这份清单。

在样例里，点击“查看第 2 组”可以定位到缺失的原图 O3。再次打开清单，点击同路径的 B3，会定位到第 1 组的相同副本。跳转会重置搜索和筛选，保留预演选择。请保留冲突文件，另选独立位置存放原件，完成后重新核验。

只有已唯一配对的原件参与补存量估算。对比时读取失败的原件会单独提示重试。清单为空时仍需复核未成对原件和无法识别的备份。具体规则见[清单字段](cli.md#只读补备份清单)。

## 模拟补齐并复核

初始样例的清单提供“模拟补齐并复核”。页面按清单从内置样例构造两份额外的合成文件，放在内存中的“补存”子目录，不覆盖现有备份。MoonBit 在 6 个原件和 8 个备份上重新执行解析、候选匹配和字节核对，再预演移除全部原件。

| 场景 | 字节完整组 | 需补存原件 | 预演将丢失最后一份原始字节 |
| --- | ---: | ---: | --- |
| 初始样例 | 1 | 2 | 第 2 组原图、第 3 组原视频 |
| 模拟补齐 | 3 | 0 | 无 |

第 1 组仍有两份相同的图，第 3 组同时保留转码和原版视频。两组都需人工复核。模拟 JSON 含 `simulation.before_complete_pairs` 和 `simulation.added_backups`，导出文件名含 `demo-simulation`。点击“还原样例”重置为初始报告。本地目录没有模拟补齐入口。

## 试用本地目录

从“本地目录”分别选择两份独立导出的测试数据，再点击“开始核验”。可以先用仓库的 `fixtures/original` 和 `fixtures/backup`。即使浏览器的目录权限提示使用“上传”字样，应用也只在本地读取文件。页面未接入后端、统计服务或外部字体，内容安全策略禁止网络连接。

第一阶段按文件数显示配对字段读取进度。进入字节核对后，进度条显示**当前候选**已经逐块确认相同的字节数，每次切换候选会重新计数。进度只显示两端编号。点击“取消核验”会停止后台读取并清空两端选择，不会生成部分报告。

### 查找文件

在“全部结果”中输入 \`B24\` 可精确定位本次扫描的第 24 个备份，不会匹配到 \`B240\`。使用含路径的报告时，还可输入部分文件名。编号按本次目录排序生成，跨次扫描可能变化。

切换到“其他备份”可查看未进入候选或找回线索的文件，包括无法识别的文件与没有对应原件标识的备份。列表展开后每页显示至多 24 个文件，收起、翻页或筛选都会保留预演选择。在补备份清单中点击同路径的备份编号，会自动打开该文件所在页。

如果原始端找不到某个标识，备份里却同时留有该标识的图与视频，页面顶部会提供“仅备份端线索”入口。点击 L1 等线索编号或直接搜索它，可以把散落的同组文件集中显示。清空搜索框查看所有线索。每份文件仍用原来的 B 编号，预演选择不会丢失。没有原件参照，所有版本都应保留并另行核实。

- 页面默认按 O、B 编号展示。在补备份清单中勾选“临时显示相对路径”可以查到待补存的原件及同路径备份。关闭清单后路径会隐藏，JSON 和 TXT 仍只使用编号。打开临时显示时请留意屏幕共享和截图。
- 如果在**开始核验前**选择显示相对路径，导出的 JSON 和 TXT 也包含这些路径。不要公开私有报告。
- 浏览器仅能核验目录选择器实际提供的文件。浏览器可能隐藏部分项目，不能可靠检查链接、目录重叠或文件系统变化。页面会拒绝同名根目录和检测到的嵌套目录。请用 [CLI](cli.md) 复核。
- 浏览器报告标记 `host=browser`、`identity_checked=false`、`skipped_links=null` 和 `review=true`。相同字节不能证明两份副本存放在不同物理设备上。
- 页面中断或浏览器不支持 Web Worker、FileReaderSync、目录选择时，请使用命令行。已验证桌面 Chrome。小屏测试仅覆盖响应式布局。

## 开发和验证

[Worker](../web/worker/) 通过 FileReaderSync 读取区间，调用同一套 [MoonBit 核验逻辑](../audit/pairing.mbt) 和 [预演逻辑](../audit/preview.mbt)。页面仅负责输入、交互和渲染。预演使用保存在 Worker 中的证据，无需重新读取文件。

`bash scripts/check.sh` 检查核心、CLI 并构建 HTML。GitHub Actions 另用 Playwright Core 和配套的 Chromium Headless Shell 在断网环境中打开单文件，逐项对比浏览器与 CLI 导出的证据。已安装 Chrome 时可选运行以下步骤复现浏览器测试，依赖仅供测试。

```sh
npm install --prefix _build/browser-test --ignore-scripts --no-fund --no-audit playwright-core@1.62.1
NODE_PATH="$PWD/_build/browser-test/node_modules" node test/browser.cjs
```

LivePair 使用 [MIT 许可证](../LICENSE)。离线文件的“使用说明”内包含 MoonBit Core 的 Apache-2.0 许可与 NOTICE。

## 生成一分钟演示视频

可选步骤。安装上文使用的 Playwright Core、桌面 Chrome、中文字体和带 libx264 的 FFmpeg 后，在仓库根目录运行。

```sh
NODE_PATH="$PWD/_build/browser-test/node_modules" node scripts/record-demo.cjs
```

[录制脚本](../scripts/record-demo.cjs) 重新构建 HTML，用断网 Chrome 操作合成样例与两端的样例目录，读取真实页面截图、添加焦点框和中文字幕，输出 `_build/LivePair-demo.mp4`。视频为 1080p、24 帧/秒、60 秒、无音轨。脚本检查公开媒体清单、冲突编号、模拟补齐结果和匿名导出的风险编号。请保持两个样例目录只包含原有合成文件。

| 时间 | 操作和看点 |
| --- | --- |
| 0–20 秒 | 对照三组明细，辨别改名、同名替换和转码 |
| 20–30 秒 | 观察全选原件的后果，再尝试拆分第 1 组 |
| 30–40 秒 | 打开补备份清单，查看两处同路径冲突，再模拟补齐并复核 |
| 40–55 秒 | 选择本地样例目录，用匿名编号找回 O3 和 O6 |
| 55–60 秒 | 回到样例，强调保留原件及播放验证的边界 |

## 构建 GitHub Release 附件

在准备发布的 Git 提交上，使用上述录制环境以及 `git`、`tar`、`zip`、`unzip` 和 `ffprobe`。在仓库根目录运行以下命令。

```sh
NODE_PATH="$PWD/_build/browser-test/node_modules" node scripts/build-release.mjs
```

[构建脚本](../scripts/build-release.mjs)在临时目录解出 `HEAD`，重新运行本地验收、构建网页和命令行、录制视频。它会解码视频、回解 ZIP、逐个比较文件，在断网浏览器中操作解压后的网页，并直接运行包内 CLI。通过后将四份附件放进新建的 `_build/release-v版本号-随机串/`。脚本不上传文件、不打标签。字体、浏览器和编码器版本会影响视频字节。

同时下载网页、视频、完整版 ZIP 和 `SHA256SUMS.txt` 后，可在下载目录运行 `shasum -a 256 -c SHA256SUMS.txt`。完整包的 `README.txt` 附有源码提交地址，`LICENSE` 是项目的 MIT 许可证，`MoonBit-Core-LICENSE` 与 `MoonBit-Core-NOTICE` 来自编译时所用的 MoonBit Core。
