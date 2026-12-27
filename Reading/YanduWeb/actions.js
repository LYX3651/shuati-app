async function run(a,v=''){
 try{
 const b=byId(v);
 switch(a){
 case 'nav':show(v);break;
 case 'close':dismiss();if(view==='mine')mine();break;
 case 'layout':db.prefs.grid=!db.prefs.grid;save();shelf();break;
 case 'filter':filter=v;shelf();break;
 case 'open':openBook(v);break;
 case 'jacket':jacketMenu(b);break;
 case 'defaultJacket':await changeJacket(b,null);break;
 case 'music':await musicSheet();break;
 case 'song':await musicCommand(v);break;
 case 'track':await musicCall('play',{id:v});break;
 case 'dropSong':{
   const track=audioState.tracks.find(t=>t.id===v);
   if(track)sheet('移除音乐？','<p>'+esc(track.title)+'</p><p class="fine">仅移除曲库中的副本，不影响原始文件。</p><div class="actions">'+txt('music','取消','','soft')+txt('removeSong','确认移除',v,'danger')+'</div>');
   break
 }
 case 'removeSong':await musicCall('delete',{id:v});await musicSheet();break;
 case 'back':show(returnView);save(true);break;
 case 'bookMenu':bookMenu(b);break;
 case 'star':b.star=!b.star;dismiss();save();show(view);say(b.star?'已收藏':'已取消收藏');break;
 case 'search':sheet('搜索书架','<label class="search">'+ic('Search')+'<input type="search" id="search" placeholder="书名、章节或正文"></label><div id="results"></div>','tall');$('#search').oninput=e=>searchBooks(e.target.value);searchBooks();$('#search').focus();break;
 case 'add':addBook();break;
 case 'pastePDF':await pastePDF();break;
 case 'inboxHelp':{
   const state=await bridge('inboxStatus');
   sheet('微信分享导入','<h3>'+(state.available?'研读收件箱可用':'未能访问共享收件箱')+'</h3><p>在微信打开已下载的 PDF，点「分享」或「用其他应用打开」，在系统分享列表中选择「导入研读」。首次使用可在「更多」中查找。</p><p>看到导入完成后回到研读，文件将自动加入书架。每次一份，最多 160 MB、3000 页。</p>'+
    txt('pastePDF','粘贴导入临时 PDF','','primary','FileInput')+(state.available?txt('retryInbox','检查新文件','','primary','RefreshCw'):'<p class="fine">无共享权限时，微信内选「导入研读 → 复制并继续」，再在 5 分钟内粘贴导入（限 24 MB）。也可以从「用其他应用打开」直接选择「刷题」。</p>'));
   break
 }
 case 'retryInbox':dismiss();await window.ydIncoming();break;
 case 'paste':sheet('粘贴文字','<label>标题<input id="docTitle" placeholder="例如：课堂讲义"></label><label>正文<textarea rows="9" id="raw" placeholder="输入或粘贴正文，使用 # 标记标题"></textarea></label>'+txt('create','加入书架','','primary','Plus'));break;
 case 'create':{
   const units=sections($('#raw').value.split(/\r?\n/));if(!units.length)return say('请填写正文');
   const created=insert($('#docTitle').value.trim(),'笔记',units);openBook(created.id);break
 }
 case 'import':dismiss();if(native){const doc=await bridge('pick');if(doc?.name)await importDoc(doc)}else{$('#upload').value='';$('#upload').click()}break;
 case 'original':dismiss();await bridge('preview',{file:b.file});break;
 case 'rename':sheet('重命名','<input id="name" value="'+esc(b.title)+'">'+txt('saveName','保存',v,'primary'));break;
 case 'saveName':b.title=$('#name').value.trim()||b.title;save();show(view);break;
 case 'delete':sheet('移除这本文档？','<p>同时移除应用内的副本、相关笔记和对话。不会删除「文件」中的原件。</p><div class="actions">'+txt('close','取消','','soft')+txt('remove','确认移除',v,'danger')+'</div>');break;
 case 'remove':if(inFlight)return say('请等待对话结束');if(b.studyIndex)await forgetIndex(b);if(b.file&&native)await bridge('remove',{file:b.file});if(b.jacket)jacketFile("delete",b.jacket).catch(()=>{});db.books=db.books.filter(t=>t!==b);db.notes=db.notes.filter(t=>t.book!==v);db.messages=db.messages.filter(t=>t.book!==v);save(true);show('shelf');break;
 case 'voice':await speak();break;
 case 'more':sheet(active.title,listItem('music','Music','阅读音乐')+(active.file?listItem('original','Files','查看原件',active.id):'')+listItem('star','Star',active.star?'取消收藏':'收藏本书',active.id)+listItem('freeNote','PenLine',paperSession?'添加本页便签':'添加章节便签')+(paperSession?listItem('pdfView',folio?'GalleryVerticalEnd':'BookOpen',folio?'改用滚动阅读':'改用书本翻页')+listItem('ink','PenLine','手写笔记'):listItem('style','Palette','排版与外观'))+listItem('model','SlidersHorizontal','刷题 AI 设置'));break;
 case 'pdfStep':if(folio){stopVoice();voiceEnded();bookStep(Number(v))}else await pdfJump(active.unit+Number(v));break;
 case 'pdfView':toggleView();break;
 case 'bookFit':resetZoom();break;
 case 'ink':case 'inkDone':case 'inkTool':case 'inkColor':case 'inkSize':case 'inkFinger':case 'inkUndo':case 'inkRedo':case 'inkClear':inkAction(a,v);break;
 case 'pdfGo':await pdfJump(Number($('#pdfTarget').value)-1);break;
 case 'pdfJump':await pdfJump(Number(v));break;
 case 'pdfFit':db.prefs.pdfWhole=!pdfWhole();save();pdfFooter();await paperCall('fit',metrics());break;
 case 'pdfNote':pdfNote(v);break;
 case 'pdfClear':pdfClear();break;
 case 'pdfAsk':if(pdfSelected){const {quote,rects}=pdfSelected;pdfClear();chat(active,quote,rects[0]?.[0]??active.unit)}break;
 case 'toc':if(paperSession){pdfToc();break}sheet('目录',active.units.map((u,j)=>listItem('chapter',j===active.unit?'BookOpen':'AlignLeft',u.title,j,String(j+1),j===active.unit?'highlighted':'')).join(''));break;
 case 'chapter':active.unit=+v;active.pos=0;show('read');save();break;
 case 'finish':active.pos=1;show('shelf');save(true);break;
 case 'style':readingStyle();break;
 case 'theme':db.prefs.theme=v;theme();save();readingStyle();break;
 case 'fontface':db.prefs.serif=v==='yes';theme();save();readingStyle();break;
 case 'bookNotes':sheet('本书笔记',listItem('freeNote','Plus',paperSession?'添加本页便签':'添加章节便签')+((paperSession?inkedPages().map(p=>listItem('pdfJump','PenLine','手写 · 第 '+(p+1)+' 页',p)).join(''):'')+db.notes.filter(n=>n.book===active.id).map(noteCard).join('')||'<p class="fine">长按正文，选取文字后就能划线、提问或记录想法。</p>'),'tall');break;
 case 'mark':makeNote(v);break;
 case 'freeNote':editNote({id:uid(),kind:'memo',book:active.id,unit:active.unit,quote:'',body:'',line:0,start:0,end:0,color:'honey'});break;
 case 'editNote':if(!getSelection().isCollapsed&&view==='read'&&!layer.children.length)return;editNote(noteBy(v));break;
 case 'color':pendingNote.color=v;document.querySelectorAll('.swatches button').forEach(el=>el.classList.toggle('on',el.dataset.v===v));break;
 case 'saveNote':pendingNote.body=$('#memo').value.trim();if(!pendingNote.body&&!pendingNote.quote)return say('请写下便签内容');db.notes=db.notes.filter(n=>n.id!==pendingNote.id);db.notes.unshift({...pendingNote,time:Date.now()});refreshNotes();say('笔记已保存');break;
 case 'removeNote':db.notes=db.notes.filter(n=>n.id!==v);refreshNotes();say('笔记已移除');break;
 case 'locate':{const n=noteBy(v);openBook(n.book,n);break}
 case 'export':await exportNotes();break;
 case 'makeCard':cardForm(noteBy(v));break;
 case 'editCard':cardForm(null,db.cards.find(c=>c.id===v));break;
 case 'saveCard':{
   const q=$('#question').value.trim(),ans=$('#answerText').value.trim();if(!q||!ans)return say('请填写问题和答案');
   db.cards=db.cards.filter(c=>c.id!==v);db.cards.unshift({q,a:ans,due:Date.now(),step:0,id:v||uid()});save(true);dismiss();if(view==='review')review();say('已加入复习');break
 }
 case 'dropCard':db.cards=db.cards.filter(c=>c.id!==v);save(true);dismiss();review();break;
 case 'allCards':sheet('全部卡片',db.cards.map(c=>listItem('editCard','Layers',c.q,c.id)).join('')||'<p>暂无卡片</p>');break;
 case 'flip':$('[data-a="flip"]').hidden=true;$('#answer').hidden=false;break;
 case 'grade':{
   const c=db.cards.find(c=>c.id===reviewIds[reviewIndex]);if(!c)return;
   if(v==='again'){c.step=0;c.due=Date.now();reviewIds.push(c.id)}else{c.due=Date.now()+[1,3,7,14,30][c.step]*86400000;c.step=Math.min(c.step+1,4)}
   reviewIndex++;save(true);turnCard();break
 }
 case 'selectionAsk':if(pick){const q=pick.quote;clearPick();chat(active,q)}break;
 case 'fromNote':{const n=noteBy(v);chat(byId(n.book),[n.quote,n.body].filter(Boolean).join('\n'),n.unit);break}
 case 'chat':chat(b);break;
 case 'model':
   if(inFlight)return say('请先停止当前任务');
   if(native)await bridge('settings');else say('请在刷题中配置 AI 服务商');
   break;
 case 'webToggle':
   if(!inFlight){useSearch=!useSearch;refreshBar()}
   break;
 case 'source':if(safeLink(v)){if(native)await bridge('source',{url:v});else window.open(v,'_blank','noopener,noreferrer')}break;
 case 'clearChat':if(inFlight)return say('请先停止回答');db.messages=db.messages.filter(m=>m.book!==chatBook.id);messages();save(true);break;
 case 'suggest':$('#query').value=['请用一个日常例子解释这段内容。','提炼三个关键点，标出容易混淆的地方。','根据这段内容出一道理解题，先不要告诉我答案。','用表格整理关键知识并解释。','选择合适的图表进行解释，标明数值来源。'][+v];$('#query').focus();break;
 case 'send':await ask();break;
 case 'cancel':if(inFlight)studyStop(inFlight);break;
 case 'scope':if(!inFlight){study.mode=v;renderScope();if(!aiThread().length)messages();if(v==='range')$('#studyRange').focus()}break;
 case 'studyYes':case 'studyNo':inFlight?.confirm?.(a==='studyYes');break;
 case 'studyExpand':if(!inFlight){db.prefs.studyExpand=!db.prefs.studyExpand;save();renderScope();say(db.prefs.studyExpand?'AI 扩词已开启，每次提问多调用一次模型':'仅用原问题检索')}break;
 case 'indexBuild':await buildStudy();break;
 case 'indexRemove':if(!inFlight){await forgetIndex(chatBook);save(true);studyRefresh();say('本地索引已删除，书籍和对话已保留')}break;
 case 'studyJump':{
  if(inFlight)return say('请先停止当前任务');
  const page=Number(v);
  if(!Number.isInteger(page)||!chatBook.units[page])break;
  if(view==='read'&&active===chatBook&&nativePdf(chatBook))await pdfJump(page);
  else{chatBook.unit=page;chatBook.pos=0;openBook(chatBook.id)}
  break
 }
 case 'toMemo':{const m=db.messages.find(m=>m.id===v);editNote({book:m.book,unit:m.unit,id:uid(),kind:'memo',color:'mint',quote:'',body:plainAnswer(m),line:0,start:0,end:0});break}
 case 'help':sheet('使用与隐私','<h3>封面和阅读音乐</h3><p>书架上点书名旁的更多按钮更换封面，支持 GIF 和动态 WebP。点书架音符或阅读页菜单中的「阅读音乐」导入歌曲，音乐音量只作用于曲库播放器。</p><h3>选取与复习</h3><p>长按并拖动文字选区，可直接问 AI、便签、高亮或划线。PDF 在「笔记」内编辑标记，其他文字文档可轻点标记改色。笔记可以导出或制成复习卡。</p><h3>书本与手写</h3><p>iPad 横屏打开 PDF 时默认显示为左右对开的书。左右滑动或点书页外侧翻页，双指缩放，轻点中间隐藏工具栏。底部可切换滚动阅读。点「手写」进入书写模式，笔迹按页自动保存，滚动阅读时也能看到。手写内容暂不随笔记导出。</p><h3>复习</h3><p>记住的卡片在 1、3、7、14、30 天后依次复习。</p><h3>本机保存</h3><p>文档、笔记和问答保留在本机。导入的是副本。PDF 可从微信「分享 → 导入研读」导入，默认显示原件。扫描件可查看原件，不含文字识别。</p><h3>AI 与隐私</h3><p>使用刷题当前的 AI 服务商。发送时会提交问题、书名、所选范围的原文和同范围最近对话。长文需确认分批发送。知识库在本机建立，检索后发送匹配片段。开启联网后，问题也会发给刷题的搜索服务。文档、笔记和对话不在题库备份中。请在卸载前导出笔记。</p>');break;
 }
 }catch(e){say(e.message||'操作未完成')}
}
document.addEventListener('click',e=>{const t=e.target.closest('[data-a]');if(t&&!(t.classList.contains('veil')&&$('.busy'))){if(t.dataset.a==="open")liftJacket(t);run(t.dataset.a,t.dataset.v)}});
document.addEventListener('keydown',e=>{if(e.key==='Escape'){if(layer.children.length)dismiss();else if(view==='read')show(returnView)}});
$('#upload').onchange=e=>importDoc(e.target.files[0]);
if(window.visualViewport){
 const adjust=()=>{const vv=window.visualViewport;document.documentElement.style.setProperty('--vh',vv.height+'px');document.documentElement.style.setProperty('--vy',vv.offsetTop+'px')};
 visualViewport.addEventListener('resize',adjust);visualViewport.addEventListener('scroll',adjust);adjust();
}
init();
