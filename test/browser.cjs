// Optional real-browser integration test. No server, photos or network needed.
// The tested artifact must be built with node scripts/build-web.mjs first.
const {chromium} = require('playwright-core');
const assert = require('node:assert/strict');
const {execFileSync} = require('node:child_process');
const {pathToFileURL} = require('node:url');
const fs = require('node:fs');
const path = require('node:path');
const {tmpdir} = require('node:os');

function cli(...args) {
  return JSON.parse(execFileSync(process.execPath,
    ['_build/js/release/build/livepair.js','--json',...args], {encoding:'utf8'}));
}

async function exported(page) {
  await page.waitForSelector('#export:enabled');
  const getting = page.waitForEvent('download');
  await page.click('#export');
  const download = await getting;
  return JSON.parse(fs.readFileSync(await download.path(),'utf8'));
}

async function checklistText(page) {
  const waiting = page.waitForEvent('download');
  await page.click('#export-list');
  const download = await waiting;
  assert.match(download.suggestedFilename(),/checklist\.txt$/);
  return fs.readFileSync(await download.path(),'utf8');
}

// Host-specific text surrounds the same MoonBit-generated checklist.
function checkTextParity(text,...args) {
  const reference = execFileSync(process.execPath,
    ['_build/js/release/build/livepair.js','--checklist',...args], {encoding:'utf8'});
  const start = 'LivePair · 只读补备份清单（当前扫描）';
  const end = '\n编号仅适用于本次扫描。字节一致不能证明实况可播放。';
  function commonBody(output) {
    assert.ok(output.includes(start) && output.includes(end));
    return output.slice(output.indexOf(start),output.lastIndexOf(end)+end.length);
  }
  assert.equal(commonBody(text),commonBody(reference));
}

async function checkListView(page) {
  await page.selectOption('#filter','complete');
  await page.click('#show-list');
  assert.ok(await page.isHidden('#path-consent'));
  assert.match(await page.textContent('#list-summary'),/2 个原件待补存，共 9,240 字节/);
  assert.equal(await page.locator('.task').count(),2);
  for (const w of [1440,390,320]) {
    await noOverflow(page,w);
    assert.ok(await page.locator('#list-dialog').evaluate(el => el.scrollWidth<=el.clientWidth));
    if (w !== 320) await page.screenshot({path:'_build/checklist-'+w+'.png'});
  }
  const text = await checklistText(page);
  checkTextParity(text);
  assert.match(text,/O3 IMG_002.JPG/);
  assert.match(text,/同路径已有文件  B3 IMG_002.JPG/);
  assert.match(text,/同路径已有文件  B5 IMG_003.MOV/);
  await page.click('.jump[data-code="O3"]');
  assert.equal(await page.inputValue('#filter'),'all');
  assert.equal(await page.locator(':focus').inputValue(),'O3');
  assert.ok(await page.isChecked('input[value="O3"]'));
  await page.click('#show-list');
  await page.click('.jump[data-code="B3"]');
  assert.equal(await page.locator(':focus').inputValue(),'B3');
  assert.ok(!await page.isChecked('input[value="B3"]'));
}

// Compare the in-memory scenario with a real second scan of a disposable
// synthetic directory. Never write to the two published fixture folders.
async function recheckDemo(page,originalReport) {
  const expected = JSON.parse(fs.readFileSync('fixtures/expected.json')).demo_recheck;
  const tmp = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-recheck-'));
  try {
    const backup = path.join(tmp.path,'backup');
    fs.mkdirSync(path.join(backup,'补存'),{recursive:true});
    for (const name of originalReport.audit.backup_labels) {
      fs.copyFileSync(path.join('fixtures/backup',name),path.join(backup,name));
    }
    for (const name of expected.added_backups) {
      fs.copyFileSync(path.join('fixtures/original',path.basename(name)),path.join(backup,name));
    }
    const reference = cli('--show-names','--preview','originals','fixtures/original',backup);
    await page.click('#show-list');
    await page.click('#recheck');
    await page.waitForSelector('#trial');
    const result = await exported(page);
    assert.deepEqual(result.simulation.added_backups,expected.added_backups);
    assert.equal(result.simulation.before_complete_pairs,1);
    assert.equal(result.audit.backup_files,expected.backup_files);
    assert.equal(result.audit.complete_byte_identical_pairs,expected.complete_byte_identical_pairs);
    assert.deepEqual(result.audit.groups.filter(g => g.review).map(g => g.number),expected.review_groups);
    assert.equal(result.preview.decision,expected.original_cleanup);
    assert.deepEqual(result.preview.lost_roles,[]);
    assert.deepEqual(result.audit,reference.audit);
    assert.deepEqual(result.preview,reference.preview);
    assert.deepEqual(result.audit.files[5].changed_copies,['IMG_003.MOV']);
    assert.equal(result.audit.checklist.items.length,0);
    await noOverflow(page,320);
    await noOverflow(page,1440);
    await page.screenshot({path:'_build/demo-recheck.png',fullPage:true});
    await page.click('#show-list');
    assert.ok(await page.isHidden('#recheck'));
    assert.match(await checklistText(page),/模拟补齐后/);
    await page.keyboard.press('Escape');
    await page.click('#reset-demo');
    await page.waitForSelector('#impact .issues');
    assert.deepEqual(await exported(page),originalReport);
    assert.ok(await page.isHidden('#trial'));
  } finally { tmp.remove(); }
}

async function noOverflow(page, width) {
  await page.setViewportSize({width,height:880});
  const actual = await page.evaluate(() => document.documentElement.scrollWidth);
  assert.equal(actual,width,'Horizontal overflow at '+width+'px');
}

// A headline reporting 1 out of 1 pairs must not obscure other originals.
// Use enough unreadable rows to exercise selection across filtered pages.
async function mixedDirectory(page) {
  const temporary = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-browser-'));
  try {
    const folders = ['source','backup'].map(s => path.join(temporary.path,s));
    for (const folder of folders) {
      fs.mkdirSync(folder);
      for (const name of ['IMG_001.JPG','IMG_001.MOV','IMG_002.JPG']) {
        fs.copyFileSync(path.join('fixtures/original',name),path.join(folder,name));
      }
    }
    for(let i=0;i<24;i++) fs.writeFileSync(path.join(folders[0],'missing-'+i+'.mov'),'');
    fs.copyFileSync('fixtures/original/IMG_002.MOV',path.join(folders[1],'IMG_002.MOV'));
    fs.writeFileSync(path.join(folders[1],'short.jpg'),'');
    await page.click('#local');
    await page.setInputFiles('#input-a',folders[0]);
    await page.setInputFiles('#input-b',folders[1]);
    await page.click('#start');
    const local = await exported(page);
    assert.deepEqual(local.audit,cli(...folders).audit);
    assert.equal(local.audit.complete_byte_identical_pairs,1);
    assert.equal(local.audit.original_pairs,1);
    assert.equal(local.audit.unpaired_originals.length,25);
    assert.match(await page.textContent('#qualification'),/1 个备份文件无法识别/);
    assert.match(await page.textContent('#unpaired'),/25 个未成对原件/);
    await page.click('#show-list');
    assert.match(await page.textContent('#list-summary'),/暂无确定/);
    assert.ok(await page.isHidden('#path-consent'));
    assert.match(await page.textContent('#list-note'),/25 个未成对原件未计入/);
    const checklist = await checklistText(page);
    checkTextParity(checklist,...folders);
    assert.match(checklist,/未成对  O27/);
    assert.match(checklist,/备份待复核  B5/);
    await page.keyboard.press('Escape');
    await noOverflow(page,320);
    await page.fill('#query','B4');
    assert.equal(await page.locator('.group').count(),1);
    assert.equal(await page.locator('input[value="B4"]').count(),1);
    assert.match(await page.textContent('.clue'),/缺少对应视频/);
    await page.check('.clue input');
    const unverified = (await exported(page)).preview;
    assert.deepEqual(unverified.unverified_backups,['B4']);
    assert.equal(unverified.decision,'block');
    await page.click('#clear');
    await page.fill('#query','O1');
    await page.click('#unpaired');
    assert.equal(await page.inputValue('#query'),'');
    assert.equal(await page.inputValue('#filter'),'unpaired');
    assert.equal(await page.locator('.group').count(),24);
    assert.equal(await page.locator('input[value="O1"]').count(),0);
    await page.check('input[value="O3"]');
    await page.click('#next');
    assert.equal(await page.locator('.group').count(),1);
    await page.check('input[value="O27"]');
    const plan = (await exported(page)).preview;
    assert.deepEqual(plan.unverified_originals,['O3','O27']);
    assert.equal(plan.decision,'block');
    await page.click('#prev');
    assert.ok(await page.isChecked('input[value="O3"]'));
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
    assert.ok(await page.isHidden('#unpaired'));
    assert.equal(await page.inputValue('#filter'),'all');
  } finally { temporary.remove(); }
}

async function largeChecklist(page) {
  const temporary = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-tasks-'));
  try {
    const original = path.join(temporary.path,'source'), backup = path.join(temporary.path,'backup');
    fs.mkdirSync(original);
    fs.mkdirSync(backup);
    const uuid = JSON.parse(fs.readFileSync('fixtures/expected.json')).files[0].id;
    for (let n=1;n<=25;n++) {
      for (const ext of ['JPG','MOV']) {
        const bytes = fs.readFileSync('fixtures/original/IMG_001.'+ext);
        const base = String(n).padStart(2,'0')+'-长文件名'.repeat(14);
        bytes.write(uuid.slice(0,24)+String(n).padStart(12,'0'),bytes.indexOf(uuid),'ascii');
        fs.writeFileSync(path.join(original,base+'.'+ext),bytes);
        if (n===1 && ext==='JPG') fs.writeFileSync(path.join(backup,base+'.'+ext),'');
      }
    }
    await page.click('#local');
    await page.setInputFiles('#input-a',original);
    await page.setInputFiles('#input-b',backup);
    await page.check('#names');
    await page.click('#start');
    await page.click('#show-list');
    assert.equal(await page.textContent('#list-count'),'50');
    assert.equal(await page.locator('.task').count(),6);
    assert.match(await page.textContent('#list-note'),/相对路径/);
    assert.ok(await page.isHidden('#path-consent'));
    assert.ok(await page.locator('#list-dialog').evaluate(el => el.scrollWidth<=el.clientWidth));
    await page.click('.jump[data-code="B1"]');
    assert.equal(await page.locator(':focus').inputValue(),'B1');
    assert.ok(await page.isVisible('#extra input'));
    await page.click('#show-list');
    for (let i=0;i<8;i++) await page.click('#list-next');
    assert.equal(await page.textContent('#list-page'),'9 / 9');
    assert.equal(await page.locator('.task').count(),2);
    const text = await checklistText(page);
    checkTextParity(text,'--show-names',original,backup);
    assert.match(text,/O1 01-长文件名/);
    assert.match(text,/O50 25-长文件名/);
    await page.click('.jump[data-code="O50"]');
    assert.equal(await page.textContent('#page'),'2 / 2');
    assert.equal(await page.locator(':focus').inputValue(),'O50');
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
    assert.doesNotMatch(await page.textContent('body'),/长文件名/);
  } finally { temporary.remove(); }
}

async function extraBackups(page) {
  const tmp = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-extras-'));
  try {
    const folders = ['left','right'].map(side => path.join(tmp.path,side));
    for (const dir of folders) fs.mkdirSync(dir);
    const [left,right] = folders;
    fs.copyFileSync('fixtures/original/IMG_001.JPG',path.join(left,'final.jpg'));
    fs.copyFileSync('fixtures/original/IMG_001.MOV',path.join(left,'final.mov'));
    for (let i=1;i<=240;i++) fs.writeFileSync(path.join(right,String(i).padStart(3,'0')+'.mov'),'');
    fs.copyFileSync('fixtures/original/IMG_002.JPG',path.join(right,'another.jpg'));
    fs.writeFileSync(path.join(right,'final.jpg'),'');
    fs.copyFileSync(path.join(left,'final.mov'),path.join(right,'final.mov'));
    await page.click('#local');
    await page.setInputFiles('#input-a',left);
    await page.setInputFiles('#input-b',right);
    await page.check('#names');
    await page.click('#start');
    const initial = await exported(page);
    assert.deepEqual(initial.audit,cli('--show-names',...folders).audit);
    assert.equal(initial.audit.unresolved_backup.length,241);
    assert.deepEqual(initial.audit.unrelated_backup,['another.jpg']);
    assert.match(await page.textContent('#extra summary'),/242/);
    assert.equal(await page.locator('#extra input').count(),0);
    await page.click('#extra summary');
    await page.waitForSelector('#extra input');
    assert.equal(await page.locator('#extra input').count(),24);
    await page.check('#extra input[value="B1"]');
    await page.click('#extra-next');
    assert.equal(await page.textContent('#extra-page'),'2 / 11');
    await page.check('#extra input[value="B25"]');
    await page.click('#extra-prev');
    assert.ok(await page.isChecked('#extra input[value="B1"]'));
    await page.click('#extra summary');
    await page.waitForSelector('#extra-rows:empty',{state:'attached'});
    await page.fill('#query','b24');
    assert.equal(await page.locator('#extra input').count(),1);
    assert.equal(await page.inputValue('#extra input'),'B24');
    assert.ok(await page.isHidden('.no-data'));
    await page.fill('#query','ANOTHER');
    assert.equal(await page.inputValue('#extra input'),'B241');
    assert.match(await page.textContent('#extra-rows'),/未参与比较/);
    await page.fill('#query','');
    await page.selectOption('#filter','extra');
    assert.equal(await page.locator('#rows .file').count(),0);
    assert.equal(await page.textContent('#extra-page'),'1 / 11');
    await noOverflow(page,320);
    await page.selectOption('#filter','complete');
    assert.ok(await page.isHidden('#extra'));
    await page.click('#show-list');
    await page.click('.jump[data-code="B242"]');
    assert.equal(await page.textContent('#extra-page'),'11 / 11');
    assert.equal(await page.locator('#extra input').count(),2);
    assert.equal(await page.locator(':focus').inputValue(),'B242');
    assert.ok(await page.isDisabled('#extra-next'));
    assert.deepEqual((await exported(page)).preview.unverified_backups,['001.mov','025.mov']);
    await page.click('#clear');
    await page.fill('#query','B1');
    assert.ok(!await page.isChecked('#extra input[value="B1"]'));
    await page.fill('#query','B243');
    assert.equal(await page.locator('.group').count(),1);
    assert.ok(await page.isHidden('#extra'));
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
    assert.equal(await page.locator('#extra input').count(),0);
    assert.doesNotMatch(await page.textContent('#result'),/another\.jpg|final\.mov/);
  } finally { tmp.remove(); }
}

async function backupOnlyGroups(page) {
  const tmp = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-leads-'));
  try {
    const folders = ['left','right'].map(side => path.join(tmp.path,side));
    for (const dir of folders) {
      fs.mkdirSync(dir);
      for (const ext of ['JPG','MOV']) {
        fs.copyFileSync('fixtures/original/IMG_001.'+ext,path.join(dir,'source.'+ext));
      }
    }
    // Interleave the candidates in sort order so adjacent filenames cannot
    // serve as the pairing rule. The last version is a transcode.
    const media = ['original/IMG_003.MOV','original/IMG_002.JPG','original/IMG_003.JPG',
      'original/IMG_002.MOV','backup/IMG_003.MOV'];
    media.forEach((file,i) => fs.copyFileSync(path.join('fixtures',file),
      path.join(folders[1],'lead-'+i+path.extname(file))));
    await page.click('#local');
    await page.setInputFiles('#input-a',folders[0]);
    await page.setInputFiles('#input-b',folders[1]);
    await page.click('#start');
    const result = await exported(page);
    assert.deepEqual(result.audit,cli(...folders).audit);
    assert.deepEqual(result.audit.backup_only_groups,[
      {photos:['B3'],movies:['B1','B5']},{photos:['B2'],movies:['B4']},
    ]);
    assert.match(await page.textContent('#headline'),/1 组实况，1 组/);
    assert.match(await page.textContent('#backup-leads'),/2 组仅备份端线索/);
    await page.click('#backup-leads');
    assert.equal(await page.inputValue('#filter'),'leads');
    assert.match(await page.textContent('#leads-note'),/没有原件参照，未核验字节/);
    assert.equal(await page.locator('.extra-lead').count(),5);
    await page.check('input[value="B5"]');
    await page.click('.extra-lead .jump');
    assert.equal(await page.inputValue('#query'),'L1');
    assert.deepEqual(await page.locator('.extra-lead input').evaluateAll(list => list.map(x => x.value)),['B1','B3','B5']);
    assert.match(await page.textContent('.extra-lead .jump'),/1 图 . 2 视频/);
    assert.ok(await page.isChecked('input[value="B5"]'));
    await noOverflow(page,320);
    await noOverflow(page,960);
    await page.evaluate(() => window.scrollTo(0,0));
    assert.equal(await page.locator('header').count(),1);
    await page.screenshot({path:'_build/backup-leads.png'});
    await page.fill('#query','l2');
    assert.equal(await page.locator('.extra-lead').count(),2);
    await page.check('input[value="B2"]');
    const plan = (await exported(page)).preview;
    assert.equal(plan.decision,'block');
    assert.deepEqual(plan.unverified_backups,['B2','B5']);
    assert.equal(plan.remaining_backup_pairs,1);
    await page.click('#show-list');
    const list = await checklistText(page);
    assert.match(list,/2 组仅备份端线索未计入/);
    assert.match(list,/L1  静态图  B3  视频  B1、B5/);
    checkTextParity(list,...folders);
    await page.keyboard.press('Escape');
    assert.doesNotMatch(await page.textContent('#result'),/lead-|IMG_00|01900000/);
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
    assert.ok(await page.isHidden('#backup-leads'));
  } finally { tmp.remove(); }
}

async function localPaths(page) {
  const temporary = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-labels-'));
  try {
    const folders = ['left-root','right-root'].map(s => path.join(temporary.path,s));
    const nested = '单独目录';
    for (const folder of folders) fs.mkdirSync(path.join(folder,nested),{recursive:true});
    const file = '<i>secret\u202e';
    fs.copyFileSync('fixtures/original/IMG_001.JPG',path.join(folders[0],nested,file+'.JPG'));
    fs.copyFileSync('fixtures/original/IMG_001.MOV',path.join(folders[0],nested,'movie.mov'));
    fs.writeFileSync(path.join(folders[1],nested,file+'.jpg'),'');
    fs.writeFileSync(path.join(folders[1],nested,'secret.aae'),'');
    await page.click('#local');
    await page.setInputFiles('#input-a',folders[0]);
    await page.setInputFiles('#input-b',folders[1]);
    await page.click('#start');
    await page.click('#show-list');
    await page.check('#reveal-paths');
    const visible = await page.textContent('#tasks');
    assert.ok(visible.includes('单独目录/<i>secret\\u202e.JPG'));
    assert.ok(visible.includes('单独目录/<i>secret\\u202e.jpg'));
    assert.doesNotMatch(visible,/left-root|right-root|\u202e/);
    assert.equal(await page.locator('#tasks i').count(),0);
    const text = await checklistText(page);
    checkTextParity(text,...folders);
    assert.match(text,/未核验其他格式或特殊文件 1 个/);
    assert.doesNotMatch(text,/secret|单独目录|movie/);
    await page.click('.jump[data-code="B1"]');
    await page.waitForSelector('#tasks:empty',{state:'attached'});
    assert.equal(await page.locator(':focus').inputValue(),'B1');
    assert.doesNotMatch(await page.textContent('body'),/secret|单独目录/);
    assert.doesNotMatch(JSON.stringify(await exported(page)),/secret|单独目录/);
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
  } finally { temporary.remove(); }
}

// Stop while the Worker is comparing a long candidate. Observe the updated
// DOM in the same turn so this also works on very fast or cached disks.
async function interruptedScan(page) {
  const temporary = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-cancel-'));
  try {
    const folders = ['source','backup'].map(s => path.join(temporary.path,s));
    const size = 8 * 1024 * 1024;
    for (const [side,folder] of folders.entries()) {
      fs.mkdirSync(folder);
      fs.copyFileSync('fixtures/original/IMG_001.JPG',path.join(folder,'private-photo.jpg'));
      const fd = fs.openSync(path.join(folder,'private-video.mov'),'wx');
      try {
        fs.writeSync(fd,fs.readFileSync('fixtures/original/IMG_001.MOV'));
        fs.writeSync(fd,Buffer.from([0,0,0,0,102,114,101,101]));
        fs.writeSync(fd,Buffer.from([side]),0,1,size-1);
      } finally { fs.closeSync(fd); }
    }
    async function selectFiles() {
      await page.setInputFiles('#input-a',folders[0]);
      await page.setInputFiles('#input-b',folders[1]);
    }
    await page.click('#local');
    await selectFiles();
    await page.check('#names');
    await page.evaluate(() => {
      const bar = document.querySelector('progress'), note = document.querySelector('#block-phase');
      const observer = new MutationObserver(() => {
        if (note.hidden || document.querySelector('#loading').hidden || !bar.value) return;
        window.scanMeter = {text:document.querySelector('#loading').textContent,
          label:bar.getAttribute('aria-label'),value:bar.value};
        observer.disconnect();
        document.querySelector('#cancel').click();
      });
      observer.observe(note,{childList:true});
    });
    await page.click('#start');
    await page.waitForFunction(() => window.scanMeter);
    const meter = await page.evaluate(() => window.scanMeter);
    assert.match(meter.text,/核对原始字节.*O2.*B2.*8\.00 MiB/s);
    assert.doesNotMatch(meter.text,/private-/);
    assert.match(meter.label,/当前候选/);
    assert.ok(meter.value>0 && meter.value<1);
    assert.ok(await page.isVisible('#setup'));
    assert.ok(await page.isDisabled('#start'));
    assert.ok(await page.isHidden('#result'));
    assert.ok(!await page.isChecked('#names'));
    await selectFiles();
    await page.click('#start');
    const result = await exported(page);
    assert.deepEqual(result.audit,cli(...folders).audit);
    assert.equal(result.audit.files[1].status,'bytes_changed');
    assert.equal(result.redacted,true);
    assert.doesNotMatch(JSON.stringify(result),/private-/);
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
  } finally { temporary.remove(); }
}

async function mediaEvidence(page) {
  const tmp = fs.mkdtempDisposableSync(path.join(tmpdir(),'livepair-media-'));
  try {
    const info = JSON.parse(fs.readFileSync('fixtures/expected.json')).format_cases.find(x => x.rows);
    const grid = fs.readFileSync(path.join('fixtures',info.path));
    const references = grid.indexOf('dimg');
    assert.ok(references>0);
    assert.equal(grid.readUInt16BE(references+6),info.rows*info.columns);
    assert.ok(grid.includes(info.id));
    const brokenGrid = Buffer.from(grid);
    brokenGrid.writeUInt16BE(42,references+8);
    const narrowTiles = Buffer.from(grid);
    const size = grid.indexOf('ispe');
    assert.equal(grid.readUInt32BE(size+8),512);
    narrowTiles.writeUInt32BE(399,size+8); // Four columns cover only 1,596 of 1,600 pixels.
    const jpg = fs.readFileSync('fixtures/original/IMG_001.JPG');
    assert.equal(jpg.readUInt16BE(821),0xffda);
    const brokenScan = Buffer.from(jpg);
    brokenScan[826] = 4;
    const movie = fs.readFileSync('fixtures/formats/avfoundation.MOV');
    assert.equal(movie.readUInt32BE(6765),16384);
    const badClock = Buffer.from(movie);
    badClock.writeUInt32BE(0,6765);
    for (const [i,[ext,bytes,clip,broken]] of [
      ['heic',grid,movie,null],['heic',brokenGrid,movie,0],['heic',narrowTiles,movie,0],
      ['jpg',jpg,movie,null],['jpg',brokenScan,movie,0],['jpg',jpg,badClock,1],
    ].entries()) {
      const dirs = ['original','backup'].map(side => path.join(tmp.path,side+'-'+i));
      for (const dir of dirs) {
        fs.mkdirSync(dir);
        fs.writeFileSync(path.join(dir,'image.'+ext),bytes);
        fs.writeFileSync(path.join(dir,'movie.mov'),clip);
      }
      await page.click('#local');
      await page.setInputFiles('#input-a',dirs[0]);
      await page.setInputFiles('#input-b',dirs[1]);
      await page.click('#start');
      const {audit} = await exported(page);
      assert.deepEqual(audit,cli(...dirs).audit);
      assert.equal(audit.complete_byte_identical_pairs,broken===null?1:0);
      if (broken!==null) {
        assert.equal(audit.files[broken].status,'malformed');
        assert.equal(audit.unresolved_backup.length,1);
        assert.match(await page.textContent('#headline'),/未确认完整的原始配对/);
      }
    }
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
  } finally { tmp.remove(); }
}

async function inspectKit(page,dir) {
  const expected = JSON.parse(fs.readFileSync('fixtures/expected.json')).kit_heic;
  for (const name of ['fixtures','heic']) {
    const paths = ['original','backup'].map(side => path.resolve(dir,name,side));
    await page.click('#local');
    await page.setInputFiles('#input-a',paths[0]);
    await page.setInputFiles('#input-b',paths[1]);
    await page.click('#start');
    await page.waitForSelector('#result');
    if (name === 'fixtures') await page.click('#all');
    else {
      await page.click('#backup-leads');
      await page.check('input[value="B5"]');
    }
    const result = await exported(page);
    const reference = cli('--preview',name==='fixtures'?'originals':'B5',...paths);
    assert.deepEqual(result.audit,reference.audit);
    assert.deepEqual(result.preview,reference.preview);
    if (name === 'heic') {
      assert.deepEqual(result.audit.backup_only_groups,expected.backup_only_groups);
      assert.equal(result.preview.decision,expected.preview_B5);
    } else assert.deepEqual(result.preview.lost_roles,['O3','O6']);
    assert.equal(result.redacted,true);
  }
  console.log('Both packaged directory exercises match the CLI.');
}

async function run() {
  const useShell = process.env.LIVEPAIR_BROWSER === 'chromium';
  const browser = await chromium.launch(useShell ? {headless:true} : {channel:'chrome',headless:true});
  try {
    const context = await browser.newContext({offline:true, reducedMotion:'reduce'});
    const page = await context.newPage();
    page.setDefaultTimeout(20000);
    const errors = [], network = [];
    page.on('pageerror',err => errors.push(err.message));
    page.on('console',msg => { if(msg.type() === 'error') errors.push(msg.text()); });
    page.on('request',r => { if (/^https?:/.test(r.url())) network.push(r.url()); });
    const kit = process.env.LIVEPAIR_KIT_DIR;
    const html = process.argv[2] || (kit ? path.join(kit,'LivePair.html') : '_build/LivePair.html');
    await page.goto(pathToFileURL(path.resolve(html)).href);
    await page.waitForSelector('#impact .issues');
    const demo = cli('--preview','originals');
    const web = await exported(page);
    assert.deepEqual(web.audit, demo.audit);
    assert.deepEqual(web.preview, demo.preview);
    assert.equal(web.identity_checked,false);
    assert.equal(await page.locator('.group').count(),3);
    for (const w of [1440,1100,960,768,390,320]) {
      await noOverflow(page,w);
      if (w === 1440 || w === 390) {
        const height = await page.evaluate(() => document.documentElement.scrollHeight);
        await page.setViewportSize({width:w,height:height + 150});
        await page.screenshot({clip:{x:0,y:0,width:w,height}, path:'_build/demo-'+w+'.png'});
      }
    }
    await checkListView(page);
    await recheckDemo(page,web);
    await noOverflow(page,1280);
    await page.click('#split');
    assert.deepEqual((await exported(page)).preview,cli('--preview','O1,B6').preview);
    await page.click('#clear');
    assert.equal((await exported(page)).preview,null);
    await page.check('input[value="B1"]');
    assert.equal((await exported(page)).preview.decision,'review');
    await page.check('input[value="B3"]');
    assert.equal((await exported(page)).preview.decision,'block');
    await page.selectOption('#filter','incomplete');
    assert.equal(await page.locator('.group').count(),2);
    await page.selectOption('#filter','all');
    assert.ok(await page.isChecked('input[value="B1"]'));
    await page.click('#guide');
    await page.waitForSelector('dialog[open]');
    await page.keyboard.press('Escape');
    await page.click('#local');
    await noOverflow(page,390);
    assert.ok(await page.isDisabled('#start'));
    await page.setInputFiles('#input-a',path.resolve('fixtures/original'));
    await page.setInputFiles('#input-b',path.resolve('fixtures/backup'));
    await page.click('#start');
    const local = await exported(page);
    assert.deepEqual(local.audit,cli('fixtures/original','fixtures/backup').audit);
    assert.equal(local.preview,null);
    assert.equal(local.redacted,true);
    assert.equal(local.simulation,undefined);
    assert.doesNotMatch(JSON.stringify(local),/IMG_|01900000|renamed/);
    await page.click('#show-list');
    assert.ok(await page.isHidden('#recheck'));
    const redacted = await checklistText(page);
    checkTextParity(redacted,'fixtures/original','fixtures/backup');
    assert.doesNotMatch(redacted,/IMG_|01900000|renamed/);
    assert.match(redacted,/同路径已有文件  B3/);
    assert.doesNotMatch(await page.textContent('#tasks'),/IMG_/);
    assert.ok(!await page.isChecked('#reveal-paths'));
    await page.check('#reveal-paths');
    assert.match(await page.textContent('.task:first-child .task-heading'),/O3\s+IMG_002.JPG/);
    assert.equal(await page.textContent('.task:last-child .occupied bdi'),'B5 IMG_003.MOV');
    assert.equal(await checklistText(page),redacted);
    await noOverflow(page,320);
    assert.ok(await page.locator('#list-dialog').evaluate(el => el.scrollWidth<=el.clientWidth));
    await page.screenshot({path:'_build/private-paths-320.png'});
    await page.uncheck('#reveal-paths');
    assert.doesNotMatch(await page.textContent('#tasks'),/IMG_/);
    await page.check('#reveal-paths');
    await page.keyboard.press('Escape');
    await page.waitForSelector('#tasks:empty',{state:'attached'});
    assert.doesNotMatch(await page.textContent('#result'),/IMG_002.JPG/);
    assert.deepEqual(await exported(page),local);
    await page.click('#show-list');
    assert.ok(!await page.isChecked('#reveal-paths'));
    assert.doesNotMatch(await page.textContent('#tasks'),/IMG_/);
    await page.click('#close-list');
    await page.fill('#query','B6');
    assert.equal(await page.locator('.group').count(),1);
    await page.click('#change');
    await page.setInputFiles('#input-a',path.resolve('fixtures/original'));
    await page.setInputFiles('#input-b',path.resolve('fixtures/original'));
    await page.click('#start');
    await page.waitForSelector('#error');
    assert.ok(await page.isHidden('#result'));
    await page.click('#demo');
    await page.waitForSelector('#impact .issues');
    await mixedDirectory(page);
    await largeChecklist(page);
    await extraBackups(page);
    await backupOnlyGroups(page);
    await localPaths(page);
    await interruptedScan(page);
    await mediaEvidence(page);
    if (kit) await inspectKit(page,kit);
    assert.deepEqual(errors,[]);
    assert.deepEqual(network,[]);
    console.log('Offline browser passed: CLI parity, plans, filters, privacy, directory inputs, exports and 6 widths.');
  } finally {
    await browser.close();
  }
}
run().catch(error => {console.error(error); process.exitCode = 1;});
