// Optional real-browser integration test. No server, photos or network needed.
// The tested artifact must be built with node scripts/build-web.mjs first.
const {chromium} = require('playwright-core');
const assert = require('node:assert/strict');
const {execFileSync} = require('node:child_process');
const {pathToFileURL} = require('node:url');
const fs = require('node:fs');
const path = require('node:path');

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

async function noOverflow(page, width) {
  await page.setViewportSize({width,height:880});
  const actual = await page.evaluate(() => document.documentElement.scrollWidth);
  assert.equal(actual,width,'Horizontal overflow at '+width+'px');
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
    await page.goto(pathToFileURL(path.resolve('_build/LivePair.html')).href);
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
    assert.doesNotMatch(JSON.stringify(local),/IMG_|01900000|renamed/);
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
    assert.deepEqual(errors,[]);
    assert.deepEqual(network,[]);
    console.log('Offline browser passed: CLI parity, plans, filters, privacy, directory inputs, exports and 6 widths.');
  } finally {
    await browser.close();
  }
}
run().catch(error => {console.error(error); process.exitCode = 1;});
