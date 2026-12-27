#!/usr/bin/env bash
# Run from any directory. No network or third-party npm packages required.
set -euo pipefail
cd "$(dirname "$0")/.."

node --version
moon version --all --no-path
node --test test/toolchain.test.mjs
moon fmt --check
moon check --deny-warn
moon test --deny-warn
moon test --target wasm-gc --deny-warn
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
