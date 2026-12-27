'use strict';
const $=s=>document.querySelector(s),app=$('#app'),layer=$('#layers'),nav=$('#nav'),tool=$('#tools');
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const ic=n=>ICONS[n]||'';
const btn=(action,icon,title,value='',cls='',text='')=>'<button class="'+cls+'" data-a="'+action+'" data-v="'+esc(value)+'" aria-label="'+esc(title)+'" title="'+esc(title)+'">'+ic(icon)+(text?'<span>'+esc(text)+'</span>':'')+'</button>';
const txt=(a,t,v='',c='',i='')=>btn(a,i,t,v,c,t);
const uid=()=>Date.now().toString(36)+Math.random().toString(36).slice(2,9);
const date=stamp=>{const d=new Date(stamp);return (d.getMonth()+1)+'月'+d.getDate()+'日'};
let db,view='shelf',active,filter='all',squery='',pick,toastTimer,saveTimer,serial=Promise.resolve(),readingAt=0,reviewIndex=0,reviewIds=[],sheetName='',returnView='shelf',inFlight=null,recentAsk='',progressBar;
const initial=()=>({books:[],notes:[],cards:[],messages:[],prefs:{font:19,space:1.98,theme:'auto',serif:true,grid:true},seconds:0});
function say(text){const el=$('#toast');el.textContent=text;el.hidden=false;clearTimeout(toastTimer);toastTimer=setTimeout(()=>el.hidden=true,Math.min(9000,2600+Math.max(0,String(text).length-24)*70))}
function save(immediate=false){
 clearTimeout(saveTimer);
 function persist(){
   const text=JSON.stringify(db);
   serial=serial.then(async()=>{if(native)await bridge('store',{text});else localStorage.setItem('yandu-mobile-1',text);return true}).catch(()=>{say('保存失败，请检查设备剩余空间');return false});return serial;
 }
 if(immediate)return persist();else saveTimer=setTimeout(persist,350);
}
function theme(){
 const p=db.prefs,chosen=p.theme==='auto'?(matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light'):p.theme;
 document.documentElement.dataset.theme=chosen;
 document.documentElement.style.setProperty('--size',p.font+'px');document.documentElement.style.setProperty('--lead',p.space);
 document.documentElement.dataset.serif=p.serif?'yes':'no';
 if(native)bridge('theme',{dark:chosen==='dark'}).catch(()=>{});
}
function timing(){if(readingAt){db.seconds+=Math.min(60,Math.max(0,Math.floor((Date.now()-readingAt)/1000)));readingAt=0}}
let readerVisible=true;
window.ydVisibility=shown=>{
 readerVisible=shown;
 if(!db)return;
 if(shown)refreshProfile();
 else if(inFlight&&!inFlight.build)studyStop(inFlight);
 syncTime();
};
function syncTime(){timing();if(readerVisible&&view==='read'&&!document.hidden)readingAt=Date.now();save(true)}
function init(){
 (async()=>{
   try{const text=native?await bridge('load'):localStorage.getItem('yandu-mobile-1');db=text?JSON.parse(text):initial()}
   catch(e){app.innerHTML='<p class="empty">读取书库失败，请重启应用。原始文件未覆盖。</p>';return}
   theme();show('shelf');if(native){refreshProfile();window.ydIncoming()}
   matchMedia('(prefers-color-scheme: dark)').addListener(theme);
   document.addEventListener('visibilitychange',syncTime);window.addEventListener('pagehide',syncTime);
   setInterval(()=>{if(readingAt)syncTime()},30000);
 })();
}
function pageHeader(title,extra='',before=''){
 const head=nav.querySelector('header');
 head.innerHTML=before+'<h1>'+title+'</h1>'+extra;
 return '';
}
function tabs(){
 nav.hidden=view==='read';
 nav.innerHTML='<header></header><div class="navline">'+[['shelf','LibraryBig','书架'],['notes','NotebookPen','笔记'],['ai','Sparkles','问 AI'],['review','Layers','复习'],['mine','Settings','偏好']].map(([key,i,t])=>txt('nav',t,key,(view===key?'current ':'')+(key==='ai'?'nav-ai':''),i)).join('')+'</div>';
}
function show(where){
 timing();stopVoice();closePaper();dismiss();clearPick();view=where;tabs();app.scrollTop=0;app.className=where;
 if(view==='shelf')shelf();
 else if(view==='notes')notesPage();
 else if(view==='review')review();
 else if(view==='mine')mine();
 else if(view==='read'){readingAt=Date.now();renderReader()}
 else if(view==='ai'){
   pageHeader('研读助手',btn('model','Settings2','刷题 AI 设置'));
   app.innerHTML='<div class="page">'+(db.books.length?
      '<p class="sub">选择一本书开始，或继续上次的对话。</p><div class="group bookChoices">'+db.books.slice().sort((a,b)=>b.last-a.last).map(b=>bookRow(b,'chat')).join('')+'</div>':
      empty('Sparkles','向文档提问','导入文档后，可选取一段、指定章节或整本书提问。',txt('add','添加文档','','primary','Plus')))+
      '</div>';
 }
}
function byId(id){return db.books.find(b=>b.id===id)}
function noteBy(id){return db.notes.find(n=>n.id===id)}
function progress(b){if(b.kind==='PDF'&&b.last)return Math.floor((b.unit+1)*100/b.units.length);return Math.min(100,Math.floor((b.unit+(b.pos||0))/b.units.length*100))}
function bookRow(b,a='open'){
 return '<div class="entry"><button data-a="'+a+'" data-v="'+b.id+'">'+cover(b)+'<span class="meta"><b>'+esc(b.title)+'</b><small>'+esc(b.topic)+' · '+b.units.length+(b.kind==='PDF'?' 页':' 节')+(b.last?' · '+progress(b)+'%':'')+'</small></span></button>'+btn('bookMenu','Ellipsis','文档选项',b.id)+'</div>';
}
function bookTile(b){
 return '<article class="tile"><button class="face" data-a="open" data-v="'+b.id+'">'+cover(b)+(b.star?'<i class="ribbon"></i>':'')+'</button><div class="tilefoot"><span>'+esc(b.last?progress(b)+'%':b.topic)+'</span>'+btn('bookMenu','Ellipsis','文档选项',b.id)+'</div></article>';
}
function firstShelf(){
 const title='我的书架';
 return '<div class="page firstShelf">'+
  '<button class="hero welcome" data-a="add" aria-label="添加第一份文档">'+landscape(true)+'<div class="heroCopy">'+
  '<small>'+ic('LibraryBig')+title+'</small><h2>添加第一份文档</h2>'+
  '<span>阅读、摘录，随时向 AI 提问</span></div></button>'+
  '<h3>添加到书架</h3><div class="group">'+
  listItem('import','FolderOpen','从文件导入','','PDF、Office、电子书')+
  listItem('paste','FilePlus2','粘贴文字','','讲义、随笔或摘录')+
  (native?listItem('inboxHelp','FileInput','分享导入','','微信等应用的 PDF'):'')+
  '</div></div>';
}
function shelf(){
 const b=db.books.slice().sort((a,b)=>b.last-a.last)[0];
 if(!b){pageHeader('研读',btn('music','Music','阅读音乐'));app.innerHTML=firstShelf();return}
 app.innerHTML=pageHeader('研读',btn('music','Music','阅读音乐')+btn('search','Search','搜索书架')+btn('add','Plus','导入文档','','plus'),'<span class="brand">'+ic('BookOpen')+'<i></i></span>')+
 '<div class="page">'+(b?'<button class="hero" data-a="open" data-v="'+b.id+'">'+landscape(true)+'<span class="heroCopy"><small>'+ic('BookMarked')+(b.last?'继续阅读':'今日选读')+'</small><b>'+esc(b.title)+'</b><span>'+String(b.unit+1).padStart(2,'0')+'　'+esc(b.units[b.unit].title)+'</span><em>'+(b.last?'接着读':'开始阅读')+ic('ArrowRight')+'</em></span></button>':'')+
 '<div class="shelftitle"><h2>我的书架</h2><small>'+db.books.length+' 本</small>'+btn('layout',db.prefs.grid?'List':'LayoutGrid','切换书架布局')+'</div><div class="filters">'+[['all','全部'],['star','收藏'],['last','最近阅读']].map(([key,t])=>txt('filter',t,key,filter===key?'selected':'')).join('')+'</div><div id="books"></div></div>';
 fillBooks();
}
function fillBooks(){
 const books=db.books.filter(b=>filter==='star'?b.star:filter==='last'?b.last:true).sort((a,b)=>filter==='last'?b.last-a.last:b.stamp-a.stamp);
 const grid=db.prefs.grid;
 $('#books').className=grid?'bookgrid':'rows';
 $('#books').innerHTML=books.length?books.map(b=>grid?bookTile(b):bookRow(b)).join(''):empty('BookOpen',filter==='star'?'暂时没有收藏':filter==='last'?'最近还没读过书':'书架还是空的',filter==='star'?'点击书封下方的更多按钮，即可收藏。':'从「文件」导入一份你想读的文档。',txt('add','添加文档','','primary','Plus'));
}
function empty(icon,title,sub,action=''){return '<section class="empty">'+ic(icon)+'<h3>'+title+'</h3><p>'+sub+'</p>'+action+'</section>'}
function listItem(action,icon,title,val='',hint='',cls=''){
 return '<button class="item '+cls+'" data-a="'+action+'" data-v="'+esc(val)+'">'+ic(icon)+'<span>'+esc(title)+'</span><small>'+esc(hint)+'</small>'+ic('ChevronRight')+'</button>';
}
function mine(){
 const minutes=Math.floor(db.seconds/60);
 app.innerHTML=pageHeader('阅读偏好',btn('help','CircleHelp','使用与隐私'))+'<div class="page"><section class="stats">'+[['阅读分钟',minutes],['已读文档',db.books.filter(b=>b.last).length],['摘录笔记',db.notes.length]].map(([title,n])=>'<div><b>'+n+'</b><small>'+title+'</small></div>').join('')+'</section><h3>阅读偏好</h3><div class="group">'+listItem('music','Music','阅读音乐')+listItem('style','Type','字体与外观','',db.prefs.font+' 号')+listItem('model','Sparkles','刷题 AI 服务商','',profile.configured?profile.name:'去设置')+'</div><h3>管理</h3><div class="group">'+listItem('add','FolderOpen','导入文档')+(native?listItem('inboxHelp','FileInput','微信分享导入'):'')+listItem('export','Share2','导出全部笔记')+listItem('help','CircleHelp','使用与隐私')+'</div><p class="signature">研读 · 文档保存在本机，不包含在刷题备份中</p></div>';
}
function sheet(title,content,kind='',name=''){
 if(sheetName==='chat'&&name!=='chat'&&inFlight)studyStop(inFlight);
 const swapping=!!layer.children.length;sheetName=name;paperBlock(true);
 layer.innerHTML='<div class="veil" data-a="close"></div><section role="dialog" aria-modal="true" aria-label="'+esc(title)+'" class="sheet '+kind+(swapping?' swapSheet':'')+'"><div class="handle"></div><div class="cap"><h2>'+esc(title)+'</h2>'+btn('close','X','关闭')+'</div><div class="inside">'+content+'</div></section>';
 app.setAttribute('aria-hidden','true');nav.setAttribute('aria-hidden','true');tool.hidden=true;
}
function dismiss(){
 if(sheetName==='chat'&&inFlight)studyStop(inFlight);
 const surface=layer.querySelector('.sheet');
 if(surface&&!surface.classList.contains('busy')&&!matchMedia('(prefers-reduced-motion: reduce)').matches){
   const old=document.createElement('div');old.className='leaving';old.setAttribute('aria-hidden','true');
   while(layer.firstChild)old.appendChild(layer.firstChild);
   old.querySelectorAll('[id],[data-a]').forEach(el=>{el.removeAttribute('id');el.removeAttribute('data-a')});
   document.body.appendChild(old);setTimeout(()=>old.remove(),215);
 }
 if(inboxDeferred){inboxDeferred=false;setTimeout(()=>window.ydIncoming(),100)}paperBlock(false);sheetName='';layer.innerHTML='';app.removeAttribute('aria-hidden');nav.removeAttribute('aria-hidden')}
function addBook(){
 sheet('添加到书架',listItem('import','FolderOpen','从文件导入')+(native?listItem('pastePDF','FileInput','粘贴导入微信 PDF'):'')+listItem('paste','FilePlus2','粘贴文字')+'<p class="fine">'+(native?'PDF 原版阅读，在微信点「分享 → 导入研读」，回到研读自动入库或点「粘贴导入」。也支持「用其他应用打开」。另支持':'')+'Word、Excel、PPT、EPUB、TXT、Markdown、CSV。现代 Office 格式支持文字重排'+(native?'，原件可在阅读器中预览':'')+'。</p>');
}
async function importDoc(file){
 if(!file)return;
 sheet('正在整理文档','<div class="loading"><i></i>正在将文档加入书架…</div>','busy');
 try{
   const units=await ingest(file);
   const b=insert(file.name.replace(/\.[^.]+$/,''),file.name.split('.').pop().toUpperCase(),units,file.file);
   openBook(b.id);
 }catch(e){if(file.file&&native)await bridge('remove',{file:file.file}).catch(()=>{});dismiss();say(e.message)}
}
function insert(title,kind,units,file){
 const book={id:uid(),title:title||'未命名文档',topic:kind,en:kind,kind,cover:(db.books.length+1)%6,stamp:Date.now(),last:0,unit:0,pos:0,file,units};
 db.books.unshift(book);filter='all';save(true);return book;
}
function bookMenu(b){
 sheet(b.title,listItem('star','Star',b.star?'取消收藏':'加入收藏',b.id)+listItem('jacket','Palette','更换封面',b.id,'支持动图')+listItem('rename','Pencil','重命名',b.id)+listItem('chat','Sparkles','向 AI 提问',b.id)+(b.file?listItem('original','Files','查看原件',b.id):'')+listItem('delete','Trash2','从书架移除',b.id,'','danger'));
}
function searchBooks(q=''){
 const term=q.toLowerCase().trim();
 $('#results').innerHTML=db.books.filter(b=>(b.title+' '+b.topic).toLowerCase().includes(term)||b.units.some(u=>(u.title+u.lines.join('')).toLowerCase().includes(term))).map(b=>bookRow(b)).join('')||'<p class="fine">未找到相关内容</p>';
}
function noteCard(n){
 const book=byId(n.book);
 return '<article class="notecard" data-color="'+n.color+'"><button data-a="locate" data-v="'+n.id+'"><small>'+esc(book?.title)+'　·　'+esc(book?.units[n.unit]?.title||'')+'</small>'+(n.quote?'<blockquote>'+esc(n.quote)+'</blockquote>':'')+(n.body?'<p>'+esc(n.body)+'</p>':'')+'</button><div class="row"><time>'+date(n.time)+'</time>'+btn('fromNote','Sparkles','询问 AI',n.id)+btn('makeCard','Layers','制成复习卡',n.id)+btn('editNote','PenLine','编辑笔记',n.id)+'</div></article>';
}
function notesPage(){
 app.innerHTML=pageHeader('笔记',btn('export','Share2','导出笔记'))+'<div class="page"><label class="search">'+ic('Search')+'<input type="search" placeholder="搜索书名、摘录或便签" id="findNotes"></label><div id="noteList"></div></div>';
 $('#findNotes').oninput=e=>fillNotes(e.target.value);fillNotes('');
}
function fillNotes(q){
 const list=db.notes.filter(n=>(byId(n.book)?.title+n.quote+n.body).toLowerCase().includes(q.toLowerCase()));
 $('#noteList').innerHTML=list.map(noteCard).join('')||empty('NotebookPen',q?'没有匹配的笔记':'从一段文字开始',q?'试试其他关键词':'长按正文选取文字，添加划线、高亮或便签。',txt('nav','前往书架','shelf','primary'));
}
function review(){
 reviewIds=db.cards.filter(c=>c.due<=Date.now()).sort((a,b)=>a.due-b.due).map(c=>c.id);reviewIndex=0;
 app.innerHTML=pageHeader('复习',btn('allCards','List','管理卡片'))+'<div class="page"><div id="deck"></div><div class="shelftitle"><h2>复习卡片</h2><small>'+db.cards.length+' 张</small>'+btn('makeCard','Plus','新建卡片')+'</div><div class="group">'+db.cards.slice(0,8).map(c=>listItem('editCard','Layers',c.q,c.id,c.due>Date.now()?date(c.due):'待复习')).join('')+'</div></div>';
 turnCard();
}
function turnCard(){
 const c=db.cards.find(c=>c.id===reviewIds[reviewIndex]);
 $('#deck').innerHTML=c?'<div class="flash"><small>今日复习　'+(reviewIndex+1)+' / '+reviewIds.length+'</small><h2>'+esc(c.q)+'</h2><section id="answer" hidden><p>'+esc(c.a)+'</p><div class="actions">'+txt('grade','再学一次','again','soft')+txt('grade','记住了','yes','primary','Check')+'</div></section>'+txt('flip','查看答案','','primary','RotateCcw')+'</div>':empty('CheckCheck',db.cards.length?'这一轮复习完成':'把摘录变成问题',db.cards.length?'卡片将在计划日期重新出现。':'在笔记中轻点卡片图标，或手动写下问题和答案。',txt('makeCard','新建复习卡','','primary','Plus'));
}
function cardForm(n,c){
 sheet(c?'编辑卡片':'制作复习卡','<label>问题<textarea id="question" rows="3" placeholder="试着用自己的话提问">'+esc(c?.q||n?.body||'')+'</textarea></label><label>答案<textarea id="answerText" rows="5" placeholder="写下答案或粘贴摘录">'+esc(c?.a||n?.quote||'')+'</textarea></label><div class="actions">'+(c?btn('dropCard','Trash2','删除卡片',c.id,'danger'):'')+txt('saveCard','保存卡片',c?.id||'','primary','Check')+'</div>');
}
function exportNotes(){
 const text=db.notes.map(n=>'## '+byId(n.book).title+' · '+byId(n.book).units[n.unit].title+'\n\n'+(n.quote?'> '+n.quote.split('\n').join('\n> ')+'\n\n':'')+n.body+'\n').join('\n');
 if(!text)return say('还没有可导出的笔记');
 if(native)return bridge('share',{text:'# 研读笔记\n\n'+text});
 const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([text],{type:'text/markdown;charset=utf-8'}));a.download='研读笔记.md';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000);
}
