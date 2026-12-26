// Build one self-contained, offline HTML file without npm dependencies.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

process.chdir(fileURLToPath(new URL('..', import.meta.url)));
execFileSync('moon', ['build','--release','--deny-warn','web/worker'], {stdio:'inherit'});

const read = path => readFileSync(path, 'utf8').replaceAll('\r\n','\n');
const assets = {worker:read('_build/js/release/build/web/worker/worker.js')};
const fixtureDigest = createHash('sha256');
// Only embed the 12 reviewed synthetic files. Never traverse local directories.
for (const side of ['original','backup']) {
  const labels = ['IMG_001.JPG','IMG_001.MOV','IMG_002.JPG','IMG_002.MOV','IMG_003.JPG','IMG_003.MOV'];
  if (side === 'backup') labels[3] = 'renamed.MOV';
  assets[side] = labels.sort().map(label => {
    const bytes = readFileSync('fixtures/' + side + '/' + label);
    fixtureDigest.update(bytes);
    return {label, data:bytes.toString('base64')};
  });
}
if (fixtureDigest.digest('hex') !== '4f4579c5b5fe5e8d274f0fe2437cf6668fef8dc82f6e72381ad286eccb50d720') {
  throw Error('Demo media differ from reviewed fixtures. Refusing to embed files.');
}
const core = join(process.env.MOON_HOME || join(homedir(),'.moon'),'lib','core');
assets.licenses = [read('LICENSE'),'MoonBit Core',read(join(core,'LICENSE')),
  read(join(core,'NOTICE'))].join('\n\n');
const css = read('web/style.css');
const js = [read('web/app.js'),read('web/checklist.js')].join('\n');
const digest = text => 'sha256-' + createHash('sha256').update(text).digest('base64');
const output = read('web/index.html')
  .replace('STYLE_HASH',digest(css)).replace('SCRIPT_HASH',digest(js))
  .replace('/* STYLE */', () => css)
  .replace('/* APP */', () => js)
  .replace('/* ASSETS */', () => JSON.stringify(assets).replaceAll('<','\\u003c'));
writeFileSync('_build/LivePair.html',output);
console.log('Offline demo ready in _build/LivePair.html');

// The kit reuses these exact bytes, including the reviewed demo payload.
export {assets,output};
