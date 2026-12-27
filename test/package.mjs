// Exercise published interfaces from a separate module. The default mode
// resolves the extracted package locally, even on a machine without a login.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {copyFileSync, lstatSync, mkdirSync, mkdtempDisposableSync, readdirSync,
  readFileSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

process.chdir(fileURLToPath(new URL('..', import.meta.url)));
const args = process.argv.slice(2);
assert.ok(args.every(arg => ['--native','--registry'].includes(arg)));
const targets = args.includes('--native') ? ['js','wasm-gc','native'] : ['js','wasm-gc'];
const read = path => readFileSync(path, 'utf8').replaceAll('\r\n','\n');
const mod = read('moon.mod');
const name = 'Ksuserkqy/livepair';
const version = mod.match(/^version = "(\d+\.\d+\.\d+)"$/m)?.[1];
assert.ok(version && mod.includes(`name = "${name}"`));
assert.ok(mod.includes('license = "MIT"'));
const reference = name+'@'+version;
for (const file of ['README.md','README.en.md','docs/verification.md']) {
  const commands = read(file).match(/moon add Ksuserkqy\/livepair@[^\s`]+/g) ?? [];
  assert.ok(commands.length && commands.every(command => command === 'moon add '+reference),
    'Check the install commands in '+file);
}
const libraries = ['audit','metadata','report'];
const moon = (cwd,...args) => execFileSync('moon',args,
  {cwd,encoding:'utf8',stdio:['ignore','pipe','inherit']}).trim();

function checkArchive(dir) {
  moon('.', 'package');
  const archive = '_build/publish/'+name.replace('/','-')+'-'+version+'.zip';
  const entries = execFileSync('unzip', ['-Z1',archive], {encoding:'utf8'}).trim().split('\n');
  const expected = ['moon.mod','README.md','README.en.md','LICENSE'];
  for (const pkg of libraries) {
    for (const file of readdirSync(pkg)) {
      if (/^(moon\.pkg|README(\.mbt)?\.md|pkg\.generated\.mbti|[\w-]+\.mbt)$/.test(file)) {
        expected.push(pkg+'/'+file);
      }
    }
  }
  assert.deepEqual(entries.sort(),expected.sort(),'Review library contents and .moonignore');
  execFileSync('unzip',['-q',archive,'-d',dir]);
  for (const entry of entries) {
    const path = join(dir,entry);
    assert.ok(lstatSync(path).isFile());
    assert.deepEqual(readFileSync(path),readFileSync(entry),entry);
  }
  // Build docs and run the tests in the exact files users will receive.
  moon(dir,'test','--deny-warn');
  moon(dir,'doc');
  for (const pkg of libraries) {
    const docs = join(dir,'_build/doc',name,pkg,'members.md');
    assert.ok(read(docs).includes(pkg), 'Missing public docs for '+pkg);
  }
  console.log('Verified '+entries.length+' library files and generated documentation.');
}

function runConsumer(folder) {
  const app = join(folder,'consumer');
  mkdirSync(app);
  const manifest = 'name = "demo/backup_check"\nversion = "0.1.0"\n';
  if (args.includes('--registry')) {
    writeFileSync(join(app,'moon.mod'),manifest);
    moon(app,'add',reference);
    assert.ok(read(join(app,'moon.mod')).includes(reference));
  } else {
    checkArchive(join(folder,'lib'));
    writeFileSync(join(folder,'moon.work'),'members = ["lib", "consumer"]\n');
    writeFileSync(join(app,'moon.mod'),manifest+`import { "${reference}" }\n`);
  }

  const example = read('README.md').split('## 在 MoonBit 项目中使用')[1].split('\n## ')[0];
  const blocks = [...example.matchAll(/^```moonbit\n([\s\S]+?)^```$/gm)];
  assert.equal(blocks.length,2);
  writeFileSync(join(app,'moon.pkg'),blocks[0][1]);
  writeFileSync(join(app,'main.mbt'),blocks[1][1]);
  const expected = example.match(/^```text\n([\s\S]+?)^```$/m)[1].trim();

  // The synthetic inputs are local to the consumer. Leave the library
  // imports intact so all three packages come from the dependency.
  mkdirSync(join(app,'memory'));
  copyFileSync('examples/memory/main.mbt',join(app,'memory','main.mbt'));
  writeFileSync(join(app,'memory','moon.pkg'), read('examples/memory/moon.pkg')
    .replace(name+'/test/media','demo/backup_check/test/media'));
  const media = join(app,'test','media');
  mkdirSync(media,{recursive:true});
  for (const file of ['samples.mbt','pairing_wbtest.mbt','metadata_wbtest.mbt',
    'timing_wbtest.mbt','moon.pkg']) {
    copyFileSync('test/media/'+file,join(media,file));
  }
  for (const file of ['formats/synthetic.heic','formats/avfoundation.MOV',
    'grid/synthetic-grid.heic','original/IMG_001.JPG']) {
    const dest = join(app,'fixtures',file);
    mkdirSync(dirname(dest),{recursive:true});
    copyFileSync('fixtures/'+file,dest);
  }
  const output = read('audit/README.mbt.md').match(/^```text\n([\s\S]+?)^```$/m)[1].trim();
  for (const target of targets) {
    assert.equal(moon(app,'run','.','--target',target),expected);
    assert.equal(moon(app,'run','memory','--target',target),output);
    console.log('Verified '+reference+' README and embedded examples on '+target+'.');
  }
  // Re-run the actual media regressions through the public dependency.
  const tests = moon(app,'test','test/media','--target',targets.join(','),'--deny-warn');
  console.log(tests);
}

const temp = mkdtempDisposableSync(join(tmpdir(),'livepair-consumer-'));
try {
  runConsumer(temp.path);
} finally {
  temp.remove();
}
