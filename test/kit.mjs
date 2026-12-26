// Exercise the exact folders that will be handed to a reviewer.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {appendFileSync,readFileSync,readdirSync} from 'node:fs';
import {join} from 'node:path';
import {directory} from '../scripts/build-kit.mjs';
import {coreLicense,coreNotice} from '../scripts/core-notices.mjs';

const expected = JSON.parse(readFileSync('fixtures/expected.json'));
const file = path => join(directory,path);
const list = path => readdirSync(file(path)).sort();
assert.deepEqual(list('.'),['LICENSE','LivePair.html','README.txt','fixtures','heic']);
assert.deepEqual(readFileSync(file('LivePair.html')),readFileSync('_build/LivePair.html'));
const html = readFileSync(file('LivePair.html'),'utf8');
const embedded = JSON.parse(html.match(/<script type="application\/json" id="assets">(.*?)<\/script>/s)[1]);
const license = readFileSync(file('LICENSE'),'utf8').replaceAll('\r\n','\n');
assert.match(license,/MIT License/);
assert.ok(coreLicense.length && coreNotice.length);
assert.equal(embedded.licenses,[license,'MoonBit Core',coreLicense,coreNotice].join('\n\n'));
for (const name of ['fixtures','heic']) assert.deepEqual(list(name),['backup','original']);
assert.deepEqual(list('fixtures/original'),expected.files.map(x=>x.source).sort());
assert.deepEqual(list('fixtures/backup'),[...new Set(expected.files.flatMap(x=>x.id_role_candidates))].sort());
assert.deepEqual(list('heic/original'),['image.heic','motion.mov']);
assert.deepEqual(list('heic/backup'),['grid.heic','moved.mov','other.jpg','other.mov','transcoded.mov']);
function scan(name,preview) {
  return JSON.parse(execFileSync(process.execPath,['_build/js/release/build/livepair.js',
    '--json','--preview',preview,file(name+'/original'),file(name+'/backup')]));
}
const demo = scan('fixtures','originals');
assert.equal(demo.audit.complete_byte_identical_pairs,expected.complete_byte_identical_pairs);
assert.equal(demo.audit.checklist.total_bytes,expected.checklist.total_bytes);
assert.deepEqual(demo.preview.lost_roles,['O3','O6']);
const {audit,preview} = scan('heic','B5');
const second = expected.kit_heic;
assert.equal(audit.original_pairs,second.original_pairs);
assert.equal(audit.complete_byte_identical_pairs,second.complete_byte_identical_pairs);
assert.deepEqual(audit.files.map(row => row.status),second.original_statuses);
assert.deepEqual(audit.backup_only_groups,second.backup_only_groups);
assert.equal(preview.decision,second.preview_B5);
assert.deepEqual(preview.unverified_backups,['B5']);
console.log('Verified both kit exercises and the exact offline HTML.');
if (process.env.GITHUB_ACTIONS === 'true' && process.env.GITHUB_OUTPUT) {
  appendFileSync(process.env.GITHUB_OUTPUT,'kit_dir='+directory+'\n');
}
