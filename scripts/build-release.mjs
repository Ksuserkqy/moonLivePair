// Build from the committed tree. No local scan results, ignored inputs, or
// recordings from a previous version can enter the output directory.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {appendFileSync, copyFileSync, mkdirSync, mkdtempDisposableSync, mkdtempSync,
  readdirSync, readFileSync, renameSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {delimiter, dirname, join, relative} from 'node:path';
import {fileURLToPath} from 'node:url';
import {coreLicense,coreNotice} from './core-notices.mjs';

const repo = fileURLToPath(new URL('..',import.meta.url));
const git = (...args) => execFileSync('git',args,{cwd:repo,maxBuffer:32*1024*1024});
const commit = git('rev-parse','HEAD').toString().trim();
const temp = mkdtempDisposableSync(join(tmpdir(),'livepair-release-'));
const env = {...process.env,
  NODE_PATH:[join(repo,'node_modules'),process.env.NODE_PATH].filter(Boolean).join(delimiter)};

try {
  const cwd = temp.path;
  const run = (exe,args,options={}) => execFileSync(exe,args,{cwd,env,stdio:'inherit',...options});
  const read = name => readFileSync(join(cwd,name),'utf8');
  run('tar',['-xf','-'],{stdio:['pipe','inherit','inherit'],input:git('archive',commit)});
  const version = read('moon.mod').match(/^version = "(\d+\.\d+\.\d+)"$/m)?.[1];
  assert.ok(version);
  console.log('Building LivePair v'+version+' from '+commit);
  run('bash',['scripts/check.sh']);
  const build = join(cwd,'_build');
  const kits = readdirSync(build).filter(name => name.startsWith('LivePair-demo-kit-'));
  assert.equal(kits.length,1);
  const bundle = join(build,'LivePair');
  renameSync(join(build,kits[0]),bundle);
  run(process.execPath,['scripts/record-demo.cjs']);
  assert.deepEqual(readFileSync(join(bundle,'LivePair.html')),readFileSync(join(build,'LivePair.html')));

  const video = 'LivePair-demo.mp4';
  const probe = JSON.parse(run('ffprobe',['-v','error','-show_streams','-of','json',join(build,video)],
    {stdio:['ignore','pipe','inherit']}));
  assert.equal(probe.streams.length,1);
  const {codec_name,width,height,nb_frames,duration,r_frame_rate} = probe.streams[0];
  assert.deepEqual([codec_name,width,height,Number(nb_frames),Number(duration),r_frame_rate],
    ['h264',1920,1080,1440,60,'24/1']);
  run('ffmpeg',['-v','error','-xerror','-i',join(build,video),'-f','null','-']);
  copyFileSync(join(build,video),join(bundle,video));
  copyFileSync(join(build,'js/release/build/livepair.js'),join(bundle,'livepair.js'));
  for (const file of ['expected.json','formats/synthetic.heic','formats/avfoundation.MOV',
    'grid/synthetic-grid.heic']) {
    const dest = join(bundle,'fixtures',file);
    mkdirSync(dirname(dest),{recursive:true});
    copyFileSync(join(cwd,'fixtures',file),dest);
  }
  writeFileSync(join(bundle,'MoonBit-Core-LICENSE'),coreLicense);
  writeFileSync(join(bundle,'MoonBit-Core-NOTICE'),coreNotice);
  appendFileSync(join(bundle,'README.txt'),'\n'+read('docs/kit-cli.txt')+
    '\nLivePair v'+version+'\nhttps://github.com/Ksuserkqy/moonLivePair/tree/'+commit+'\n');

  const zip = 'LivePair-v'+version+'.zip';
  run('zip',['-X','-q','-r',zip,'LivePair'],{cwd:build});
  run('unzip',['-q',join(build,zip),'-d','unpacked']);
  const unpacked = join(cwd,'unpacked','LivePair');
  for (const name of readdirSync(bundle,{recursive:true,withFileTypes:true})) {
    if (name.isDirectory()) continue;
    assert.ok(name.isFile());
    const original = join(name.parentPath,name.name);
    assert.deepEqual(readFileSync(original),readFileSync(join(unpacked,relative(bundle,original))));
  }
  run(process.execPath,['test/browser.cjs'],{env:{...env,LIVEPAIR_KIT_DIR:unpacked}});
  const demo = JSON.parse(run(process.execPath,['livepair.js','--json','--preview','originals'],
    {cwd:unpacked,stdio:['ignore','pipe','inherit']}));
  assert.equal(demo.audit.complete_byte_identical_pairs,1);
  assert.equal(demo.preview.decision,'block');

  mkdirSync(join(repo,'_build'),{recursive:true});
  const out = mkdtempSync(join(repo,'_build','release-v'+version+'-'));
  const sums = ['LivePair.html',video,zip].map(file => {
    const data = readFileSync(join(build,file));
    writeFileSync(join(out,file),data);
    return createHash('sha256').update(data).digest('hex')+'  '+file+'\n';
  });
  writeFileSync(join(out,'SHA256SUMS.txt'),sums.join(''));
  console.log('Verified release files in '+out);
} finally {
  temp.remove();
}
