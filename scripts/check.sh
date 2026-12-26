#!/usr/bin/env bash
# Run from any directory. No network or third-party npm packages required.
set -euo pipefail
cd "$(dirname "$0")/.."

node -e 'if (process.versions.node.split(".")[0] !== "24" ||
            !require("node:fs").mkdtempDisposableSync) {
  console.error("LivePair checks require Node.js 24.x (at least 24.4.0)")
  process.exit(2)
}'
node --version
moon version --all --no-path
node - <<'JS'
const {execFileSync} = require('node:child_process');
const version = execFileSync('moonc', ['-v'], {encoding:'utf8'}).trim().split(/[+\s]/)[0];
const match = /^v?(\d+)\.(\d+)\.(\d+)(?:-(.+))?$/.exec(version);
const [,major,minor,patch,pre] = match ?? [];
if (!match || Number(major) < 1 ||
    (Number(major) === 1 && Number(minor) === 0 && Number(patch) === 0 &&
     pre && !/^rc[1-9]\d*$/.test(pre))) {
  throw Error('LivePair requires moonc >= 1.0.0-rc1, found '+version);
}
JS
moon fmt --check
moon check --deny-warn
moon test --deny-warn
moon test audit metadata report examples/memory --target wasm-gc --deny-warn
node scripts/coverage.mjs
moon run .
moon build --release --deny-warn
node --test test/cli.test.mjs
node scripts/benchmark.mjs --smoke
node --check web/app.js
node --check web/checklist.js
node --check scripts/record-demo.cjs
node --check scripts/build-release.mjs
node test/kit.mjs
