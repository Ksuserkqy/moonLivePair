# LivePair CLI

从[最新发布页](https://github.com/Ksuserkqy/moonLivePair/releases/latest)下载并解压 `LivePair-v*.zip`，在解压后的 `LivePair` 目录使用 Node.js 24 即可运行预编译的工具，无需安装 MoonBit。下文示例中的 `moon run . --` 可以直接换成 `node livepair.js`。

```sh
node livepair.js --checklist
node livepair.js --preview originals
node livepair.js --json --preview B5 heic/original heic/backup
```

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

省略两个目录时，CLI 在当前工作目录寻找 `fixtures/original` 和 `fixtures/backup`。只有两端受支持的媒体文件相对路径都与公开演示清单一致时，才会以样例模式显示文件名。遇到缺少、增加或替换的名称会返回 2，不输出任何文件名。清单只控制显示权限，实际配对与比较仍读取文件内容。

## JSON 版本 1

顶层 `schema_version` 为 1。`demo` 表示是否省略了输入目录，`redacted` 表示是否已用编号代替相对路径。显式传入目录时默认匿名。报告不包含从媒体中读取的 UUID、拍摄时间和坐标。文件名本身可能包含个人信息，请勿将 `--show-names` 输出上传或写入公共日志。

顶层 `review` 是脚本应检查的字段。它综合了 `audit.review`、跳过的其他文件数 `skipped_files` 和符号链接数 `skipped_links`。例如两端有完整的配对，同时存在不支持的 RAW 文件，此时顶层仍会提示复核。

| `audit` 字段 | 含义 |
| --- | --- |
| `original_files`、`backup_files` | 两端支持扩展名的常规文件数，包括解析失败的文件 |
| `original_pairs` | 原始端标识有效且恰有一图一视频的组数 |
| `unpaired_originals` | 未计入以上组数的原件标签，包括标识未知、缺少另一角色和同角色重复的所有成员 |
| `recovery_clues` | 备份中有同标识的文件，但原始端该角色缺失或重复。按组号 `group` 和角色 `movie` 列出原件数 `original_count` 与备份标签 `backups`，未做字节核对 |
| `complete_byte_identical_pairs` | 其中两个角色各有至少一个经逐字节核验的副本的组数 |
| `groups` | 每个有效标识对应的组号、原始图和视频数、完整性及复核标记。缺半组也列出 |
| `files` | 每个原件的核验证据，见下表 |
| `unresolved_backup` | 备份侧无法解析或读取的文件和原因 |
| `unrelated_backup` | 标识不在原始端的备份文件，不能据此判断该文件是否多余 |
| `backup_only_groups` | 从上面的文件中按标识找出图和视频同时存在的线索。每项含全部静态图标签 `photos` 和视频标签 `movies`，未与原件核对字节 |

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

## 只读补备份清单

```sh
moon run . -- --checklist
moon run . -- --json fixtures/original fixtures/backup
```

`--checklist` 让文本报告聚焦待补存项。CLI 和页面的 JSON 始终包含 `audit.checklist`。清单只反映实际扫描结果，与 `preview` 中的假设选择相互独立。

CLI 文本和离线页导出的 TXT 共用 [MoonBit 清单正文](../report/README.mbt.md)。正文还逐项列出未成对原件、无法识别或读取的备份、仅备份端线索，以及跳过的其他文件数。它们不计入补存量。命令行会另列跳过的符号链接，浏览器会提示其文件身份检查限制。文件名中的换行、终端控制符和双向文本控制符以可见转义表示。

| 字段 | 说明 |
| --- | --- |
| `items` | 按原件顺序列出的补存项，每个角色最多一项。只考虑唯一配对中的 `missing`、`bytes_changed` 和 `same_file` |
| `items[].source`、`group`、`movie`、`reason`、`bytes` | 原件标签、组号、是否是视频、原因及原始字节数 |
| `items[].occupied_by` | 已扫描的备份中，与该原件相对路径转为小写后相同的文件。匿名模式只列 B 编号 |
| `total_bytes` | 所列原件字节数之和，以十进制字符串保存。实际磁盘占用取决于文件系统 |
| `retry` | 已配对但字节比较失败且没有已证实副本的原件标签，应先重试，未计入总量 |

未成对原件、无法识别的备份和跳过的文件需要单独处理。即使清单为空，也应查看完整报告与 `review`。路径冲突只作提醒，无法覆盖目录重名、链接、文件系统特有的大小写或 Unicode 归一化规则。请另存到独立位置，保留现有文件。

## 找回线索

例如原始目录只剩一张照片，备份中有两段同标识的 MOV。两段视频会在同一条找回线索中出现，此时 `movie=true`、`original_count=0`。保留这些线索，另找原始导出核对。预演选中的线索都会列入 `unverified_backups`。每个支持扩展名的备份只会在原件候选、找回线索、无关备份、无法识别备份这四类中出现一次。

### 仅备份端线索

如果原始端找不到某个标识，备份端却有同标识的静态图与视频，报告会保留这组线索的全部版本。线索按首次遇到该标识的顺序排列。文本中的 L1 表示第一条线索，原件组号独立编号。预演仍使用 B 编号。

例如同一个标识下有两张图和一段视频，只产生一条线索。没有原件参照，无法选定应当恢复的版本或核对字节。它们仍在 `unrelated_backup` 中，统计文件数时请勿重复累加。出现此类线索会使 `review=true`，严格模式返回 1。完整组数、原始组数和补存量均不变。预演移除任一成员时会阻止清理。

## 只读清理预演

```sh
moon run . -- --preview originals --json
moon run . -- --preview B1
moon run . -- --preview B1,B3
moon run . -- --preview O1,B6
```

用本次扫描排序后的 `O1`、`O2` 等表示 `audit.files` 中的原件，`B1`、`B2` 等表示 `audit.backup_labels` 中的备份。编号从 1 开始。输入目录变化会使编号变化，请在报告中核对实际选择。空、重复和越界编号使整个请求失败。参数是编号，不接受待删除的路径。`originals` 包含已扫描原始媒体，不包含跳过的文件。

顶层 `preview` 在未预演时为 null。预演时只使用已核验的相同副本计算剩余覆盖情况，不再打开媒体文件。预演总需要人工复核，`--strict` 返回 1。应用不会写入或删除源文件。

| `preview` 字段 | 含义 |
| --- | --- |
| `selected_originals`、`selected_backups` | 假设移除的两端文件 |
| `remaining_original_pairs`、`remaining_backup_pairs` | 假设移除后两端各能独立凑齐的原件组数 |
| `lost_roles` | 两端都将找不到已核验原始字节的原件 |
| `lost_backup_roles`、`lost_backup_groups` | 不再有相同备份的原件、从完整变为不完整的备份组 |
| `split_groups` | 两个角色仍存在，但只能跨目录凑齐的组 |
| `unverified_originals`、`unverified_backups` | 所选文件没有可核验的唯一原始配对，或无法确认为相同副本 |
| `decision` | 以上任一损失或不确定选择触发 `block`，其余为 `review`。两种结果均不授权删除 |

在默认样例中，单独排除 B1 仍有 B3 可用。同时排除 B1 和 B3 会使第 1 组失去静态图备份。排除 O1 和 B6 会让这一组分散在两端。

## 一致性和边界

先枚举目录并记录设备号、文件号、字节数、修改时间与状态变更时间。在同一轮扫描中，判断硬链接使用设备号和文件号。读取时使用只读句柄，对打开和关闭时的状态做核对，最后复查受支持文件和目录。如果期间检测到变化，整份结果作废。该机制不提供文件系统原子快照，建议在导出或同步结束后运行。两个不同文件也可能位于同一磁盘，工具无法判断存储设备是否独立。

配对元数据使用 16 KiB 预读窗口。仅当标识、角色和长度相符时按 256 KiB 分块核对内容，遇到差异停止。完全相等需要读到末尾。目录索引和报告仍占用与文件数及候选数相关的内存。未解码媒体，不验证封面时刻、视频轨、照片应用的导入效果或其他相册内容。

## 集成测试

```sh
moon build --release
node --test test/cli.test.mjs
```

测试以临时合成目录运行，覆盖硬链接、符号链接、路径重叠、隐私、分块末尾变化、截断读取和并发变化。默认样本逐行对照 [expected.json](../fixtures/expected.json)。
