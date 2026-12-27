import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import fs from 'node:fs';
import test from 'node:test';

// Compare the RC number numerically. Build IDs and the release date do
// not affect ordering. Reject unrecognised versions instead of guessing.
function supported(version) {
  const match = /^v?(\d+)\.(\d+)\.(\d+)(?:-rc([1-9]\d*))?(?:\+[\w.-]+)?$/
    .exec(version.trim().split(/\s+/)[0]);
  if (!match) return false;
  const [,major,minor,patch,rc] = match;
  return Number(major) >= 1 && (Number(major) > 1 || Number(minor) > 0 ||
    Number(patch) > 0 || !rc || Number(rc) >= 3);
}

test('compiler floor distinguishes rc2, rc3, rc10 and stable releases', () => {
  for (const v of ['', 'unknown', '0.9.9', '1.0.0-beta', '1.0.0-rc1',
    'v1.0.0-rc2+ca74ebe6d (2026-12-04)', '1.0.0-rc3-dev']) {
    assert.equal(supported(v),false,v);
  }
  for (const v of ['v1.0.0-rc3+59b6157b9 (2026-12-22)', '1.0.0-rc10',
    '1.0.0', '1.0.1', '1.1.0', '2.0.0']) assert.equal(supported(v),true,v);
});

test('the active build uses moonc >= 1.0.0-rc3 and Node.js 24.4+ (24.x)', () => {
  assert.ok(process.versions.node.startsWith('24.') && fs.mkdtempDisposableSync,
    'LivePair checks require Node.js 24.x (at least 24.4.0)');
  const versions = execFileSync('moon',['version','--all','--json','--no-path'],
    {encoding:'utf8'});
  const compiler = JSON.parse(versions).items.find(item => item.name === 'moonc');
  assert.ok(supported(compiler?.version ?? ''),
    'LivePair requires moonc >= 1.0.0-rc3, found '+(compiler?.version ?? 'unknown')+
    '. Run moon upgrade and check moon version --all.');
});
