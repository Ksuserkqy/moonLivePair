// Record the real offline application. Only the bundled demo and the two
// synthetic fixture folders are used. The second page draws captions and
// camera moves over the captured UI without changing the application DOM.
const assert = require('node:assert/strict');
const {execFileSync,spawn} = require('node:child_process');
const {once} = require('node:events');
const fs = require('node:fs');
const {resolve} = require('node:path');
const {pathToFileURL} = require('node:url');
const {chromium} = require('playwright-core');

const width = 1792, fps = 24, seconds = 5;
const movie = '_build/LivePair-demo.mp4';
const scenes = [
  [null, '两端各有 6 个文件，三组实况都备份好了吗？', 'LivePair 在本地核对导出的原图和视频。先用三组合成样例试一遍。'],
  ['.group:nth-child(1)', '第 1 组 · 视频改了名，原始字节仍然一致', 'MoonBit 先按内容标识和角色找候选，再逐字节核验。静态图有两份相同副本，仍需复核。'],
  ['.group:nth-child(2)', '第 2 组 · 同名的照片属于另一组', '备份中的 IMG_002.JPG 实际属于第 1 组。第 2 组找到了视频，缺少原图。'],
  ['.group:nth-child(3)', '第 3 组 · 标识还在，视频已经转码', '转码后的 MOV 沿用了原标识。字节已经改变，不能算作原件。'],
  ['#plan', '如果移除全部原件，将失去两份原始内容', '清理预演标出第 2 组的原图和第 3 组的视频。所有勾选只改变报告。'],
  ['#plan', '拆分第 1 组 · 图和视频分散在两端', '假设排除原图 O1 和备份视频 B6。每个文件都还在，任一端都凑不齐这一组。'],
  ['#list-dialog', '需要补存 O3 和 O6，共 9,240 字节', '同路径已有 B3 和 B5。请保留现有文件，把两份原件另存到独立位置。'],
  ['#trial', '模拟补齐后重新核验，完整备份从 1 组增至 3 组', '仅在内存中增加两份合成副本。第 1、3 组仍有多个候选，需要人工复核。'],
  ['#setup', '接下来，选择本地原始目录和备份目录', '此处仍使用仓库合成文件。默认隐藏名称，离线单文件无需服务器。'],
  ['.group:nth-child(1)', '同一套核验逻辑，换用匿名编号展示', '本地结果保留 O、B 编号和候选关系。浏览器无法可靠识别硬链接，请用命令行复核。'],
  ['#impact', '勾选全部原件，再次定位两项风险', '匿名报告显示 O3 和 O6。可在本机导出 JSON，逐项检查核验证据。'],
  [null, '保留原件，补齐缺失的图和视频后再核验', '字节一致不能证明实况可以播放。LivePair 只生成报告，不会删除文件。'],
];

async function record() {
  execFileSync('ffmpeg',['-version'],{stdio:'ignore'});
  execFileSync(process.execPath,['scripts/build-web.mjs'],{stdio:'inherit'});
  // Never pass an unexpected local file or a link to the directory picker.
  const expected = JSON.parse(fs.readFileSync('fixtures/expected.json','utf8'));
  const lists = [expected.files.map(f => f.source),
    [...new Set(expected.files.flatMap(f => f.id_role_candidates))]];
  for (const [i,side] of ['original','backup'].entries()) {
    const dir = 'fixtures/'+side;
    const entries = fs.readdirSync(dir,{withFileTypes:true});
    assert.ok(fs.lstatSync(dir).isDirectory() && entries.length===lists[i].length &&
      entries.every(e => e.isFile() && lists[i].includes(e.name)), 'Unexpected demo contents');
  }
  const browser = await chromium.launch({channel:'chrome',headless:true});
  const encoder = spawn('ffmpeg',['-loglevel','error','-y','-f','image2pipe','-framerate',String(fps),
    '-vcodec','mjpeg','-i','pipe:0','-an','-c:v','libx264','-preset','fast','-crf','15',
    '-vf','scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709',
    '-colorspace','bt709','-color_range','tv','-pix_fmt','yuv420p','-movflags','+faststart',movie+'.part.mp4'],
    {stdio:['pipe','inherit','inherit']});
  const finished = once(encoder,'close');
  try {
    const context = await browser.newContext({offline:true,reducedMotion:'reduce',
      viewport:{width,height:880},deviceScaleFactor:2});
    const studio = await context.newPage(), page = await context.newPage();
    await studio.setContent('<canvas width="1920" height="1080"></canvas>');
    await page.goto(pathToFileURL(resolve('_build/LivePair.html')).href);
    await page.waitForSelector('#impact .issues');
    assert.equal(await page.locator('.group').count(),3);
    for (const [i,[selector,title,detail]] of scenes.entries()) {
      switch (i) {
        case 5: await page.click('#split'); break;
        case 6: await page.click('#show-list'); break;
        case 7:
          await page.click('#recheck');
          await page.waitForSelector('#trial');
          break;
        case 8:
          await page.bringToFront();
          await page.click('#local');
          await page.setInputFiles('#input-a',resolve('fixtures/original'));
          await page.setInputFiles('#input-b',resolve('fixtures/backup'));
          await page.waitForSelector('#start:enabled');
          break;
        case 9: await page.click('#start'); break;
        case 10: await page.click('#all'); break;
        case 11:
          const event = page.waitForEvent('download');
          await page.click('#export');
          const report = JSON.parse(fs.readFileSync(await (await event).path(),'utf8'));
          assert.deepEqual(report.preview.lost_roles,['O3','O6']);
          assert.equal(report.redacted,true);
          await page.click('#demo');
          await page.waitForSelector('#impact .issues');
          break;
      }
      if (i!==8) await page.waitForSelector('#export:enabled');
      if (i===5) assert.match(await page.textContent('#impact'),/图与视频将分散在两端/);
      if (i===6) {
        assert.match(await page.textContent('#list-summary'),/2 个原件待补存，共 9,240 字节/);
        const jumps = await page.locator('#tasks .jump').evaluateAll(list => list.map(x => x.dataset.code));
        assert.deepEqual(jumps,['O3','B3','O6','B5']);
      }
      if (i===7) {
        assert.match(await page.textContent('#trial-title'),/从 1 增至 3/);
        assert.match(await page.textContent('#trial-detail'),/第 1、3 组仍需复核/);
        assert.match(await page.textContent('#impact'),/仍需人工复核/);
        assert.equal(await page.textContent('#list-count'),'0');
      }
      await page.evaluate(() => window.scrollTo(0,0));
      const rect = selector ? await page.locator(selector).boundingBox() : null;
      const png = await page.screenshot({fullPage:true});
      const frames = i===0 || i===8 || i===9 || i===11 ? 1 : 16;
      await studio.evaluate(async data => {
        window.photo = new Image();
        photo.src = 'data:image/png;base64,' + data.image;
        await photo.decode();
        window.shot = data;
      },{image:png.toString('base64'),rect,title,detail,width,i,count:scenes.length});
      for (let k=1;k<=frames;k++) {
        const encoded = await studio.evaluate(drawFrame,k/frames);
        const image = Buffer.from(encoded,'base64');
        const copies = k===frames ? seconds*fps-frames+1 : 1;
        for (let j=0;j<copies;j++) {
          if (!encoder.stdin.write(image)) await once(encoder.stdin,'drain');
        }
      }
      console.log('Recorded scene',i+1);
    }
  } finally {
    encoder.stdin.end();
    await browser.close();
  }
  assert.equal((await finished)[0],0);
  fs.renameSync(movie+'.part.mp4',movie);
  console.log('Ready:',movie);
}

// In the isolated caption page, keep the entire target plus a margin visible.
// Every number and file name above the caption bar comes from Chrome.
function drawFrame(t) {
  const {width,i,count,rect:r,title,detail} = window.shot;
  const canvas = document.querySelector('canvas'), ctx = canvas.getContext('2d');
  const w = 1920, h = 920;
  const crop = r ? Math.min(width,Math.max(920,r.width+120,(r.height+95)*w/h)) : width;
  // Keep the checkboxes and their consequences in the same frame.
  const margin = r && r.x>width/2 ? 70 : r ? (crop-r.width)/2 : 0;
  const left = r ? Math.min(width-crop,Math.max(0,r.x+r.width+margin-crop)) : 0;
  const top = r ? Math.min(photo.height/2-crop*h/w,Math.max(0,r.y+(r.height-crop*h/w)/2)) : 0;
  const view = [left,top,crop];
  const mix = t*t*(3-2*t);
  const [x,y,size] = view.map((v,j) => v*mix+(window.previous?.[j]??v)*(1-mix));
  if (t===1) window.previous = view;
  const z = w/size;
  ctx.imageSmoothingQuality = 'high';
  ctx.drawImage(photo,2*x,2*y,2*size,2*h/z,0,0,w,h);
  if (r) {
    ctx.save();
    ctx.globalAlpha = mix;
    ctx.beginPath();
    ctx.roundRect((r.x-x-6)*z,(r.y-y-6)*z,(r.width+12)*z,(r.height+12)*z,18);
    ctx.strokeStyle = '#635ed1';
    ctx.lineWidth = 4;
    ctx.stroke();
    ctx.rect(0,0,w,h);
    ctx.fillStyle = 'rgba(30,37,70,.13)';
    ctx.fill('evenodd');
    ctx.restore();
  }
  ctx.fillStyle = '#20274a';
  ctx.fillRect(0,h,w,1080-h);
  ctx.fillStyle = '#8ce6cd';
  ctx.fillRect(0,h,w*(i+1)/count,5);
  function line(text,left,baseline,font,color,max) {
    ctx.font = font+' -apple-system, "PingFang SC", sans-serif';
    ctx.fillStyle = color;
    if(ctx.measureText(text).width>max) throw Error('Caption exceeds available space');
    ctx.fillText(text,left,baseline);
  }
  line(String(i+1).padStart(2,'0'),58,1022,'700 54px','#8ce6cd',88);
  line('/ '+count,138,1021,'500 26px','#d2d7f2',65);
  line(title,232,991,'650 40px','white',1640);
  line(detail,232,1045,'450 30px','#dbe0fc',1640);
  return canvas.toDataURL('image/jpeg',0.97).split(',')[1];
}

record().catch(error => {console.error(error);process.exitCode=1;});
