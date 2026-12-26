// End-to-end benchmark with deterministic synthetic fixtures, including
// a check that accepting an exact copy still reads both files to the end.
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

process.chdir(fileURLToPath(new URL('..',import.meta.url)));
execFileSync('moon',['build','--release','--deny-warn'],{stdio:'ignore'});
const small = process.argv.includes('--smoke');
const groups = small ? 30 : 1000;
const movieSize = (small ? 2 : 128) * 1024 * 1024;
const photoSize = 1024 * 1024;
const photoGroups = small ? 2 : 32;
const iterations = small ? 1 : 5;
const template = name => fs.readFileSync('fixtures/original/IMG_001.'+name);
const photo = template('JPG'), movie = template('MOV');
const expected = JSON.parse(fs.readFileSync('fixtures/expected.json'));
const id = expected.files[0].id;

function unique(bytes,i) {
  const result = Buffer.from(bytes);
  const start = result.indexOf(id);
  assert.notEqual(start,-1);
  assert.equal(result.lastIndexOf(id),start);
  result.write(id.slice(0,24)+(i+1).toString(16).padStart(12,'0'),start,'ascii');
  return result;
}

// The instrumentation runs in a fresh CLI child. Count positioned file
// reads only and capture the operating system's process peak RSS in KiB.
const probe = `
  import fs from "node:fs";
  const read = fs.readSync;
  let bytes = 0, maxRequest = 0;
  fs.readSync = function(...args) {
    const n = read(...args);
    if (typeof args[4] === 'number') {
      bytes += n;
      maxRequest = Math.max(maxRequest,args[3]);
    }
    return n;
  };
  process.on('exit', () => {
    fs.writeSync(2,JSON.stringify({bytes,maxRequest,maxRSS:process.resourceUsage().maxRSS}));
  });`;
const preload = 'data:text/javascript,'+encodeURIComponent(probe);

function measure(label,paths,pairs,exact,minBytes,metadataBudget) {
  const observations = [];
  for (let i=0;i<iterations;i++) {
    const start = performance.now();
    const child = spawnSync(process.execPath,[
      '--import',preload,'_build/js/release/build/livepair.js','--json',...paths,
    ],{encoding:'utf8',maxBuffer:16*1024*1024,timeout:120000});
    const ms = Math.round(performance.now()-start);
    assert.ifError(child.error);
    assert.equal(child.status,0,child.stderr);
    const {audit} = JSON.parse(child.stdout);
    assert.equal(audit.original_files,2*pairs);
    assert.equal(audit.backup_files,2*pairs);
    assert.equal(audit.original_pairs,pairs);
    assert.equal(audit.complete_byte_identical_pairs,exact);
    assert.equal(audit.review,pairs!==exact);
    if (!exact) {
      const changed = audit.files.find(row => row.movie);
      assert.equal(changed.status,'bytes_changed');
      assert.equal(changed.id_role_candidates.length,1);
      assert.equal(changed.exact_copies.length,0);
    }
    const stats = JSON.parse(child.stderr);
    assert.ok(stats.maxRequest<=262144);
    assert.ok(stats.bytes>=minBytes);
    // Guard the current fixture layout in CI. Leave the full benchmark
    // usable on the pre-optimization commit for a reproducible comparison.
    if (small) {
      assert.ok(stats.bytes<=minBytes+metadataBudget,label+': duplicate header reads');
    }
    observations.push({ms,...stats});
  }
  const medianMs = observations.map(x=>x.ms).sort((a,b)=>a-b)[Math.floor(iterations/2)];
  const peakMiB = Math.round(Math.max(...observations.map(x=>x.maxRSS))/1024*10)/10;
  console.log(JSON.stringify({label,pairs,exact,medianMs,peakMiB,observations}));
}

function directories(root,prefix) {
  const paths = ['left','right'].map(s => join(root,prefix+'-'+s));
  for(const dir of paths) fs.mkdirSync(dir);
  return paths;
}

function paddedMovie(path,lastByte) {
  // Add a size-to-EOF QuickTime free box. The sparse region is zero-filled
  // logically. No large Buffer is needed to synthesize the inputs.
  const fd = fs.openSync(path,'wx');
  try {
    fs.writeSync(fd,movie);
    fs.writeSync(fd,Buffer.from([0,0,0,0,102,114,101,101]));
    fs.writeSync(fd,Buffer.from([lastByte]),0,1,movieSize-1);
  } finally { fs.closeSync(fd); }
}

const temp = fs.mkdtempDisposableSync(join(os.tmpdir(),'livepair-benchmark-'));
try {
  console.log(JSON.stringify({node:process.version,platform:process.platform,arch:process.arch,
    cpu:os.cpus()[0].model,iterations,groups,movieSize,photoGroups,photoSize}));
  const many = directories(temp.path,'many');
  for (let i=0;i<groups;i++) {
    const still = unique(photo,i), clip = unique(movie,i);
    for (const [side,dir] of many.entries()) {
      const base = side === 0 ? 'src-'+i : 'copy-'+(groups-i);
      fs.writeFileSync(join(dir,base+'.jpg'),still);
      fs.writeFileSync(join(dir,base+'.mov'),clip);
    }
  }
  const tinyBytes = groups*2*(photo.length+movie.length);
  measure('renamed',many,groups,groups,tinyBytes,tinyBytes);
  // Extend the entropy region of an existing synthetic JPEG, keeping the
  // terminal marker and Exif. These files are for I/O tests, not decoding.
  const largePhotos = directories(temp.path,'large-photo');
  const paddedPhoto = Buffer.concat([photo.subarray(0,-2),
    Buffer.alloc(photoSize-photo.length,0x2a),photo.subarray(-2)]);
  for (let i=0;i<photoGroups;i++) {
    const still = unique(paddedPhoto,i), clip = unique(movie,i);
    for (const dir of largePhotos) {
      fs.writeFileSync(join(dir,i+'.jpg'),still);
      fs.writeFileSync(join(dir,i+'.mov'),clip);
    }
  }
  measure('large-photo',largePhotos,photoGroups,photoGroups,
    2*photoGroups*(photoSize+movie.length),2*photoGroups*(16384+2+movie.length));
  for (const edit of [false,true]) {
    const label = edit ? 'last-byte-changed' : 'large-identical';
    const dirs = directories(temp.path,label);
    for (const [side,dir] of dirs.entries()) {
      fs.writeFileSync(join(dir,'input.jpg'),photo);
      paddedMovie(join(dir,'input.mov'),edit ? side : 0);
    }
    measure(label,dirs,1,edit ? 0 : 1,2*(photo.length+movieSize),2*(photo.length+16384));
  }
} finally { temp.remove(); }
