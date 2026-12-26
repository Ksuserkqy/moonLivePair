// Stage a fresh, self-contained directory for the GitHub artifact. No
// directory walk or copy of an existing build can admit extra local files.
import {createHash} from 'node:crypto';
import {mkdirSync, mkdtempSync, readFileSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {assets,output} from './build-web.mjs';

const media = ['formats/synthetic.heic','formats/avfoundation.MOV','grid/synthetic-grid.heic']
  .map(path => readFileSync('fixtures/'+path));
const digest = createHash('sha256');
for (const bytes of media) digest.update(bytes);
if (digest.digest('hex') !== '4dce37e7aa7844c053d0b576354406cd4950deed42d1f199149911269472f771') {
  throw Error('Unexpected HEIC or MOV fixture. Refusing to include it in the demo kit.');
}
const [still,movie,grid] = media;
export const directory = mkdtempSync('_build/LivePair-demo-kit-');
function write(name,data) {
  const path = join(directory,name);
  mkdirSync(dirname(path),{recursive:true});
  writeFileSync(path,data,{flag:'wx'});
}
write('LivePair.html',output);
write('LICENSE',readFileSync('LICENSE'));
write('README.txt',readFileSync('docs/kit.txt'));
const copies = new Map();
for (const side of ['original','backup']) {
  for (const {label,data} of assets[side]) {
    const path = side+'/'+label;
    const bytes = Buffer.from(data,'base64');
    copies.set(path,bytes);
    write('fixtures/'+path,bytes);
  }
}
// A second exercise includes the same MOV under another name, a different
// HEIC with the same identifier, and a backup-only group with two movies.
write('heic/original/image.heic',still);
write('heic/original/motion.mov',movie);
write('heic/backup/grid.heic',grid);
write('heic/backup/moved.mov',movie);
write('heic/backup/other.jpg',copies.get('original/IMG_003.JPG'));
write('heic/backup/other.mov',copies.get('original/IMG_003.MOV'));
write('heic/backup/transcoded.mov',copies.get('backup/IMG_003.MOV'));
console.log('Offline kit ready in '+directory);
