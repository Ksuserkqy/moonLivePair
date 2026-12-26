// Only present the current MoonBit evidence. Selection affects the cleanup
// preview, never this checklist. Resolve a jump by its unique O/B token.
function locateEvidence(code) {
  $('#list-dialog').close();
  $('#query').value = '';
  $('#filter').value = 'all';
  const index = groups.findIndex(g =>
    g.rows.some(row => row.code === code ||
      row.id_role_candidates.some(name => backupCodes.get(name) === code)) ||
    g.clues.some(c => c.backups.some(name => backupCodes.get(name) === code)));
  page = index < 0 ? 0 : Math.floor(index / PAGE_SIZE);
  extraPage = 0;
  renderGroups(index < 0 ? code : null);
  const target = $('.file input[value="'+code+'"]');
  target.focus({preventScroll:true});
  target.scrollIntoView({block:'center'});
}

// Avoid letting control characters inject lines or reorder displayed paths.
function printablePath(label) {
  return label.replace(/[\x00-\x1f\x7f-\x9f\u061c\u200e\u200f\u2028-\u202e\u2066-\u2069]/gu,
    c => '\\u'+c.charCodeAt(0).toString(16).padStart(4,'0'));
}
function openChecklist() {
  const {items,total_bytes,retry} = audit.checklist;
  const reveal = $('#reveal-paths');
  reveal.checked = false;
  $('#path-consent').hidden = !localLabels || !(items.length || retry.length);
  function screenName(code,label) {
    if (localLabels && reveal.checked) {
      return printablePath(localLabels[code[0]][Number(code.slice(1))-1]);
    }
    return label === code ? '' : printablePath(label);
  }
  const codes = new Map(audit.files.map((row,i) => [row.source,'O'+(i+1)]));
  const lookup = new Map(audit.files.map(row => [row.source,row]));
  const total = BigInt(total_bytes).toLocaleString('zh-CN');
  const summary = items.length ? items.length+' 个原件待补存，共 '+total+' 字节' :
    '已配对原件中暂无确定的补存项';
  const notes = [];
  if (retry.length) notes.push(retry.length+' 个原件需重试。');
  if (audit.unpaired_originals.length) notes.push(audit.unpaired_originals.length+' 个未成对原件未计入。');
  if (audit.unresolved_backup.length) notes.push(audit.unresolved_backup.length+' 个备份文件无法识别或读取。');
  if (audit.backup_only_groups.length) notes.push(audit.backup_only_groups.length+' 组仅备份端线索未计入，请保留全部版本。');
  notes.push('按当前扫描统计，不受预演影响。请另存到独立位置，避免覆盖，完成后重新核验。');
  if (!demo && named) notes.push('导出将包含相对路径，仅供本地查看。');
  const canRecheck = demo && !simulation && items.length>0;
  $('#recheck').hidden = !canRecheck;
  if (canRecheck) notes.push('可在内存中模拟补齐合成样例，重新核验全部原件。');
  if (simulation) notes.unshift('当前为合成样例的模拟补齐结果。');
  $('#list-summary').textContent = summary;
  $('#list-note').textContent = notes.join('');

  const jump = (code,text) => {
    const link = element('button','jump',text);
    link.dataset.code = code;
    link.onclick = () => locateEvidence(code);
    return link;
  };
  function renderTask(row,retryOnly) {
    const code = codes.get(row.source);
    const task = element('div','task');
    const heading = element('div','task-heading');
    const path = screenName(code,row.source);
    const label = element('bdi','',code);
    if (path) label.append(' ',element('span','task-path',path));
    heading.append(icon(row.movie ? 'movie' : 'photo'),label,jump(code,'查看第 '+row.group+' 组'));
    const reason = retryOnly ? '读取失败，请先重试' :
      states[row.reason][0]+' · '+row.bytes.toLocaleString('zh-CN')+' 字节';
    task.append(heading,element('p','',(row.movie?'视频':'静态图')+' · '+reason));
    if (!retryOnly && row.occupied_by.length) {
      const occupied = element('div','occupied');
      const paths = [];
      occupied.append(icon('warning'),'同路径已有');
      for (const name of row.occupied_by) {
        const target = backupCodes.get(name);
        const link = jump(target,target);
        link.setAttribute('aria-label','查看冲突文件 '+target);
        occupied.append(link);
        const path = screenName(target,name);
        if (!demo && path) paths.push(element('bdi','',target+' '+path));
      }
      occupied.append('请勿覆盖');
      for (const path of paths) occupied.append(path);
      task.append(occupied);
    }
    return task;
  }

  const size = 6, length = items.length + retry.length;
  let current = 0;
  function showPage(n) {
    current = n;
    const tasks = $('#tasks');
    tasks.replaceChildren();
    for (let i=n*size;i<Math.min(length,(n+1)*size);i++) {
      const retryOnly = i >= items.length;
      tasks.append(renderTask(retryOnly ? lookup.get(retry[i-items.length]) : items[i],retryOnly));
    }
    $('#list-pages').hidden = length<=size;
    $('#list-page').textContent = (n+1)+' / '+Math.ceil(length/size);
    $('#list-prev').disabled = n===0;
    $('#list-next').disabled = (n+1)*size>=length;
    $('#list-dialog').scrollTop = 0;
  }
  $('#list-prev').onclick = () => showPage(current-1);
  $('#list-next').onclick = () => showPage(current+1);
  reveal.onchange = () => showPage(current);
  $('#export-list').onclick = () => {
    // Always export the original report labels, never screen-only paths.
    const name = (code,label) => code===label ? code : code+' '+printablePath(label);
    const lines = ['LivePair · 只读补备份清单',simulation?'合成样例 · 模拟补齐后':demo?'合成样例':'本地目录',summary,''];
    for (const item of items) {
      lines.push('第 '+item.group+' 组 · '+name(codes.get(item.source),item.source)+
        ' · '+(item.movie?'视频':'静态图')+' · '+states[item.reason][0]+' · '+item.bytes+' 字节');
      for (const label of item.occupied_by) {
        lines.push('  同路径已有 '+name(backupCodes.get(label),label)+'。请勿覆盖。');
      }
    }
    for (const label of retry) lines.push('请先重试 '+name(codes.get(label),label));
    lines.push('',...notes,'编号仅适用于本次扫描。字节一致不能证明实况可播放。');
    saveReport(lines.join('\n')+'\n','text/plain;charset=utf-8','checklist.txt');
  };
  showPage(0);
  $('#list-dialog').showModal();
}
