# LivePair

实况照片的静态图和短视频在导出后可能分开保存。LivePair 在本地对比原始目录和备份目录，核查每组文件是否都保留了原始字节。文件改名、同名替换和视频转码会得到不同的结果。

**当前是只读的合成样例原型。请保留原件，不能凭此演示决定删除真实相册。**

## 快速体验

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和 Node.js 24，在仓库根目录运行。默认使用 JavaScript 后端。

```sh
moon run .
moon test
```

[原始目录](fixtures/original/)和[备份目录](fixtures/backup/)各有 3 张 JPG 和 3 个 MOV。实际只有 **1 组**完整保留了原件。

| 原始组 | 备份中的情况 | 核验结果 |
| --- | --- | --- |
| IMG_001 | 视频改名为 renamed.MOV，两个原始文件均可找到 | 完整 |
| IMG_002 | 同名 JPG 被另一张照片替代 | 缺少原图 |
| IMG_003 | 视频转码后仍带有原标识 | 内容已变 |

[预期结果](fixtures/expected.json)逐项列出同标识候选和完全相同的副本。

## 配对方法

[Apple 的配对说明](https://developer.apple.com/documentation/avfoundation/avcapturephotosettings/livephotomoviemetadata)介绍了静态图与视频共享的内容标识。程序分别读取 JPEG / HEIC 的 Apple MakerNote 和 MOV 的 QuickTime 元数据，用标识和文件角色查找候选，再逐字节核对内容。原始目录中同一标识只有一图一视频、且两者都有相同副本时，才计作一组完整备份。

- [pairing.mbt](pairing.mbt) 读取配对字段、匹配候选并统计完整组合。
- [io.mbt](io.mbt) 通过 Node.js 读取样例目录，[main.mbt](main.mbt) 输出逐文件结果。
- [pairing_wbtest.mbt](pairing_wbtest.mbt) 验证改名、同名冲突、缺失标识与转码情况。

## 支持范围

扩展名不区分大小写。程序不会上传、改写或删除照片。合成样例没有完整的实况播放信息。

| 扩展名 | 元数据入口 |
| --- | --- |
| JPG、JPEG | JPEG APP1 Exif → TIFF IFD0 → Exif IFD → Apple MakerNote 17 |
| HEIC | heic / heix 主品牌 → 主图关联的 Exif 项 → TIFF → 同一 MakerNote |
| MOV | QuickTime qt 主品牌 → moov 下的 meta 或 udta/meta → mdta keys、ilst 和 data |

只接受规范 UUID。标识缺失、冲突、读取失败或超出支持范围时均需人工复核。[独立 MoonBit 解析包](metadata/README.md) 记录了布局限制和参考来源。HEIC 测试使用系统编码器生成的合成图片，尚未覆盖各种设备导出。

后续重点是验证真实 HEIC 样本、独立列出配对歧义，以及预演清理计划对最后一份完整副本的影响。

## 许可证

本项目采用 [MIT 许可证](LICENSE)。
