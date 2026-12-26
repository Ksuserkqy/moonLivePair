// Local only. The Coveralls file is a reporting format, never an upload.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {appendFileSync, mkdirSync, mkdtempDisposableSync, readdirSync, readFileSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

process.chdir(fileURLToPath(new URL('..', import.meta.url)));
mkdirSync('_build', {recursive:true});
const folder = mkdtempDisposableSync('_build/coverage-');
const minimum = 95;
const rows = [];
try {
  // "coverage analyze" discovers old traces elsewhere under the project,
  // even with a fresh target. Give the reporter only this run's inputs.
  const output = join(folder.path, 'lines.json');
  execFileSync('moon', ['test','--target','js','--enable-coverage','--deny-warn',
    '--target-dir',folder.path], {stdio:'inherit'});
  const entries = readdirSync(folder.path, {recursive:true});
  const traces = entries.filter(name => name.endsWith('.trace.source'));
  const logs = entries.filter(name => /^moonbit_coverage_.*\.txt$/.test(name));
  assert.ok(logs.length && traces.length, 'Missing coverage inputs');
  execFileSync('moon', ['coverage','report','-f','coveralls','-o',output,
    ...logs.flatMap(name => ['-t', join(folder.path,name)]),
    ...traces.map(name => join(folder.path,name))], {stdio:'inherit'});
  const {source_files: files} = JSON.parse(readFileSync(output, 'utf8'));
  for (const pkg of ['audit','metadata','report']) {
    const expected = readdirSync(pkg)
      .filter(name => name.endsWith('.mbt') && !/_(wb)?test\.mbt$/.test(name))
      .map(name => pkg+'/'+name).sort();
    const actual = files.filter(file => file.name.startsWith(pkg+'/'));
    assert.deepEqual(actual.map(file => file.name).sort(), expected,
      'Missing or unexpected coverage sources for '+pkg);
    // null marks a non-instrumented line. A zero is an actual miss.
    const lines = actual.flatMap(file => file.coverage.filter(n => n !== null));
    assert.ok(lines.length > 0 && lines.every(n => Number.isInteger(n) && n >= 0));
    const hit = lines.filter(n => n > 0).length;
    const percentage = 100 * hit / lines.length;
    rows.push({pkg, hit, count:lines.length, percentage});
    console.log(`Coverage ${pkg}: ${hit}/${lines.length} lines (${percentage.toFixed(2)}%)`);
  }
  if (process.env.GITHUB_STEP_SUMMARY) {
    const table = rows.map(({pkg,hit,count,percentage}) =>
      `| ${pkg} | ${hit}/${count} | ${percentage.toFixed(2)}% |`);
    appendFileSync(process.env.GITHUB_STEP_SUMMARY,
      ['### MoonBit library line coverage', '', '| Package | Lines hit | Coverage |',
        '| --- | ---: | ---: |', ...table, ''].join('\n'));
  }
  for (const {pkg,percentage} of rows) {
    assert.ok(percentage >= minimum, pkg+' line coverage below '+minimum+'%');
  }
} finally {
  folder.remove();
}
