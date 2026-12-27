# 参与改进 LivePair

欢迎用最小合成样例复现问题。首次参与可先按[一分钟复现](docs/demo.md)查看预期行为，再从[核验包示例](audit/README.mbt.md)入手。

## 报告问题

提交 [Issue](https://github.com/Ksuserkqy/moonLivePair/issues/new/choose) 时，请注明系统与工具链版本、复现步骤、预期行为、实际行为和影响范围。若怀疑误判为完整，请优先说明哪一端缺少哪个角色，以及是否发生改名、转码、重复或硬链接。

请勿上传真实照片、目录清单、原始元数据、坐标、内容标识或带路径的报告。可以只贴合成数据的复现步骤，或描述匿名的计数和状态。确需本机私有测试时放在被忽略的 `private/` 或仓库之外。

## 调整实现

| 任务 | 从这里开始 | 重点回归 |
| --- | --- | --- |
| 新容器或元数据布局 | [metadata/](metadata/) | 关键字段截断、超长长度、字节序、伪装在载荷中的标签、重复或冲突标识 |
| 配对、原件复核和预演 | [audit/](audit/) | 同标识不同内容、原件缺侧、角色重复、短读与最后一个字节 |
| 文件系统接入 | [io.mbt](io.mbt) | 只读、目录别名、快照变化、错误消息与匿名化 |
| 离线交互 | [web/](web/) | 使用同一 MoonBit 规则，断网比对 CLI，验证匿名导出和跨页选择 |

修改演示数据时只用合成文件，保留既有改名、同名替换及转码情形。同步检查 [expected.json](fixtures/expected.json)、默认名称清单和[打包摘要](scripts/build-web.mjs)，先核实每个文件的来源。

## 本地检查

使用 MoonBit 稳定版（`moonc` ≥ `1.0.0-rc3`）和 Node.js 24.x（至少 24.4.0）。用 `moon version --all` 确认编译器，在仓库根目录执行。

```sh
moon fmt
bash scripts/check.sh
moon info
git diff --check
git status --short
```

公开接口变化时请一起提交生成的 `.mbti`。安装 C 工具链后，还可运行 `moon test --target native --deny-warn`。另有可选的[浏览器回归](docs/offline.md#开发和验证)、[系统框架核对](metadata/README.md#与-apple-框架交叉核对)和[性能基准](docs/benchmarks.md)。

每个 PR 聚焦一个可验证的变化，附上复现条件、修改后的预期、测试结果和仍然存在的限制。说明引用的资料和许可证。使用 AI 协助时，请能解释关键判断及验证方法。

CI 在 Linux、macOS 和 Windows 上执行三后端测试。在有 C 工具链的环境可以分别复现两种模式。

```sh
moon test --target js,wasm-gc,native --deny-warn
moon test --target js,wasm-gc,native --release --deny-warn
```

macOS 任务还会在 `moon build --release` 后执行 `node test/apple-check.mjs`。系统框架检查只读取合成文件，临时导出的视频不会进入仓库和发布附件。

## 测试范围

| 场景 | 如何复现 | 主要判断 |
| --- | --- | --- |
| 解析与短读 | `moon test metadata test/media --target wasm-gc` | 对 JPG、单图与网格 HEIC、MOV 逐个中断读取，区分缺少标识、歧义、损坏与读取失败 |
| 配对与清理预演 | `moon test audit` | 枚举原件与候选的 1,024 种组合，检查末字节差异、重复角色、硬链接及丢失最后一份副本 |
| 报告 | `moon test report` | 核对九种状态的 JSON 值和文字说明，保留路径冲突并隐藏私有名称 |
| 命令行 | `moon build --release` 后运行 `node --test test/cli.test.mjs` | 在临时目录验证退出码、文件身份、快照变化、只读预演及匿名化 |
| 网页 | [离线浏览器测试](docs/offline.md#开发和验证) | 浏览器断网打开单文件，核对两套合成目录与 CLI 的一致性、导出和六种屏宽 |

`node scripts/coverage.mjs` 使用 MoonBit 默认 JS 后端重新运行带插桩的测试，读取本地 Coveralls 格式的行计数，不上传源码或数据。每个核心包分别计算命中行数除以可计数行数，忽略未插桩的行。CI 在运行摘要中显示各包结果。行覆盖率无法证明所有分支、所有真实媒体布局或系统播放行为都已验证。

## 检查 Mooncakes 包

用 `moon package --list` 查看将要发布的文件。根目录的 [`.moonignore`](.moonignore) 对发布包采用逐文件清单，新增核心包文件时请一并更新。CLI 和浏览器 Worker 依赖 JS 宿主，仅在 GitHub 源码和发布附件中提供。

```sh
moon check --target all --deny-warn
moon build --target all --release --deny-warn
node test/package.mjs --native
```

最后一条命令需要 Node.js 24.4 以上的 24.x、`unzip` 和 C 工具链。去掉 `--native` 可只运行 JS 和 Wasm GC。脚本逐项比对包内路径和内容，再运行包内测试、生成 API 文档，通过临时 `moon.work` 从独立项目调用三个包。它会核对 README 示例的输出和嵌入合成数据的完整核验流程。

发布后可运行 `node test/package.mjs --registry --native`。该模式在新的消费项目中执行 `moon add`，不使用工作区的本地库。工作流只打包验证，发布凭据不进入 CI。
