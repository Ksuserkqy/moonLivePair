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
moon fmt --check
moon check --deny-warn
moon test --deny-warn
moon test audit metadata examples/memory --target wasm-gc --deny-warn
moon run .
moon build --release
node --test test/cli.test.mjs
node scripts/benchmark.mjs --smoke
node --check web/app.js
node --check web/checklist.js
node --check scripts/record-demo.cjs
node scripts/build-web.mjs
