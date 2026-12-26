# LivePair CLI

## 输入和退出码

在项目根目录运行 `moon run . -- --json` 可获取合成数据的完整报告。指定两个目录时，先给原始目录，再给备份目录。选项可放在目录前后，遇到以短横线开头的路径时用第二个 `--` 结束选项解析。

```sh
moon run . -- --strict --json fixtures/original fixtures/backup
moon run . -- --show-names -- fixtures/original fixtures/backup
```

第一条命令预期返回 1。第二条返回 0，并列出原始目录与备份目录内的相对路径。直接使用 Node.js 时，先在仓库运行 `moon build --release`，再执行 `node _build/js/release/build/livepair.js --help`。从其他工作目录运行时请显式传入两个目录。已在 Node.js 24 测试。

| 退出码 | 语义 |
| --- | --- |
| 0 | 报告生成成功。未指定 `--strict` 时仍须检查 `review` |
| 1 | 指定了 `--strict` 且存在待复核项，仍有完整报告 |
| 2 | 选项无效、目录不可读或重叠、目录快照变化。错误写到标准错误，标准输出无报告 |

## JSON 版本 1

顶层 `schema_version` 为 1。`demo` 表示是否省略了输入目录，`redacted` 表示是否已用编号代替相对路径。显式传入目录时默认匿名。报告不包含从媒体中读取的 UUID、拍摄时间和坐标。文件名本身可能包含个人信息，请勿将 `--show-names` 输出上传或写入公共日志。

顶层 `review` 是脚本应检查的字段。它综合了 `audit.review`、跳过的其他文件数 `skipped_files` 和符号链接数 `skipped_links`。例如两端有完整的配对，同时存在不支持的 RAW 文件，此时顶层仍会提示复核。

| `audit` 字段 | 含义 |
| --- | --- |
| `original_files`、`backup_files` | 两端支持扩展名的常规文件数，包括解析失败的文件 |
| `original_pairs` | 原始端标识有效且恰有一图一视频的组数 |
| `complete_byte_identical_pairs` | 其中两个角色各有至少一个经逐字节核验的副本的组数 |
| `groups` | 每个有效标识对应的组号、原始图和视频数、完整性及复核标记。缺半组也列出 |
| `files` | 每个原件的核验证据，见下表 |
| `unresolved_backup` | 备份侧无法解析或读取的文件和原因 |
| `unrelated_backup` | 标识不在原始端的备份文件，不能据此判断该文件是否多余 |

`files` 的每行记录原件标签 `source`、是否为视频 `movie`、组号 `group` 和状态 `status`。组号 0 表示不能确定所属组。原始同一角色有歧义时不任选一个原件进行比较。其余行的候选 `id_role_candidates` 按证据分为 `exact_copies`、`changed_copies`、`shared_files` 和 `unreadable`。编号只在当前快照内有效。

| 状态 | 下一步 |
| --- | --- |
| `exact` | 找到至少一个字节相同的副本，仍需看同组另一角色和重复候选 |
| `missing` | 在备份中查找原始导出。不要因为同名而认定保留了原件 |
| `bytes_changed` | 有同标识候选但内容不同，检查转码或编辑版本 |
| `same_file` | 存在与原件共用同一文件的路径，另做独立备份 |
| `ambiguous` | 标识字段重复或原始角色不唯一，人工核对 |
| `missing_identifier`、`malformed`、`unsupported` | 缺字段、结构异常或布局超出范围，请检查导出格式 |
| `unreadable` | 读取失败或短读，检查权限和存储设备后重试 |

## 一致性和边界

先枚举目录并记录设备号、文件号、字节数、修改时间与状态变更时间。在同一轮扫描中，判断硬链接使用设备号和文件号。读取时使用只读句柄，对打开和关闭时的状态做核对，最后复查受支持文件和目录。如果期间检测到变化，整份结果作废。该机制不提供文件系统原子快照，建议在导出或同步结束后运行。两个不同文件也可能位于同一磁盘，工具无法判断存储设备是否独立。

配对元数据使用 16 KiB 预读窗口。仅当标识、角色和长度相符时按 256 KiB 分块核对内容，遇到差异停止。完全相等需要读到末尾。目录索引和报告仍占用与文件数及候选数相关的内存。未解码媒体，不验证封面时刻、视频轨、照片应用的导入效果或其他相册内容。

## 集成测试

```sh
moon build --release
node --test test/cli.test.mjs
```

测试以临时合成目录运行，覆盖硬链接、符号链接、路径重叠、隐私、分块末尾变化、截断读取和并发变化。默认样本逐行对照 [expected.json](../fixtures/expected.json)。
