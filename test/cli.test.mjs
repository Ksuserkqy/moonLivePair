import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import test from 'node:test';

const cli = '_build/js/release/build/livepair.js';
const fixture = name => fs.readFileSync(join('fixtures', name));
const expected = JSON.parse(fixture('expected.json'));
const jpg = fixture('original/IMG_001.JPG');
const mov = fixture('original/IMG_001.MOV');
const heic = fixture(expected.format_cases[0].path);

function run(args, code = 0, setup = '') {
  const preload = setup ? ['--import', 'data:text/javascript,' + encodeURIComponent(setup)] : [];
  const child = spawnSync(process.execPath, [...preload, cli, ...args], {
    encoding: 'utf8', timeout: 15000,
  });
  assert.ifError(child.error);
  assert.equal(child.status, code, child.stderr);
  return child;
}

function folders(t) {
  const temp = fs.mkdtempDisposableSync(join(tmpdir(), 'livepair-test-'));
  t.after(() => temp.remove());
  const paths = ['original', 'backup'].map(side => join(temp.path, side));
  for (const p of paths) fs.mkdirSync(p);
  return paths;
}

function scan(paths, exit, setup) {
  return JSON.parse(run(['--strict', '--json', ...paths], exit, setup).stdout);
}

test('matching copies of an invalid JPEG scan are not an intact backup', t => {
  const paths = folders(t);
  const bad = Buffer.from(jpg);
  assert.equal(bad.readUInt16BE(821), 0xffda);
  bad[826] = 4; // The scan references a component missing from the frame.
  for (const path of paths) {
    fs.writeFileSync(join(path, 'image.jpg'), bad);
    fs.writeFileSync(join(path, 'image.mov'), mov);
  }
  const result = scan(paths, 1);
  assert.equal(result.review, true);
  assert.equal(result.audit.original_pairs, 0);
  assert.equal(result.audit.complete_byte_identical_pairs, 0);
  assert.equal(result.audit.files[0].status, 'malformed');
  assert.deepEqual(result.audit.unresolved_backup, [{name:'B1', status:'malformed'}]);
  assert.deepEqual(result.audit.unpaired_originals, ['O1', 'O2']);
});

test('demo JSON agrees with each expected candidate, exact copy and group', () => {
  const r = scan([], 1);
  assert.equal(r.schema_version, 1);
  assert.equal(r.preview, null);
  assert.equal(r.demo, true);
  assert.equal(r.review, expected.review);
  assert.equal(r.audit.original_files, 6);
  assert.equal(r.audit.backup_files, 6);
  assert.equal(r.audit.original_pairs, expected.original_pairs);
  assert.deepEqual(r.audit.unpaired_originals, expected.unpaired_originals);
  assert.deepEqual(r.audit.recovery_clues, expected.recovery_clues);
  assert.deepEqual(r.audit.backup_only_groups, expected.backup_only_groups);
  assert.deepEqual(r.audit.checklist,expected.checklist);
  assert.equal(r.audit.complete_byte_identical_pairs, expected.complete_byte_identical_pairs);
  assert.deepEqual(r.audit.groups, expected.groups);
  assert.deepEqual(
    r.audit.files.map(({source, id_role_candidates, exact_copies, status}) =>
      ({source, id_role_candidates, exact_copies, status})),
    expected.files.map(({id, ...row}) => row),
  );
});

test('checklist preserves path conflicts under redaction across preview and text modes', () => {
  const paths = ['fixtures/original','fixtures/backup'];
  const checklist = scan(['--checklist',...paths],1).audit.checklist;
  assert.equal(checklist.total_bytes,String(
    fixture('original/IMG_002.JPG').length+fixture('original/IMG_003.MOV').length));
  assert.deepEqual(checklist.items.map(item=>[item.source,item.occupied_by]),[
    ['O3',['B3']],['O6',['B5']],
  ]);
  const text = run(['--checklist',...paths]).stdout;
  assert.match(text,/同路径已有文件  B3。请勿覆盖/);
  assert.doesNotMatch(text,/IMG_|renamed|01900000/);
  assert.deepEqual(scan(['--preview','O1,B6',...paths],1).audit.checklist,checklist);
  assert.deepEqual(scan(['--show-names',...paths],1).audit.checklist,expected.checklist);
});

test('a collision is scoped to the relative directory, including case variations', t => {
  const dirs = folders(t);
  for (const dir of dirs) fs.mkdirSync(join(dir,'album'));
  fs.writeFileSync(join(dirs[0],'album','still.JPG'),jpg);
  fs.writeFileSync(join(dirs[0],'film.MOV'),mov);
  fs.writeFileSync(join(dirs[1],'album','STILL.jpg'),fixture('original/IMG_002.JPG'));
  fs.writeFileSync(join(dirs[1],'film.MOV'),mov);
  fs.writeFileSync(join(dirs[1],'still.jpg'),fixture('original/IMG_003.JPG'));
  const result = scan(dirs,1);
  assert.equal(result.audit.checklist.items.length,1);
  assert.deepEqual(result.audit.checklist.items[0].occupied_by,['B1']);
  assert.doesNotMatch(JSON.stringify(result),/album|STILL|film\.mov|01900000/i);
});

test('only the backup has another pair: strict flags it without claiming coverage', t => {
  const paths = folders(t);
  for (const dir of paths) {
    fs.writeFileSync(join(dir,'a.jpg'),jpg);
    fs.writeFileSync(join(dir,'b.mov'),mov);
  }
  fs.writeFileSync(join(paths[1],'private-film.mov'),fixture('original/IMG_002.MOV'));
  fs.writeFileSync(join(paths[1],'private-photo.jpg'),fixture('original/IMG_002.JPG'));
  const report = scan(paths,1);
  assert.equal(report.review,true);
  assert.equal(report.audit.groups[0].review,false);
  assert.equal(report.audit.complete_byte_identical_pairs,1);
  assert.equal(report.audit.original_pairs,1);
  assert.deepEqual(report.audit.unrelated_backup,['B3','B4']);
  assert.deepEqual(report.audit.backup_only_groups,[{photos:['B4'],movies:['B3']}]);
  assert.equal(report.audit.checklist.items.length,0);
  const text = run(paths).stdout;
  assert.match(text,/仅备份端线索。没有原件参照，未核验字节/);
  assert.match(text,/L1  静态图  B4\n +视频  B3/);
  assert.match(run(['--checklist',...paths]).stdout,/1 组仅备份端线索/);
  assert.doesNotMatch(text+JSON.stringify(report),/private-|01900000-/i);
  const named = scan(['--show-names','--preview','B3,B4',...paths],1);
  assert.deepEqual(named.audit.backup_only_groups,[
    {photos:['private-photo.jpg'],movies:['private-film.mov']},
  ]);
  assert.deepEqual(named.preview.unverified_backups,['private-film.mov','private-photo.jpg']);
  assert.equal(named.preview.decision,'block');
});

test('missing source movie stays a recovery clue even with two matching backup IDs', t => {
  const paths = folders(t);
  fs.writeFileSync(join(paths[0],'photo.jpg'),jpg);
  fs.writeFileSync(join(paths[1],'clip.mov'),mov);
  fs.writeFileSync(join(paths[1],'reexport.mov'),fixture('formats/avfoundation.MOV'));
  const r = scan(['--preview','B2',...paths],1);
  assert.deepEqual(r.audit.recovery_clues,[{
    group:1,movie:true,original_count:0,backups:['B1','B2'],
  }]);
  assert.equal(r.audit.complete_byte_identical_pairs,0);
  assert.equal(r.preview.decision,'block');
  assert.deepEqual(r.preview.unverified_backups,['B2']);
  assert.doesNotMatch(JSON.stringify(r),/photo\.jpg|clip\.mov|reexport|01900000-/i);
  const text = run(paths).stdout;
  assert.match(text,/第 1 组找回线索  B1、B2/);
  assert.match(text,/原始端缺少对应视频，仅标识关联，未核验字节/);
  const named = scan(['--show-names',...paths],1);
  assert.deepEqual(named.audit.recovery_clues[0].backups,['clip.mov','reexport.mov']);
});

test('QuickTime co64 and constant-size tables retain bounds and coverage checks', t => {
  const dirs = folders(t);
  const source = fixture('formats/avfoundation.MOV');
  const integers = (...values) => {
    const bytes = Buffer.alloc(4*values.length);
    values.forEach((n,i) => bytes.writeUInt32BE(n,i*4));
    return bytes;
  };
  const atom = (kind,...values) => Buffer.concat([
    integers(8+4*values.length),Buffer.from(kind,'ascii'),integers(...values),
  ]);
  // Replace the end of the fixture's stbl. All media bytes precede moov,
  // so growing the offset table leaves sample locations unchanged.
  function rebuild(sizes,offsets) {
    const movie = Buffer.concat([source.subarray(0,7289),sizes,offsets,source.subarray(7349)]);
    for (const at of [6417,6533,6737,6826,6946]) {
      movie.writeUInt32BE(source.readUInt32BE(at)+movie.length-source.length,at);
    }
    return movie;
  }
  function check(movie,valid) {
    for (const dir of dirs) {
      fs.writeFileSync(join(dir,'photo.jpg'),jpg);
      fs.writeFileSync(join(dir,'film.mov'),movie);
    }
    const audit = scan(dirs,valid?0:1).audit;
    assert.equal(audit.complete_byte_identical_pairs,valid?1:0);
    assert.equal(audit.original_pairs,valid?1:0);
  }
  const variable = source.subarray(7289,7325);
  const offset32 = source.subarray(7325,7349);
  const offset64 = atom('co64',0,2,0,36,0,5570);
  check(rebuild(variable,offset64),true);
  check(rebuild(atom('stsz',0,10,4),offset32),true);
  check(rebuild(atom('stsz',0,0x7fffffff,4),offset32),false);
  check(rebuild(variable,atom('co64',0,2,1,36,0,5570)),false);
  check(rebuild(variable,atom('co64',0,2,0,36,0)),false);
  check(rebuild(variable,Buffer.concat([offset64,offset32])),false);
});

test('implicit demo refuses to print unexpected media labels from the working directory', t => {
  const temp = fs.mkdtempDisposableSync(join(tmpdir(),'livepair-implicit-'));
  t.after(() => temp.remove());
  const dirs = ['original','backup'].map(name => join(temp.path,'fixtures',name));
  for (const dir of dirs) fs.mkdirSync(dir,{recursive:true});
  // The same file counts as the public demo do not suffice. Check both
  // sides independently and make sure explicit directories remain usable.
  const copyNames = [...new Set(expected.files.flatMap(row => row.id_role_candidates))].sort();
  const names = [expected.files.map(row => row.source),copyNames];
  for (const [i,dir] of dirs.entries()) {
    for (const label of names[i]) fs.writeFileSync(join(dir,label),'');
  }
  for (const [i,dir] of dirs.entries()) {
    const known = join(dir,names[i][0]);
    const unexpected = join(dir,'outside-public-list.jpg');
    fs.renameSync(known,unexpected);
    for (const flags of [[],['--json'],['--show-names']]) {
      const child = spawnSync(process.execPath,[resolve(cli),...flags],{
        encoding:'utf8',cwd:temp.path,timeout:15000,
      });
      assert.equal(child.status,2);
      assert.equal(child.stdout,'');
      assert.match(child.stderr,/媒体清单与公开样例不符/);
      assert.doesNotMatch(child.stderr,/outside-public-list|livepair-implicit-/);
    }
    const explicit = run(['--json',...dirs]);
    assert.doesNotMatch(explicit.stdout,/outside-public-list|livepair-implicit-/);
    assert.equal(JSON.parse(explicit.stdout).redacted,true);
    fs.renameSync(unexpected,known);
  }
});

test('a perfect pair count still flags damaged and single-role originals', t => {
  const paths = folders(t);
  for (const dir of paths) {
    fs.writeFileSync(join(dir,'a.jpg'),jpg);
    fs.writeFileSync(join(dir,'a.mov'),mov);
    fs.writeFileSync(join(dir,'solo.jpg'),fixture('original/IMG_002.JPG'));
  }
  fs.writeFileSync(join(paths[0],'truncated.mov'),mov.subarray(0,7));
  const r = scan(paths,1);
  assert.equal(r.audit.original_pairs,1);
  assert.equal(r.audit.complete_byte_identical_pairs,1);
  assert.equal(r.audit.files[2].status,'exact');
  assert.deepEqual(r.audit.unpaired_originals,['O3','O4']);
  const text = run(['--strict',...paths],1).stdout;
  assert.match(text,/2 个原件无法唯一配对，未计入组数/);
  assert.match(text,/O3 .*原始字节一致 · 未成对/);
  assert.doesNotMatch(text,/solo|truncated/);
});

test('recursive HEIC/MOV pair is read only, anonymized and deterministic', t => {
  const paths = folders(t);
  for (const [i,dir] of paths.entries()) {
    const nested = join(dir, '子目录 ' + i);
    fs.mkdirSync(nested);
    fs.writeFileSync(join(nested, '私有图.HEiC'), heic);
    fs.writeFileSync(join(dir, 'clip-' + i + '.mov'), mov);
  }
  const raw = run(['--json', ...paths]).stdout;
  assert.doesNotMatch(raw, /私有图|子目录|clip|01900000/);
  assert.equal(raw, run(['--json', ...paths]).stdout);
  const r = scan(paths, 0);
  assert.equal(r.audit.complete_byte_identical_pairs, 1);
  assert.equal(r.redacted, true);
  const named = scan(['--show-names', ...paths], 0);
  assert.equal(named.audit.files[1].source, '子目录 0/私有图.HEiC');
  assert.deepEqual(named.audit.files[0].exact_copies, ['clip-1.mov']);
  for (const [i, dir] of paths.entries()) {
    assert.deepEqual(fs.readFileSync(join(dir, '子目录 ' + i, '私有图.HEiC')), heic);
    assert.deepEqual(fs.readFileSync(join(dir, 'clip-' + i + '.mov')), mov);
    assert.equal(fs.readdirSync(dir, {recursive:true}).length, 3);
  }
});

test('hard links are never independent backups, symlinks are not traversed', t => {
  const paths = folders(t);
  const [a, b] = paths;
  fs.writeFileSync(join(a, 'a.jpeg'), jpg);
  fs.writeFileSync(join(a, 'a.mov'), mov);
  fs.linkSync(join(a, 'a.jpeg'), join(b, 'alias.jpg'));
  fs.writeFileSync(join(b, 'b.mov'), mov);
  fs.symlinkSync(a, join(b, 'linked-folder'));
  fs.symlinkSync(join(a, 'a.jpeg'), join(b, 'linked.jpg'));
  const r = scan(paths, 1);
  assert.equal(r.audit.files[0].status, 'same_file');
  assert.equal(r.audit.checklist.items[0].reason, 'same_file');
  assert.equal(r.skipped_links, 2);
  assert.equal(r.audit.backup_files, 2);
  assert.equal(r.audit.complete_byte_identical_pairs, 0);
});

test('empty, malformed and unrecognized inputs cannot silently pass', t => {
  const paths = folders(t);
  assert.equal(scan(paths, 1).audit.original_pairs, 0);
  for (const dir of paths) {
    fs.writeFileSync(join(dir, 'bad.JPG'), 'not a jpeg');
    fs.writeFileSync(join(dir, 'unknown.raw'), '');
  }
  const r = scan(paths, 1);
  assert.equal(r.skipped_files, 2);
  assert.equal(r.audit.unresolved_backup[0].status, 'malformed');
  assert.equal(r.audit.files[0].status, 'malformed');
  assert.deepEqual(r.audit.files[0].exact_copies, []);
});

test('same-sized edit at the end of a multi-block MOV is caught', t => {
  const paths = folders(t);
  for (const [i,dir] of paths.entries()) {
    fs.writeFileSync(join(dir,'a.jpg'),jpg);
    const padding = Buffer.alloc(800000);
    padding.write('free',4);
    padding[padding.length - 1] = i;
    fs.writeFileSync(join(dir,'a.mov'), Buffer.concat([mov,padding]));
  }
  const r = scan(paths, 1);
  assert.equal(r.audit.files[1].status, 'bytes_changed');
  assert.equal(r.audit.complete_byte_identical_pairs, 0);
});

test('bad arguments, aliases and overlapping roots fail without path disclosure', t => {
  const [a,b] = folders(t);
  const alias = join(b,'alias');
  fs.symlinkSync(a,alias);
  const sub = join(a,'nested');
  fs.mkdirSync(sub);
  for (const args of [['--typo'], [a], [a,a], [a,sub], [sub,a], [alias,a], [a,join(b,'secret')]]) {
    const {stdout, stderr} = run(args, 2);
    assert.equal(stdout, '');
    assert.doesNotMatch(stderr,/livepair-test-|secret|nested/);
  }
});

test('terminal escapes control characters and JSON preserves relative labels', t => {
  const paths = folders(t);
  const name = 'a\n\x1b[31m\u200f\u202e.jpg';
  fs.writeFileSync(join(paths[0], name), jpg);
  const r = scan(['--show-names', ...paths], 1);
  assert.equal(r.audit.files[0].source, name);
  const {stdout} = run(['--show-names', ...paths]);
  assert.ok(!stdout.includes('\x1b'));
  assert.ok(stdout.includes('\\u000a'));
  const checklist = run(['--show-names','--checklist',...paths]).stdout;
  assert.match(checklist,/未成对  O1 a\\u000a\\u001b\[31m\\u200f\\u202e\.jpg/);
  assert.doesNotMatch(checklist,/\u200f|\u202e|\x1b/);
});

test('lost reads require review, changed snapshots suppress the entire report', () => {
  // Simulate failures inside a disposable child process, without changing fixtures.
  const unreadable = scan([], 1, `
    import fs from 'node:fs';
    const read = fs.readSync;
    fs.readSync = (...args) => typeof args[4] === 'number' ? 0 : read(...args);
  `);
  assert.equal(unreadable.audit.complete_byte_identical_pairs, 0);
  assert.ok(unreadable.audit.files.every(x => x.status === 'unreadable'));
  const unstable = run(['--json'], 2, `
    import fs from 'node:fs';
    const stat = fs.lstatSync;
    let tick = 0n;
    fs.lstatSync = (...args) => {
      const s = stat(...args);
      if (typeof s.ctimeNs === 'bigint') s.ctimeNs += ++tick;
      return s;
    };
  `);
  assert.equal(unstable.stdout,'');
  assert.match(unstable.stderr,/变化/);
});

test('preview explains last-copy loss, split roles and duplicate copies without writes', () => {
  const demo = () => run(['--json']).stdout;
  const before = demo();
  const preview = spec => scan(['--preview', spec], 1).preview;
  const all = preview('originals');
  assert.equal(all.decision, expected.original_cleanup);
  assert.deepEqual(all.lost_roles, ['IMG_002.JPG', 'IMG_003.MOV']);
  assert.equal(all.remaining_original_pairs, 0);
  assert.equal(all.remaining_backup_pairs, 1);
  const split = preview('O1,B6');
  assert.deepEqual(split.lost_roles, []);
  assert.deepEqual(split.split_groups, [1]);
  assert.deepEqual(split.lost_backup_groups, [1]);
  assert.equal(preview('B1').decision, 'review');
  assert.equal(preview('B1,B3').decision, 'block');
  assert.equal(demo(), before);
});

test('preview rejects invalid tokens, including partially valid plans', () => {
  for (const spec of ['', 'O1,B8', 'B2,B2', 'O1,', 'B0', '../file.jpg']) {
    assert.equal(run(['--json','--preview',spec], 2).stdout, '');
  }
  assert.equal(run(['--preview'], 2).stdout, '');
});
