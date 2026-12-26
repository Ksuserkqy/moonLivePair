# LivePair

<!-- impeccable:product-schema 1 -->

## Platform

web

## Stack

离线单文件应用。原生 HTML、CSS 与 JavaScript 提供界面，MoonBit 编译的 JavaScript 在 Web Worker 内核验。另提供 Node.js 24 命令行入口。两个入口共用解析、配对、逐字节核验和预演代码。

## Users

将实况照片导出到本地目录、希望核查备份完整性的人，以及希望快速复现实验的评审和贡献者。

## Product Purpose

帮助用户在整理相册之前，找出缺少原件、内容变化、配对歧义和可能失去最后一份相同字节的文件。

## Operating Context

首次打开先看三组合成样例，试验清理的后果，再选择本地目录。可使用命令行复核同一文件的硬链接和扫描期间的目录变化。

## Capabilities and Constraints

- 所有媒体处理留在本机。公开演示和自动测试只用合成媒体。
- 文件存在、原始字节一致、能否实况播放是三个独立问题。当前只核验前两项。
- 标识与角色用于筛选，文件名不作为证据。未识别和一对多均需要复核。
- 清理预演是纯计算。产品不提供写入、移动或删除源文件的入口。
- 浏览器不能可靠检查硬链接、文件系统快照和存储设备独立性，不能把浏览器结果解释成已建立独立备份。

## Evidence on Hand

[预期清单](fixtures/expected.json) 和 [CLI 验收](test/cli.test.mjs) 描述了改名、同名替换、重复静态图和转码。HEIC 来自合成样例转换，未获得真实设备兼容性结论。
