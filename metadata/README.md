# LivePair metadata

纯 MoonBit 包，无文件系统依赖。可在同一模块中导入 `Ksuserkqy/livepair/metadata`，调用 `@metadata.parse(Heic, bytes)`。已有随机读取器时使用 `parse_ranges(format, size, read)`。回调接收从文件头起算的偏移和字节数，需要返回对应的 `BytesView`。短读会产生 `ReadError`。

成功时得到小写、带连字符的 UUID。失败时区分 `MissingIdentifier`、`Malformed`、`Unsupported`、`Ambiguous` 和 `ReadError`。任何失败都不能作为同一照片的证据。成功仅表示读到了配对字段，媒体流和实况时间轨均未解码。

## 解析边界

- JPEG 从 SOI 开始遍历至首个 SOS，要求尺寸非零的 SOF0 / SOF1 / SOF2 和文件末尾的 EOI。[帧与首个扫描头](jpeg.mbt)检查采样精度、分量编号及顺序、采样因子、表选择范围和首轮扫描参数。编号允许不连续。渐进式图像只检查首个直流扫描，未解码图像或检查后续扫描。
- JPEG 仅处理一个 Exif APP1。TIFF 和 Apple MakerNote 分别识别 MM / II 字节序。偏移相对于各自头部，外部字段必须在其目录表之后。拒绝空 UUID、无终止符和重复字段。
- HEIC 支持主品牌 heic / heix，主图为 hvc1 或 grid。要求 pitm、iinf、iref 版本 0，infe 版本 2，唯一 Exif 项须通过 cdsc 指向主图。iloc 版本 0 / 1 支持 0、4 或 8 字节宽的字段。Exif、主图和图块都需要非空单段，彼此不得重叠。Exif 和图块位于 mdat 内，主图也可使用 idat。暂不处理外部引用或分段项目。
- [图像属性](properties.mbt)从单个 iprp 的 ipma 关联表读取主图和图块在 ipco 中的属性。支持 16 / 32 位项目编号和 7 / 15 位属性索引，最多 4,096 条关联记录。每项都须关联唯一的非零 ispe 尺寸。每个 hvc1 项须关联一份版本 1 的 hvcC，检查配置数组与单元边界，每份最多 4,096 个单元。未验证参数集的编码内容。
- [网格主图](grid.mbt)只支持版本 0 和 16 或 32 位非零输出尺寸。输出须与主图 ispe 一致。检查行列数与主图 dimg 引用数量，每个引用必须对应唯一、无保护的 hvc1 项，并且能在 iloc 定位。要求图块等大，最右列和最下行可裁边。例如 4 列各宽 399 像素，合计无法覆盖 1,600 像素的画面。即使两份数据完全一致，也会要求复核。未解码 HEVC 位流或核对每块像素。
- MOV 要求 qt 主品牌、非空 mdat、带 vide 处理器的轨道和唯一电影级 meta。支持带或不带版本字段的 meta。按 mdta 键表的一基索引查找 UTF-8 类型的 data。不会在视频载荷或轨道级标签中搜索标识。
- [时间字段](timing.mbt)检查电影头 mvhd 和各视频媒体头 mdhd 的时间基准与时长，支持版本 0 / 1，要求时长已知、非零且小于 2⁵² 个时间单位。使用 64 位整数累计 stts 中各段的采样数乘以间隔，须等于对应 mdhd 的时长。允许变帧率与单段零间隔。剪辑会改变电影播放时间，因此不要求 mvhd 和 mdhd 的时长相同。
- [视频轨检查](chunks.mbt)要求非分片的本地视频。检查 stsd 帧尺寸及指向当前文件的 url 或 alis 数据引用。stsc 和 stts 的采样数要与 stsz 一致，支持固定或逐帧大小。用 stco 或 co64 的偏移计算每一块视频的范围，要求各块都在 mdat 内且互不重叠。单个文件最多检查 65,536 个视频块、1,048,576 个视频采样。分片、外部数据引用和超限布局需要复核。不会解码视频、检查音频采样或验证实况时间轨。
- 偏移及文件大小上限为 2,147,483,647 字节。每层最多 4096 个 box，JPEG 最多检查 4096 个标记。解析器只检查定位所需结构，不保证整个文件符合格式标准。

## 可复现样本

[synthetic.heic](https://github.com/Ksuserkqy/moonLivePair/blob/main/fixtures/formats/synthetic.heic) 由仓库合成图转换而来。macOS 可在仓库根目录运行以下命令生成一个单独的测试文件。系统版本会影响输出字节，预期标识见 [expected.json](https://github.com/Ksuserkqy/moonLivePair/blob/main/fixtures/expected.json)。

```sh
mkdir -p _build/probe
sips -s format heic fixtures/original/IMG_001.JPG --out _build/probe/sample.heic
sips -s format heic --resampleHeightWidth 1080 1600 fixtures/original/IMG_001.JPG --out _build/probe/large.heic
```

第二条转换在本机生成了 [3 行 4 列的网格 HEIC](https://github.com/Ksuserkqy/moonLivePair/blob/main/fixtures/grid/synthetic-grid.heic)。主图描述符位于 idat，12 个图块分布在 mdat 中。其他系统版本可能选择不同编码布局。[跨后端测试](https://github.com/Ksuserkqy/moonLivePair/blob/main/test/media/pairing_wbtest.mbt)使用仓库固定样本，在保留 Exif 和文件长度的情况下逐项改变图块引用、尺寸、偏移和长度。即使两端都有相同的结构异常，核验也不应确认完整。

## 与 Apple 框架交叉核对

[avfoundation.MOV](https://github.com/Ksuserkqy/moonLivePair/blob/main/fixtures/formats/avfoundation.MOV) 使用 AVAssetExportSession 重新封装合成视频，显式写入第 1 组的标识。文件的主元数据位于 `moov/meta`。这对 HEIC 和 MOV 组成独立的格式回归样例，不改变原始与备份目录的数量。

在 macOS 15 及以上且有 Swift 工具链时，可选运行以下检查。Swift 只用于测试，不参与应用解析。

```sh
moon build --release
node test/apple-check.mjs
```

[系统框架测试](https://github.com/Ksuserkqy/moonLivePair/blob/main/test/AppleCheck.swift) 通过 ImageIO 读取原 JPG 和两种 HEIC 的 MakerApple 17，检查网格图像的 1600 × 1080 尺寸，再通过 AVFoundation 读取新 MOV 和临时重新导出的 MOV。随后用 LivePair 确认这对文件改名后仍能找到相同字节，替换为未重新导出的 JPG 和 MOV 则只能找到同标识候选。所有临时文件均来自仓库中的合成样例。

本机 macOS 27.3 的 AVFoundation 未把原样例 `moov/udta/meta` 中的标识作为 QuickTime 元数据返回。ffprobe 和 LivePair 可以读到该字段。AVFoundation 能读取重新导出后的 `moov/meta` 布局。这是配对字段与系统兼容性需要分别验证的一个实例，不代表设备拍摄或照片应用回放测试。

## 视频损坏回归

[内存测试](https://github.com/Ksuserkqy/moonLivePair/blob/main/test/media/pairing_wbtest.mbt)以合成的 Apple 导出视频为基础，在不改变配对标识、轨道类型和文件长度的情况下构造 19 个异常变体。例如把第二块的起点前移到第一块内，或后移一字节使它跨出媒体区间。即使原件与备份共享同一个异常，程序也不会认定这一组完整。

[CLI 测试](https://github.com/Ksuserkqy/moonLivePair/blob/main/test/cli.test.mjs)另外重组采样表，覆盖 64 位偏移、固定大小和冲突偏移表。有效索引只能证明视频块的位置有对应字节，无法判断这些字节能否解码或进行实况播放。

[时间回归](https://github.com/Ksuserkqy/moonLivePair/blob/main/test/media/timing_wbtest.mbt)保留视频内容和配对字段，只改变时钟和采样间隔。合成导出中，3 个采样各占 4,096 个时间单位，最后 1 个占 12,288，合计 24,576。最后一项即使只多 1 个时间单位，也会与媒体头矛盾。另有 2³² 个时间单位的有效长轨测试，防止截断为零。

## 参考

JPEG 帧与扫描头的字段约束参考 [ITU-T T.81 附录 B 第 2.2 和 2.3 节](https://www.w3.org/Graphics/JPEG/itu-t81.pdf#page=39)。[内存回归](https://github.com/Ksuserkqy/moonLivePair/blob/main/test/media/pairing_wbtest.mbt)逐项改动合成 JPEG 的帧头或扫描头，保留 Exif 和文件长度。两端共用同一个异常时也不会把该组计为完整。

实现为独立编写的 MoonBit 代码，未移植第三方库。设计参考 [Apple 实况配对说明](https://developer.apple.com/documentation/avfoundation/avcapturephotosettings/livephotomoviemetadata)、[QuickTime 文件格式](https://developer.apple.com/documentation/quicktime-file-format)、[美国国会图书馆 HEIF 说明](https://www.loc.gov/preservation/digital/formats/fdd/fdd000525.shtml) 和 [ExifTool 的 Apple 标签定义](https://github.com/exiftool/exiftool/blob/master/lib/Image/ExifTool/Apple.pm)。网格字段布局另对照了 [libheif 分块图像说明](https://github.com/strukturag/libheif/wiki/Reading-and-Writing-Tiled-Images)及其[网格描述符读取](https://github.com/strukturag/libheif/blob/master/libheif/image-items/grid.cc)。

图像属性参考 [MP4 注册表](https://mp4ra.org/registered-types/item-properties) 和 [OGC 对共享属性与图块的说明](https://docs.ogc.org/per/24-038r1.html)。关联索引和配置数组的布局分别对照 ISO/IEC 14496-12 的 ItemPropertyAssociationBox 与 ISO/IEC 14496-15 的 HEVCDecoderConfigurationRecord。

QuickTime 采样表参考 Apple 的[采样与块映射](https://developer.apple.com/documentation/quicktime-file-format/sample-to-chunk_atom)、[块偏移表](https://developer.apple.com/documentation/quicktime-file-format/chunk_offset_atom)、[媒体头](https://developer.apple.com/documentation/quicktime-file-format/media_header_atom)、[采样时间表](https://developer.apple.com/documentation/quicktime-file-format/time-to-sample_atom)和[文件格式手册](https://developer.apple.com/standards/qtff-2001.pdf)的 Data Reference Atoms 一节。
