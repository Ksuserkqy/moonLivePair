# 离线核验页

## 直接打开

在 [main 的验证记录](https://github.com/Ksuserkqy/moonLivePair/actions/workflows/verify.yml?query=branch%3Amain) 中选择一次成功运行，下载 `LivePair-offline` 构建产物，解压并用桌面 Chrome 打开 `LivePair.html`。GitHub 下载可能需要登录，产物保留 30 天。已有 HTML 时无需网络、服务器或开发工具。

也可以在本地构建。安装好 MoonBit 和 Node.js 24 后，在项目根目录运行以下命令。

```sh
node scripts/build-web.mjs
```

打开生成的 `_build/LivePair.html`。构建脚本只读取固定的合成媒体清单，打包前核对内容摘要。演示媒体变更会使构建停止，请先确认文件来源和预期结果。请勿直接打开源码模板 `web/index.html`。

## 试验三个问题

1. **如果现在清空原始目录会怎样？** 打开页面时已勾选样例的六个原始文件，预演会提示两项风险。点击“清空选择”恢复原状。
2. **有两个相同副本时能否移除其中之一？** 只勾选 B1，仍有 B3 保留相同字节。再勾选 B3，会看到第 1 组的备份从完整变为不完整。工具不会批准或执行清理。
3. **字节都在，为什么仍然有风险？** 点击“拆分第 1 组”。O1 和 B6 同时被排除，剩下的静态图和视频分散在两端，任一端都无法单独恢复这组文件。

导出的 JSON 包含本次核验与当前预演。筛选只改变显示范围，隐藏的勾选项仍然参与计算。切换来源会清空当前结果。

## 查看补备份清单

点击“补备份清单”，查看当前扫描中需要另行补存的原件和原始字节总数。每页最多显示六项，导出 TXT 时包含全部项目。清理预演的勾选不会改变这份清单。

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

- 页面默认按 O、B 编号展示。选择显示相对路径后，导出的 JSON 和 TXT 也包含这些路径。不要公开私有报告。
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

[录制脚本](../scripts/record-demo.cjs) 重新构建 HTML，用断网 Chromium 内核的 Chrome 操作合成样例与两端的样例目录，读取真实页面截图、添加焦点框和中文字幕，输出 `_build/LivePair-demo.mp4`。视频为 1080p、24 帧/秒、60 秒、无音轨。脚本检查公开媒体清单及匿名导出的风险编号。请保持两个样例目录只包含原有合成文件。

| 时间 | 操作和看点 |
| --- | --- |
| 0–20 秒 | 对照三组明细，辨别改名、同名替换和转码 |
| 20–30 秒 | 观察全选原件的后果，再只排除 B1 |
| 30–40 秒 | 同时排除 B1 和 B3，再尝试拆分第 1 组 |
| 40–55 秒 | 选择本地样例目录，用匿名编号找回 O3 和 O6 |
| 55–60 秒 | 回到样例，强调保留原件及播放验证的边界 |
