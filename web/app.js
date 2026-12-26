'use strict';

// The page handles presentation and user choices. Only the MoonBit worker
// parses files, compares bytes and computes the consequences of a plan.
const $ = selector => document.querySelector(selector);
const assets = JSON.parse($('#assets').textContent);
const workerURL = URL.createObjectURL(new Blob([assets.worker],{type:'text/javascript'}));
const iconNS = 'http://www.w3.org/2000/svg';
const PAGE_SIZE = 24;
let worker, demo = true, audit, impact, serial = 0, page = 0;
let simulation = null;
// Screen-only labels never become part of the audit or preview objects.
let localLabels = null;
let skipped = 0, named = false, ready = false;
let groups = [], chosen = new Set(), backupCodes = new Map();
let extras = [], visibleExtras = [], extraPage = 0;
const inputs = ['a','b'];

function element(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined) node.textContent = text;
  return node;
}
function icon(id) {
  const svg = document.createElementNS(iconNS,'svg');
  svg.setAttribute('class','icon');
  svg.setAttribute('aria-hidden','true');
  const use = document.createElementNS(iconNS,'use');
  use.setAttribute('href','#'+id);
  svg.append(use);
  return svg;
}
function show(id) {
  for (const view of ['setup','loading','result']) $('#'+view).hidden = view !== id;
  $('#error').hidden = true;
  $('#demo').setAttribute('aria-pressed',demo);
  $('#local').setAttribute('aria-pressed',!demo);
}
function stop() {
  worker?.terminate();
  worker = null;
  ready = false;
  audit = impact = null;
  localLabels = null;
  simulation = null;
  groups = [];
  extras = visibleExtras = [];
  extraPage = 0;
  $('#extra').open = false;
  chosen.clear();
  backupCodes.clear();
  if ($('#list-dialog').open) $('#list-dialog').close();
  $('#tasks').replaceChildren();
  for (const id of ['#rows','#extra-rows','#impact']) $(id).replaceChildren();
  $('#query').value = '';
  $('#filter').value = 'all';
  page = 0;
}
function resetInputs() {
  for (const side of inputs) {
    $('#input-'+side).value = '';
    $('#info-'+side).textContent = '尚未选择';
  }
  $('#names').checked = false;
  $('#start').disabled = true;
}
function localSetup() {
  stop();
  demo = false;
  resetInputs();
  show('setup');
}
function fail(message) {
  stop();
  show(demo ? null : 'setup');
  $('#error').textContent = message;
  $('#error').hidden = false;
}
function demoFiles(side) {
  return assets[side].map(({label,data}) => ({
    label, file:new File([Uint8Array.from(atob(data), c => c.charCodeAt(0))],label),
  }));
}
function runDemo() {
  demo = true;
  resetInputs();
  skipped = 0;
  named = true;
  run(demoFiles('original'),demoFiles('backup'));
}
function recheckDemo() {
  if (!demo || simulation || !audit?.checklist.items.length) return;
  // No local FileList, file handles or writes. Build an independent set of
  // synthetic copies, keep the conflicting originals and rescan via MoonBit.
  const original = demoFiles('original');
  const backup = demoFiles('backup');
  const planned = new Set(audit.checklist.items.map(item => item.source));
  const additions = original.filter(x => planned.has(x.label)).map(({label,file}) =>
    ({label:'补存/'+label,file:new File([file],label)}));
  const trial = {
    before_complete_pairs:audit.complete_byte_identical_pairs,
    added_backups:additions.map(x => x.label),
  };
  run(original,backup.concat(additions),trial);
}
function readDirectory(side) {
  const files = Array.from($('#input-'+side).files);
  const result = [], labels = new Set();
  const root = files[0]?.webkitRelativePath.split('/')[0];
  for (const file of files) {
    if (!/\.(jpe?g|mov|heic)$/i.test(file.name)) continue;
    const path = file.webkitRelativePath.split('/');
    if (path.length < 2 || path[0] !== root) throw Error();
    const label = path.slice(1).join('/');
    if (labels.has(label)) throw Error();
    labels.add(label);
    result.push({label,file});
  }
  result.sort((a,b) => a.label < b.label ? -1 : a.label > b.label ? 1 : 0);
  return {root, files:result, skipped:files.length-result.length};
}
function runLocal() {
  try {
    const a = readDirectory('a'), b = readDirectory('b');
    if (!a.files.length || !b.files.length) {
      fail('两端都需要至少一个 JPG、JPEG、HEIC 或 MOV 文件。请重新选择。');
      return;
    }
    if (a.root === b.root || a.files.some(f => f.label.split('/').slice(0,-1).includes(b.root)) ||
        b.files.some(f => f.label.split('/').slice(0,-1).includes(a.root))) {
      fail('检测到同名或可能嵌套的目录。浏览器无法确认两端独立，请改用命令行核验。');
      return;
    }
    skipped = a.skipped + b.skipped;
    named = $('#names').checked;
    run(a.files,b.files);
  } catch { fail('无法读取目录。请改用支持目录选择的桌面浏览器或命令行。'); }
}
function run(original,backup,trial = null) {
  stop();
  simulation = trial;
  show('loading');
  $('#step').textContent = '读取配对字段';
  $('#phase').textContent = '正在读取配对字段…';
  $('#block-phase').hidden = true;
  const sourceCount = original.length;
  if (!demo && !named) {
    localLabels = {O:original.map(x => x.label),B:backup.map(x => x.label)};
  }
  const bar = $('progress');
  bar.setAttribute('aria-label','配对字段读取进度');
  bar.removeAttribute('value');
  $('#cancel').hidden = demo;
  const onError = () => fail('无法完成本地核验。请重新选择稳定、可读取的目录，或使用命令行。');
  try {
    worker = new Worker(workerURL);
    worker.onerror = event => { if (event.target === worker) onError(); };
    worker.onmessageerror = worker.onerror;
    worker.onmessage = event => {
      if (event.target !== worker) return;
      const data = event.data;
      if (data.type === 'progress') {
        if (data.done === data.total) {
          $('#step').textContent = '核对原始字节';
          $('#phase').textContent = '正在整理候选文件…';
          bar.setAttribute('aria-label','当前候选的字节核对进度');
          bar.removeAttribute('value');
        } else {
          bar.value = data.done / data.total;
          $('#phase').textContent = '已检查 ' + data.done + ' / ' + data.total + ' 个文件的配对字段';
        }
      } else if (data.type === 'comparing') {
        const unit = data.size >= 1048576 ? 'MiB' : '字节';
        const format = n => unit === 'MiB' ? (n/1048576).toFixed(2) : n.toLocaleString('zh-CN');
        bar.value = data.matched / data.size;
        $('#phase').textContent = '原件 O'+data.source+'（共 '+sourceCount+' 个） · 备份 B'+data.copy;
        $('#block-phase').textContent = '当前候选已核对 '+format(data.matched)+' / '+format(data.size)+' '+unit;
        $('#block-phase').hidden = false;
      } else if (data.type === 'report') {
        audit = data.audit;
        presentReport();
      } else if (data.type === 'checklist') {
        if (!data.text) { onError(); return; }
        prepareChecklistDownload(data.text);
      } else if (data.type === 'preview' && data.serial === serial) {
        if (!data.preview) { onError(); return; }
        impact = data.preview;
        presentImpact();
      } else if (data.type === 'error') onError();
    };
    worker.postMessage({type:'scan',original,backup,names:named});
    if (!demo) resetInputs();
  } catch { onError(); }
}

const states = {
  exact:['字节一致','good'], missing:['未找到','risk'], bytes_changed:['内容变化','warn'],
  missing_identifier:['缺少标识','warn'], malformed:['结构异常','warn'], unsupported:['暂不支持','warn'],
  ambiguous:['存在歧义','warn'], unreadable:['读取失败','warn'], same_file:['同一文件','warn'],
};
function selectable(code,label,movie) {
  const node = element('label','file');
  const input = element('input');
  input.type = 'checkbox';
  input.value = code;
  input.checked = chosen.has(code);
  input.setAttribute('aria-label','预演移除 '+code+(label === code ? '' : ' '+label));
  node.append(input);
  if (movie !== null) node.append(icon(movie ? 'movie' : 'photo'));
  node.append(element('small','',code));
  node.append(element('bdi','',label === code ? (movie === null ? '文件' : movie ? '视频' : '静态图') : label));
  return node;
}
function candidateRow(row) {
  const pair = element('div','pair');
  const [label,tone] = states[row.status];
  const status = element('span','status '+tone);
  status.append(icon(tone === 'good' ? 'check' : 'warning'),label);
  const copies = element('div','candidates');
  const exact = new Set(row.exact_copies), changed = new Set(row.changed_copies);
  for (const name of row.id_role_candidates) {
    const candidate = selectable(backupCodes.get(name),name,row.movie);
    if (row.id_role_candidates.length > 1) {
      const text = exact.has(name) ? '一致' :
        changed.has(name) ? '变化' : '待核';
      candidate.append(element('span',text === '一致' ? 'good' : 'warn',text));
    }
    copies.append(candidate);
  }
  if (!copies.childElementCount) {
    copies.append(element('span','empty',row.status === 'missing' ? '无匹配文件' : '无法确认'));
  }
  pair.append(selectable(row.code,row.source,row.movie),status,copies);
  return pair;
}
function groupSummary(g) {
  if (!g.number) return ['无法配对','warn','标识或布局需要复核'];
  if (g.photos !== 1 || g.movies !== 1) return ['原件待复核','warn',g.photos+' 张图，'+g.movies+' 段视频'];
  if (g.complete) {
    const duplicate = g.rows.some(r => r.id_role_candidates.length > 1);
    return ['字节完整','good',duplicate ? '有多个候选，需复核' : '两个角色均有相同副本'];
  }
  const missing = g.rows.filter(r => r.status === 'missing');
  if (missing.length === 2) return ['缺少两项','risk','未找到同标识的备份'];
  if (missing.length) return [missing[0].movie ? '缺少视频' : '缺少原图','risk','同名不能证明内容一致'];
  if (g.rows.some(r => r.status === 'bytes_changed')) {
    return ['内容变化','warn','标识相同，字节不同'];
  }
  return ['需要复核','warn','无法确认完整副本'];
}
function groupView(g) {
  const box = element('section','group');
  const head = element('div','group-head');
  if (demo && g.number) {
    const thumb = element('img');
    const photo = g.rows.find(r => !r.movie);
    thumb.src = 'data:image/jpeg;base64,' + assets.original.find(x => x.label === photo.source).data;
    thumb.alt = '';
    head.append(thumb);
  }
  const [status,tone,reason] = groupSummary(g);
  head.append(element('h3','',g.number ? '第 '+g.number+' 组' : '未分组'),
    element('span','tag '+tone,status),element('span','reason',reason));
  box.append(head);
  for (const row of g.rows) box.append(candidateRow(row));
  for (const clue of g.clues) {
    const area = element('div','clue');
    const role = clue.movie ? '视频' : '静态图';
    const reason = clue.original_count === 0 ? '原始端缺少对应'+role :
      '原始端有 '+clue.original_count+' 份对应'+role;
    area.append(element('strong','','找回线索 · '+reason),
      element('p','','仅标识关联，未核验字节。请保留并复核。'));
    for (const name of clue.backups) area.append(selectable(backupCodes.get(name),name,clue.movie));
    box.append(area);
  }
  return box;
}
// A backup directory may contain many thousands of unrelated files. Build
// controls for one page only, and only after the user opens this section.
function renderExtraRows() {
  const area = $('#extra-rows');
  area.replaceChildren();
  if (!$('#extra').open) return;
  const start = extraPage * PAGE_SIZE;
  for (const {name,status,lead} of visibleExtras.slice(start,start+PAGE_SIZE)) {
    const label = selectable(backupCodes.get(name),name,lead?.movie ?? null);
    if (lead) {
      const row = element('div','extra-lead');
      const link = element('button','jump',lead.code+' · '+lead.photos+' 图 / '+lead.movies+' 视频');
      link.setAttribute('aria-label','查看线索 '+link.textContent);
      link.onclick = () => showLeads(lead.code);
      row.append(label,link);
      area.append(row);
    } else {
      label.append(element('span','warn',status ? states[status][0] : '未参与比较'));
      area.append(label);
    }
  }
  area.scrollTop = 0;
  $('#extra-pages').hidden = visibleExtras.length <= PAGE_SIZE;
  $('#extra-page').textContent = (extraPage+1)+' / '+Math.ceil(visibleExtras.length/PAGE_SIZE);
  $('#extra-prev').disabled = !extraPage;
  $('#extra-next').disabled = start+PAGE_SIZE >= visibleExtras.length;
}
function renderGroups(extraTarget) {
  const mode = $('#filter').value;
  const q = $('#query').value.trim().toLowerCase();
  const byCode = /^[obl][1-9]\d*$/.test(q);
  const matches = (code,label) => byCode ? code.toLowerCase() === q :
    code.toLowerCase().includes(q) || label.toLowerCase().includes(q);
  const matchCopy = name => matches(backupCodes.get(name),name);
  const visible = mode === 'extra' || mode === 'leads' ? [] : groups.filter(g => {
    if (mode === 'complete' && !g.complete || mode === 'incomplete' && g.complete ||
        mode === 'review' && !g.review || mode === 'unpaired' && !g.unpaired) return false;
    return !q || g.rows.some(r => matches(r.code,r.source) || r.id_role_candidates.some(matchCopy)) ||
      g.clues.some(c => c.backups.some(matchCopy));
  });
  const other = mode === 'leads' ? extras.filter(x => x.lead) :
    mode === 'all' || mode === 'extra' ? extras : [];
  visibleExtras = q ? other.filter(x => matchCopy(x.name) || x.lead?.code.toLowerCase() === q) : other;
  const extra = $('#extra');
  extra.hidden = !visibleExtras.length;
  $('#extra summary').textContent = (mode === 'leads' ? '仅备份端线索 · ' : '未列为候选的备份文件 · ')+visibleExtras.length+' 个文件';
  $('#leads-note').hidden = !visibleExtras.some(x => x.lead);
  if (extra.hidden) extra.open = false;
  else if (q || mode === 'extra' || mode === 'leads' || extraTarget) extra.open = true;
  if (extraTarget) {
    const index = visibleExtras.findIndex(x => backupCodes.get(x.name) === extraTarget);
    extraPage = Math.floor(Math.max(0,index)/PAGE_SIZE);
  }
  renderExtraRows();
  const start = page * PAGE_SIZE;
  $('#rows').replaceChildren(...visible.slice(start,start+PAGE_SIZE).map(groupView));
  $('.columns').hidden = !visible.length;
  if (!visible.length && !visibleExtras.length) $('#rows').append(element('p','no-data','没有符合条件的结果。请调整筛选条件。'));
  $('.pages').hidden = visible.length <= PAGE_SIZE;
  $('#page').textContent = (page+1)+' / '+Math.ceil(visible.length/PAGE_SIZE);
  $('#prev').disabled = !page;
  $('#next').disabled = start + PAGE_SIZE >= visible.length;
}
function presentReport() {
  show('result');
  $('#list-count').textContent = audit.checklist.items.length;
  $('#change').hidden = demo;
  $('#split').hidden = !demo;
  $('#query').hidden = demo;
  $('#summary').textContent = (simulation ? '合成样例 · 模拟补齐后' : demo ? '合成样例' : '本地目录')+
    ' · 原始文件 '+audit.original_files+' 个，备份文件 '+audit.backup_files+' 个';
  $('#trial').hidden = !simulation;
  if (simulation) {
    const review = audit.groups.filter(g => g.review).map(g => g.number);
    $('#trial-title').textContent = '模拟补齐后，字节完整组从 '+simulation.before_complete_pairs+
      ' 增至 '+audit.complete_byte_identical_pairs;
    $('#trial-detail').textContent = '仅在内存中新增 '+simulation.added_backups.length+' 份合成副本，未覆盖任何文件。'+
      (review.length ? '第 '+review.join('、')+' 组仍需复核。' : '');
  }
  $('#qualification').hidden = demo;
  $('#qualification').textContent = (audit.unresolved_backup.length ?
    '有 '+audit.unresolved_backup.length+' 个备份文件无法识别或读取，请展开明细末尾的备份列表。' : '') +
    '浏览器只核对可见文件的配对字段和字节，无法排除硬链接或目录重叠。请用命令行复核。' +
    (skipped ? ' 未核验其他格式 '+skipped+' 个。' : '') + (named ? ' 当前报告包含相对路径。' : '');
  const unpaired = new Set(audit.unpaired_originals);
  $('#unpaired').hidden = !unpaired.size;
  $('#filter option[value=unpaired]').hidden = !unpaired.size;
  $('#unpaired').textContent = '查看 '+unpaired.size+' 个未成对原件，未计入组数';
  const paired = element('strong','',audit.complete_byte_identical_pairs+' 组');
  if (audit.original_pairs) $('#headline').replaceChildren(audit.original_pairs+' 组实况，',paired,'保留原始字节');
  else $('#headline').replaceChildren('未确认完整的原始配对');
  backupCodes = new Map(audit.backup_labels.map((name,i) => [name,'B'+(i+1)]));
  const used = new Set();
  groups = audit.groups.map(g => ({...g,rows:[],clues:[]}));
  for (const clue of audit.recovery_clues) {
    groups[clue.group-1].clues.push(clue);
    clue.backups.forEach(name => used.add(name));
  }
  audit.files.forEach((row,i) => {
    const group = row.group ? groups[row.group-1] : {number:0,complete:false,review:true,rows:[],clues:[]};
    if (!row.group) groups.push(group);
    group.unpaired = unpaired.has(row.source);
    group.rows.push({...row,code:'O'+(i+1)});
    row.id_role_candidates.forEach(name => used.add(name));
  });
  const unresolved = new Map(audit.unresolved_backup.map(x => [x.name,x.status]));
  const leads = new Map();
  // Use MoonBit's group order and membership. The page only assigns
  // navigation labels, never reconstructs identity or infers coverage.
  audit.backup_only_groups.forEach(({photos,movies},i) => {
    const lead = {code:'L'+(i+1),photos:photos.length,movies:movies.length};
    for (const name of photos) leads.set(name,{...lead,movie:false});
    for (const name of movies) leads.set(name,{...lead,movie:true});
  });
  $('#backup-leads').hidden = !leads.size;
  $('#backup-leads').textContent = '查看 '+audit.backup_only_groups.length+' 组仅备份端线索，请保留全部版本';
  $('#filter option[value=leads]').hidden = !leads.size;
  extras = audit.backup_labels.filter(name => !used.has(name)).map(name =>
    ({name,status:unresolved.get(name),lead:leads.get(name)}));
  $('#filter option[value=extra]').hidden = !extras.length;
  chosen = new Set(demo ? originalTokens() : []);
  renderGroups();
  simulate();
}

function originalTokens() {
  return audit.files.map((_,i) => 'O'+(i+1));
}
function choose(tokens) {
  chosen = new Set(tokens);
  for (const input of document.querySelectorAll('.file input')) input.checked = chosen.has(input.value);
  simulate();
}
function simulate() {
  serial++;
  impact = null;
  ready = false;
  $('#export').disabled = true;
  $('#to-plan').textContent = '查看预演 · 已选 ' + chosen.size + ' 项';
  $('#clear').disabled = !chosen.size;
  $('#all').setAttribute('aria-pressed',chosen.size === audit.original_files &&
    originalTokens().every(code => chosen.has(code)));
  $('#split').setAttribute('aria-pressed',chosen.size === 2 && chosen.has('O1') && chosen.has('B6'));
  if (chosen.size) {
    $('#impact').setAttribute('aria-busy','true');
    worker.postMessage({type:'preview',tokens:[...chosen],serial});
  } else presentImpact();
}
function metric(label,before,after) {
  const line = element('div','change-line');
  const values = element('span','metric');
  values.append(String(before),icon('arrow'),element('b',after < before ? 'risk' : '',String(after)));
  line.append(label,values);
  return line;
}
function presentImpact() {
  const area = $('#impact');
  const blocked = impact?.decision === 'block';
  const title = element('h3','verdict '+(blocked ? 'risk' : ''));
  title.append(icon(blocked ? 'warning' : 'preview-icon'),
    blocked ? '存在损失风险' : impact ? '仍需人工复核' : '尚未选择文件');
  const detail = element('p','detail',!impact ? '勾选明细中的文件，在这里查看变化。' :
    '假设移除 '+chosen.size+' 个文件'+(blocked ? '，请保留原件。' : '，未发现已核验字节损失。'));
  const metrics = element('div','metrics');
  const a = audit.original_pairs, b = audit.complete_byte_identical_pairs;
  metrics.append(metric('原始端完整组',a,impact?.remaining_original_pairs ?? a),
    metric('备份端完整组',b,impact?.remaining_backup_pairs ?? b));
  area.replaceChildren(title,detail,metrics);
  if (impact) {
    const issues = element('ul','issues');
    function issue(text,items) {
      if (!items.length) return;
      const li = element('li');
      li.append(element('strong','',text+' · '+items.length));
      for (const name of items.slice(0,8)) li.append(element('bdi','',name));
      if (items.length > 8) li.append('其余 '+(items.length-8)+' 项见导出报告');
      issues.append(li);
    }
    const number = i => '第 '+i+' 组';
    issue('将失去最后一份原始字节',impact.lost_roles);
    issue('将失去最后一个相同备份',impact.lost_backup_roles);
    issue('图与视频将分散在两端',impact.split_groups.map(number));
    issue('备份将不再完整',impact.lost_backup_groups.map(number));
    issue('原件归属不确定',impact.unverified_originals);
    issue('无法确认是相同副本',impact.unverified_backups);
    if (issues.childElementCount) area.append(issues);
    if (!matchMedia('(prefers-reduced-motion: reduce)').matches) {
      metrics.animate([{backgroundColor:'#dddfff'}, {backgroundColor:'#f3f5fb'}],{duration:240});
    }
  }
  area.setAttribute('aria-busy','false');
  $('#export').disabled = false;
  ready = true;
}
function download() {
  if (!ready) return;
  const report = {schema_version:1,host:'browser',demo,redacted:!named,skipped_files:skipped,
    skipped_links:null,identity_checked:false,review:true,audit,preview:impact};
  if (simulation) report.simulation = simulation;
  saveReport(JSON.stringify(report,null,2),'application/json','json');
}
function saveReport(contents,type,suffix) {
  const url = URL.createObjectURL(new Blob([contents],{type}));
  const link = element('a');
  link.href = url;
  link.download = 'LivePair-' + (simulation ? 'demo-simulation' : demo ? 'demo' : 'local') + '.' + suffix;
  link.click();
  setTimeout(() => URL.revokeObjectURL(url),1000);
}

$('#result').addEventListener('change',event => {
  const box = event.target;
  if (!box.matches('.file input')) return;
  if (box.checked) chosen.add(box.value);
  else chosen.delete(box.value);
  simulate();
});
$('#filter').onchange = $('#query').oninput = () => { page = extraPage = 0; renderGroups(); };
$('#extra').ontoggle = () => {
  // A synchronous checklist jump may have already focused the target.
  if (!$('#extra').open || !$('#extra-rows').childElementCount) renderExtraRows();
};
$('#extra-prev').onclick = () => { extraPage--; renderExtraRows(); };
$('#extra-next').onclick = () => { extraPage++; renderExtraRows(); };
function focusFilter(mode,query = '') {
  $('#query').value = query;
  $('#filter').value = mode;
  page = extraPage = 0;
  renderGroups();
  $(query ? '#query' : '#filter').focus();
  $('.toolbar').scrollIntoView({block:'start'});
}
function showLeads(code = '') {
  focusFilter('leads',code);
}
$('#unpaired').onclick = () => focusFilter('unpaired');
$('#backup-leads').onclick = () => showLeads();
function changePage(by) {
  page += by;
  renderGroups();
  $('.toolbar').scrollIntoView({block:'start'});
}
new IntersectionObserver(([entry]) => {
  $('#to-plan').hidden = entry.isIntersecting;
}).observe($('#plan'));
$('#to-plan').onclick = () => {
  $('#plan').scrollIntoView({block:'start'});
  $('#all').focus({preventScroll:true});
};
$('#prev').onclick = () => changePage(-1);
$('#next').onclick = () => changePage(1);
$('#all').onclick = () => choose(originalTokens());
$('#split').onclick = () => choose(['O1','B6']);
$('#clear').onclick = () => choose([]);
$('#export').onclick = download;
$('#show-list').onclick = openChecklist;
$('#recheck').onclick = recheckDemo;
$('#reset-demo').onclick = runDemo;
$('#close-list').onclick = () => $('#list-dialog').close();
$('#list-dialog').onclose = () => {
  if ($('#list-dialog').open) return;
  $('#reveal-paths').checked = false;
  $('#reveal-paths').onchange = null;
  $('#tasks').replaceChildren();
  for (const id of ['#list-prev','#list-next','#export-list']) $(id).onclick = null;
};
$('#legal pre').textContent = assets.licenses;
$('#guide').onclick = () => $('#manual').showModal();
$('#dismiss').onclick = () => $('#manual').close();
$('#demo').onclick = runDemo;
$('#local').onclick = $('#change').onclick = $('#cancel').onclick = localSetup;
$('#start').onclick = runLocal;
for (const side of inputs) {
  const input = $('#input-'+side);
  $('#choose-'+side).onclick = () => input.click();
  input.onchange = () => {
    $('#error').hidden = true;
    $('#info-'+side).textContent = input.files.length ? '已选择 '+input.files.length+' 个文件' : '尚未选择';
    $('#start').disabled = inputs.some(id => !$('#input-'+id).files.length);
  };
}
runDemo();
