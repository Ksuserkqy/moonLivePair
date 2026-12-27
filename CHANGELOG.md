# 更新记录

[初始原型 a566ccf](https://github.com/Ksuserkqy/moonLivePair/tree/a566ccf) 已有三组 JPG/MOV 合成样本、固定目录演示和基础测试。以下记录说明此后新增的能力，便于对照[完整变更](https://github.com/Ksuserkqy/moonLivePair/compare/a566ccf...main)。各项编号链接到实际 PR。

## [v0.3.1](https://github.com/Ksuserkqy/moonLivePair/releases/tag/v0.3.1) · 2026-12-27

[与 v0.3.0 比较](https://github.com/Ksuserkqy/moonLivePair/compare/v0.3.0...v0.3.1) · [固定版本复现](docs/verification.md)

- [#39](https://github.com/Ksuserkqy/moonLivePair/pull/39) 编译器要求提升至 `moonc 1.0.0-rc3`，检查实际构建环境和完整公开接口。
- [#40](https://github.com/Ksuserkqy/moonLivePair/pull/40) Linux、macOS、Windows 均运行三后端调试和发布测试。macOS 另用 Apple 框架检查合成导出。
- [#41](https://github.com/Ksuserkqy/moonLivePair/pull/41) HEIC 图像属性丢失、图块无法覆盖画面或配置记录越界时提示复核。
- [#42](https://github.com/Ksuserkqy/moonLivePair/pull/42) MOV 时间基准无效或视频采样总时长与媒体头矛盾时提示复核。检查兼容 64 位时长和可变帧率。

两端字节相同但存在上述结构异常的文件，升级后可能从完整变为待复核。建议保留原件并重新核验。公开 API 和 JSON 字段保持兼容。

## [v0.3.0](https://github.com/Ksuserkqy/moonLivePair/releases/tag/v0.3.0) · 2026-12-27

[与 v0.2.0 比较](https://github.com/Ksuserkqy/moonLivePair/compare/v0.2.0...v0.3.0) · 运行 `moon add Ksuserkqy/livepair@0.3.0` 安装 [Mooncakes 核验库](https://mooncakes.io/docs/Ksuserkqy/livepair)。离线页与 CLI 继续通过 GitHub Release 提供。

| 变化 | 如何验证 |
| --- | --- |
| [#31](https://github.com/Ksuserkqy/moonLivePair/pull/31) [#37](https://github.com/Ksuserkqy/moonLivePair/pull/37) 直接核对内存中的原件和备份，逐行输出核验与预演结果 | [内存示例](examples/memory/main.mbt)和[报告接口](report/README.mbt.md) |
| [#32](https://github.com/Ksuserkqy/moonLivePair/pull/32) 两端的 JPEG 即使字节完全相同，帧头或首个扫描头不符合支持的结构时仍需复核 | [异常分量与扫描参数回归](test/media/pairing_wbtest.mbt) |
| [#33](https://github.com/Ksuserkqy/moonLivePair/pull/33) [#36](https://github.com/Ksuserkqy/moonLivePair/pull/36) 检查每次元数据读取失败的结果，隔离每轮覆盖率记录 | [三后端测试与覆盖率](CONTRIBUTING.md#测试范围) |
| [#34](https://github.com/Ksuserkqy/moonLivePair/pull/34) [#35](https://github.com/Ksuserkqy/moonLivePair/pull/35) 分开构建纯 MoonBit 包和完整演示附件 | [独立模块安装测试](test/package.mjs)及[附件校验](scripts/build-release.mjs) |

从旧版工作区升级时，若 `examples/memory` 中仍有旧工具生成的 `*.generated.mbt`，请将这四个生成文件移出源码目录。新版示例和[跨后端测试](test/media/)共用一套嵌入数据。全新克隆可直接运行。

## [v0.2.0](https://github.com/Ksuserkqy/moonLivePair/releases/tag/v0.2.0) · 2026-12-27

[与 v0.1.0 比较](https://github.com/Ksuserkqy/moonLivePair/compare/v0.1.0...v0.2.0) · 新增找回线索、补备份清单和模拟复核，强化 HEIC 与 MOV 结构核验。完整发布包提供两套合成目录、离线网页、CLI 和一分钟演示。

| 项目 | 本次新增 | 验证入口 |
| --- | --- | --- |
| [#27](https://github.com/Ksuserkqy/moonLivePair/pull/27) 离线演示包 | 提供单文件及两套可直接选择的合成目录。命令行与断网浏览器核对同一份打包结果 | [目录练习](docs/offline.md#两套合成目录) |
| [#28](https://github.com/Ksuserkqy/moonLivePair/pull/28) 一分钟演示 | 展示补存清单、模拟复核和本地匿名结果。录制脚本检查关键数字和两处冲突 | [演示顺序](docs/demo.md) |
| [#29](https://github.com/Ksuserkqy/moonLivePair/pull/29) 清单正文 | CLI 与浏览器共用 MoonBit 文本输出，列出待复核文件和跳过数量 | [调用示例与隐私边界](report/README.mbt.md) |

### 2026-12-26 · 核验与找回

| 项目 | 本次新增 | 验证入口 |
| --- | --- | --- |
| [#15](https://github.com/Ksuserkqy/moonLivePair/pull/15) [#23](https://github.com/Ksuserkqy/moonLivePair/pull/23) [#24](https://github.com/Ksuserkqy/moonLivePair/pull/24) 找回线索 | 分别列出原件缺少一侧、角色重复和仅备份端存在的图与视频。保留全部版本，预演排除时提示阻止清理 | [线索说明](docs/cli.md#找回线索) |
| [#16](https://github.com/Ksuserkqy/moonLivePair/pull/16) [#17](https://github.com/Ksuserkqy/moonLivePair/pull/17) 补备份清单 | 按原件列出缺失字节、同路径冲突与读取重试项。页面支持清单导出和跳转 | [清单逻辑](audit/checklist.mbt) |
| [#18](https://github.com/Ksuserkqy/moonLivePair/pull/18) 模拟补齐 | 对两份新增的合成副本重新执行核验，再与独立 CLI 结果比对 | [模拟前后](docs/offline.md#模拟补齐并复核) |
| [#19](https://github.com/Ksuserkqy/moonLivePair/pull/19) [#21](https://github.com/Ksuserkqy/moonLivePair/pull/21) [#22](https://github.com/Ksuserkqy/moonLivePair/pull/22) 本地目录核验 | 分阶段显示读取和字节进度，支持临时查看路径、按编号精确搜索及其他备份分页 | [断网浏览器回归](test/browser.cjs) |
| [#20](https://github.com/Ksuserkqy/moonLivePair/pull/20) JPEG 预读 | 大图避免重复读取起始区域，继续核对结束标记和原始字节 | [读量对照](docs/benchmarks.md#大图的头部预读) |
| [#25](https://github.com/Ksuserkqy/moonLivePair/pull/25) [#26](https://github.com/Ksuserkqy/moonLivePair/pull/26) 媒体结构检查 | 验证 HEIC 网格图块和 MOV 视频采样区间。即使两端都缺相同的必要区间也要求复核 | [结构异常回归](test/media/pairing_wbtest.mbt) |

## [v0.1.0](https://github.com/Ksuserkqy/moonLivePair/releases/tag/v0.1.0) · 2026-12-26 · 初版

| 项目 | 本次新增 | 验证入口 |
| --- | --- | --- |
| [#1](https://github.com/Ksuserkqy/moonLivePair/pull/1) [#7](https://github.com/Ksuserkqy/moonLivePair/pull/7) 媒体解析 | 结构化读取 JPEG、HEIC 和 MOV，校验主图关联、帧和视频角色 | [格式边界及 Apple 交叉核对](metadata/README.md) |
| [#2](https://github.com/Ksuserkqy/moonLivePair/pull/2) 核验证据 | 独立 MoonBit 索引和分块核对，区分完整性、读取失败和重复候选 | [1,024 种组合](audit/pairing_wbtest.mbt) |
| [#3](https://github.com/Ksuserkqy/moonLivePair/pull/3) [#11](https://github.com/Ksuserkqy/moonLivePair/pull/11) 本地命令行 | 递归目录、硬链接、快照变化、匿名报告、严格退出码及样例名称保护 | [CLI 集成测试](test/cli.test.mjs) |
| [#4](https://github.com/Ksuserkqy/moonLivePair/pull/4) 清理预演 | 识别最后一份字节丢失、备份不再完整、两端分散和不确定选择 | [预演规则](audit/preview.mbt) |
| [#5](https://github.com/Ksuserkqy/moonLivePair/pull/5) 持续验证 | 本地一键验收和 GitHub Actions | [工作流](.github/workflows/verify.yml) |
| [#6](https://github.com/Ksuserkqy/moonLivePair/pull/6) 离线界面 | 单文件、Worker 核验、样例切换本地目录、筛选与导出 | [断网浏览器回归](test/browser.cjs) |
| [#8](https://github.com/Ksuserkqy/moonLivePair/pull/8) 大文件读取 | 减少 MOV 文件头重复读取，复用比较缓冲区 | [基准数据与复现](docs/benchmarks.md) |
| [#9](https://github.com/Ksuserkqy/moonLivePair/pull/9) 复用示例 | 三个后端运行同一合成媒体，文档示例也作为测试执行 | [内存示例](examples/memory/main.mbt) |
| [#10](https://github.com/Ksuserkqy/moonLivePair/pull/10) 核验范围 | 单列未计入完整组数的原件，支持筛选和跨页预演 | [报告字段](docs/cli.md) |
| [#12](https://github.com/Ksuserkqy/moonLivePair/pull/12) 演示复现 | 从断网页面的实际截图生成 60 秒中文字幕视频 | [复现步骤](docs/offline.md#生成一分钟演示视频) |

## 实现与来源

本轮使用 Codex 辅助编写代码、测试、文档与演示脚本。核心逻辑在 MoonBit 中独立实现。格式资料见[参考来源](metadata/README.md#参考)，自动测试和已知限制见[验收说明](docs/demo.md)。项目使用 [MIT 许可证](LICENSE)，离线 HTML 附带 MoonBit Core 的许可和 NOTICE。
