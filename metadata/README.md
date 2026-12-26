# LivePair metadata

纯 MoonBit 包，无文件系统依赖。可在同一模块中导入 `Ksuserkqy/livepair/metadata`，调用 `@metadata.parse(Heic, bytes)`。已有随机读取器时使用 `parse_ranges(format, size, read)`。回调接收从文件头起算的偏移和字节数，需要返回对应的 `BytesView`。短读会产生 `ReadError`。

成功时得到小写、带连字符的 UUID。失败时区分 `MissingIdentifier`、`Malformed`、`Unsupported`、`Ambiguous` 和 `ReadError`。任何失败都不能作为同一照片的证据。成功仅表示读到了配对字段，媒体流和实况时间轨均未解码。

## 解析边界

- JPEG 从 SOI 开始遍历至首个 SOS，要求文件以 EOI 结束。仅处理一个 Exif APP1。TIFF 和 Apple MakerNote 分别识别 MM / II 字节序。偏移相对于各自头部，外部字段必须在其目录表之后。拒绝空 UUID、无终止符和重复字段。
- HEIC 支持主品牌 heic / heix，主图为 hvc1 或 grid。要求 pitm、iinf、iref 版本 0，infe 版本 2，唯一 Exif 项须通过 cdsc 指向主图。iloc 支持版本 0 / 1 的文件内单段 Exif，字段宽度 0、4 或 8 字节，长度非零，内容须落在 mdat 内部。暂不处理外部文件和分段 Exif。
- MOV 要求 qt 主品牌、非空 mdat 和唯一电影级 meta。支持带或不带版本字段的 meta。按 mdta 键表的一基索引查找 UTF-8 类型的 data。不会在视频载荷或轨道级标签中搜索标识。
- 偏移及文件大小上限为 2,147,483,647 字节。每层最多 4096 个 box，JPEG 最多检查 4096 个标记。解析器只检查定位所需结构，不保证整个文件符合格式标准。

## 可复现样本

[synthetic.heic](../fixtures/formats/synthetic.heic) 由仓库合成图转换而来。macOS 可在仓库根目录运行以下命令生成一个单独的测试文件。系统版本会影响输出字节，预期标识见 [expected.json](../fixtures/expected.json)。

```sh
mkdir -p _build/probe
sips -s format heic fixtures/original/IMG_001.JPG --out _build/probe/sample.heic
```

## 参考

实现为独立编写的 MoonBit 代码，未移植第三方库。设计参考 [Apple 实况配对说明](https://developer.apple.com/documentation/avfoundation/avcapturephotosettings/livephotomoviemetadata)、[QuickTime 文件格式](https://developer.apple.com/documentation/quicktime-file-format)、[美国国会图书馆 HEIF 说明](https://www.loc.gov/preservation/digital/formats/fdd/fdd000525.shtml) 和 [ExifTool 的 Apple 标签定义](https://github.com/exiftool/exiftool/blob/master/lib/Image/ExifTool/Apple.pm)。
