# LivePair

[简体中文](README.md) · [MoonBit example](https://github.com/Ksuserkqy/moonLivePair/blob/main/examples/memory/main.mbt) · [Reproduce v0.3.1](https://github.com/Ksuserkqy/moonLivePair/blob/v0.3.1/docs/verification.md) · [MIT](LICENSE)

Both folders contain six files. Only one of three Live Photo pairs has both of its original files in the backup. LivePair shows how a renamed movie, a replaced photo and a transcoded video lead to three different outcomes.

LivePair checks local exports in read-only mode. Keep your originals. Identical bytes do not establish that the media will play as a Live Photo or that two copies are on independent devices.

## Try the three synthetic pairs

Download [LivePair.html](https://github.com/Ksuserkqy/moonLivePair/releases/latest/download/LivePair.html) and open it offline in desktop Chrome. It includes all three demo pairs. You can also watch the [one-minute video](https://github.com/Ksuserkqy/moonLivePair/releases/latest/download/LivePair-demo.mp4). The interface and CLI messages are in Chinese.

For the folder exercises, extract `LivePair-v*.zip` from the [latest release](https://github.com/Ksuserkqy/moonLivePair/releases/latest). It includes the same page, two sets of synthetic folders, the video and a prebuilt CLI. With Node.js 24, run `node livepair.js --checklist` inside the extracted `LivePair` folder. To build from source, run `node scripts/build-kit.mjs` for the web demo and sample folders or `node scripts/build-web.mjs` for just the HTML file.

1. The demo initially previews removing all six source files. The last verified copies of `IMG_002.JPG` and `IMG_003.MOV` would be lost.
2. Click **清空选择** to clear the selection. Check B1, then B3. The first pair loses its last photo backup when both copies are excluded.
3. Click **拆分第 1 组** to exclude O1 and B6. Both roles still exist, but neither folder contains the complete pair.
4. Open **补备份清单** and click **模拟补齐并复核**. LivePair adds two synthetic copies in memory and rescans. All three pairs now have the original bytes, while pairs 1 and 3 still have multiple candidates. Click **还原样例** to reset.
5. Switch to **本地目录** and select [original](https://github.com/Ksuserkqy/moonLivePair/tree/main/fixtures/original/) and [backup](https://github.com/Ksuserkqy/moonLivePair/tree/main/fixtures/backup/). Click **开始核验** to scan. Names are hidden by default. Use **全选原件** and **导出 JSON** to verify that `preview.lost_roles` lists O3 and O6. The checklist can temporarily display paths without including them in anonymous exports.
6. In the kit, try `heic/original` and `heic/backup`. The movie was renamed and the 12-tile HEIC has different bytes. Search for L1 to see a separate backup-only group containing a photo and two movie variants.

The browser cannot reliably check hard links, overlapping roots or filesystem changes. Its report always requests review. For stronger file identity checks, run the CLI after the export has finished.

## Install the MoonBit library

Run `moon add Ksuserkqy/livepair@0.3.1` in a MoonBit project. The [Mooncakes module](https://mooncakes.io/docs/Ksuserkqy/livepair) contains three portable packages for JS, Wasm GC and Native. Import `Ksuserkqy/livepair/audit` and call `@audit.verify_bytes(originals, backups)` with two arrays of relative names and bytes. The result hides names by default. You can also import `Ksuserkqy/livepair/metadata` to parse a pairing identifier or `Ksuserkqy/livepair/report` for a read-only checklist.

Try the [standalone example](README.md#在-moonbit-项目中使用). With identical, truncated movies on both sides, it reports zero complete pairs and blocks the preview. The repository includes a [working example with synthetic HEIC and MOV data](https://github.com/Ksuserkqy/moonLivePair/blob/main/examples/memory/main.mbt).

## Run from source

Install [MoonBit](https://www.moonbitlang.com/download/) and Node.js 24.x (24.4 or later for the integration suite). LivePair requires **moonc 1.0.0-rc3 or newer**. Check the `moonc` line in `moon version --all`. Run `moon upgrade` if your compiler is too old.

```sh
git clone https://github.com/Ksuserkqy/moonLivePair.git
cd moonLivePair
moon run .
moon run . -- --json --preview O1,B6
moon run . -- --json fixtures/original fixtures/backup
moon run examples/memory --target wasm-gc
bash scripts/check.sh
```

The last command builds `_build/LivePair.html` and runs the offline checks. No npm packages are required for this step.

For your own exports, supply two disjoint directories. The CLI skips symlinks inside them. `--show-names` includes relative paths, so keep that output private. Use `--strict` to return 1 when review is needed. Invalid input or a detected change to the scan snapshot returns 2 without a report. Otherwise the command returns 0.

## Read the evidence

Open **补备份清单** or run `moon run . -- --checklist` for a read-only list of original roles to back up separately. In the demo O3 and O6 total 9,240 bytes. Their relative paths are already occupied by B3 and B5. Select a backup number to see where it belongs, or export the list as text. Keep existing versions and check again after backing up. A path warning never influences identity, and the absence of a warning does not establish that a path is free.

- The [metadata package](metadata/) reads Apple MakerNote tag 17 from supported JPEG and HEIC layouts and the QuickTime content identifier from movie-level metadata in MOV. It accepts a canonical nonzero UUID. Unknown layouts or failed reads require review.
- The [audit package](audit/) indexes candidates by identifier and role. Only one original still plus one original movie qualifies as a pair. Each role must have a byte-identical backup to count toward `complete_byte_identical_pairs`. Multiple candidates still require review.
- `unpaired_originals` lists source files left out of the pair count. Always read the top-level `review` flag. A preview can only return `block` or `review`. There is no delete operation.
- `recovery_clues` groups backups whose ID is known but whose original role is missing or duplicated. These files can help locate a lost counterpart. They are never counted as verified copies.
- `backup_only_groups` collects photos and movies sharing an ID absent from the original folder. Keep every version. A matching ID alone cannot prove byte identity.
- The parser checks HEIC dimensions, HEVC configuration references and whether all tiles cover the canvas. For classic MOV files it checks local video chunk ranges, time scales and the sum of sample durations against the media header. Unsupported structures require review. It does not decode media streams.
- The [embedded example](https://github.com/Ksuserkqy/moonLivePair/tree/main/examples/memory/) runs without Node APIs. CI exercises JS, Wasm GC and Native in debug and release modes on Linux, macOS and Windows. The macOS job also checks synthetic exports against ImageIO and AVFoundation. See the [benchmark script](https://github.com/Ksuserkqy/moonLivePair/blob/main/scripts/benchmark.mjs) for a reproducible last-byte difference test.

Single files are limited to 2,147,483,647 bytes. All public media are synthetic. The optional [Apple framework check](https://github.com/Ksuserkqy/moonLivePair/blob/main/test/AppleCheck.swift) covers selected metadata layouts. Compatibility across devices and playback remain unverified.

## License

LivePair is [MIT licensed](LICENSE). The [parser notes](metadata/README.md#参考) list the documentation and open source references used for this independent implementation. The offline page and full release include the license and notices from the matching MoonBit Core distribution.
