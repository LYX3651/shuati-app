let pendingNote,readerTick,voice=false;
const paints=['honey','mint','sky','rose'];
function openBook(id,n){
 if(view!=='read')returnView=view;
 active=byId(id);active.last=Date.now();
 if(n){active.unit=n.unit;active.pos=0}
 show('read');save();
 if(n&&!nativePdf(active))setTimeout(()=>{
  const el=document.querySelector('[data-n="'+n.id+'"]')||document.getElementById('line'+n.line);
  if(el){el.scrollIntoView({block:'center'});el.classList.add('focusline');setTimeout(()=>el.classList.remove('focusline'),1600)}
 },120);
}
function markup(line,i,all){
 const marks=all.filter(n=>n.line===i&&n.end>n.start);
 const offsets=Array.from(new Set([0,line.length,...marks.flatMap(n=>[n.start,n.end])])).sort((a,b)=>a-b);
 let result='';
 for(let j=1;j<offsets.length;j++){
   const s=offsets[j-1],e=offsets[j],n=marks.find(m=>m.start<=s&&m.end>=e),word=esc(line.slice(s,e));
   result+=n?'<mark data-color="'+n.color+'" data-n="'+n.id+'" data-a="editNote" data-v="'+n.id+'" class="'+n.kind+'">'+word+'</mark>':word;
 }
 const sub=line.length<18&&i>0&&active.kind==='研读';
 return '<p id="line'+i+'" data-line="'+i+'" class="'+(sub?'subheading':'')+'">'+result+'</p>';
}
function renderReader(){
 if(nativePdf(active))return openPaper();
 const b=active,u=b.units[b.unit],ns=rangesFor(db.notes.filter(n=>n.book===b.id&&n.unit===b.unit));
 app.innerHTML='<div class="readhead">'+btn('back','ChevronLeft','返回')+'<b>'+esc(b.title)+'</b>'+btn('voice',voice?'Pause':'Headphones',voice?'停止朗读':'朗读本节')+btn('more','Ellipsis','文档菜单')+'<div class="track"><i></i></div></div><div class="paper"><small class="kicker">'+esc(b.topic)+'　 /　 '+String(b.unit+1).padStart(2,'0')+'　 ·　 '+b.units.length+'</small><h1>'+esc(u.title)+'</h1><div class="bodytext">'+u.lines.map((l,i)=>markup(l,i,ns)).join('')+'</div><div class="chapterEnd">'+(b.unit>0?txt('chapter','上一节',b.unit-1,'soft','ChevronLeft'):'')+(b.unit+1<b.units.length?txt('chapter','下一节',b.unit+1,'primary','ArrowRight'):txt('finish','读完本书','','primary','Check'))+'</div></div><footer class="readfoot">'+txt('toc','目录','','','List')+txt('bookNotes','笔记','','','NotebookPen')+txt('style','排版','','','Type')+txt('chat','问 AI',b.id,'ask','Sparkles')+'</footer>';
 progressBar=$('.track i');app.scrollTop=b.pos*Math.max(0,app.scrollHeight-app.clientHeight);
 progressBar.style.width=progress(active)+'%';
}
app.addEventListener('scroll',()=>{
 if(view!=='read'||paperSession||!progressBar)return;
 if(!tool.hidden)positionTool();
 clearTimeout(readerTick);
 const b=active,unit=b.unit;
 readerTick=setTimeout(()=>{
   if(view!=='read'||active!==b||unit!==b.unit)return;
   const max=app.scrollHeight-app.clientHeight;
   if(max>1)b.pos=Math.max(0,Math.min(1,app.scrollTop/max));
   progressBar.style.width=progress(b)+'%';save();
 },150);
},{passive:true});
function clearPick(){pick=null;tool.hidden=true;window.getSelection()?.removeAllRanges()}
let selectionDelay;
function positionTool(){
 const sel=window.getSelection();if(!sel?.rangeCount)return;
 const rect=sel.getRangeAt(0).getBoundingClientRect(),bounds=$('.readhead').getBoundingClientRect();
 tool.style.left=Math.max(6,Math.min(innerWidth-tool.offsetWidth-6,rect.left+rect.width/2-tool.offsetWidth/2))+'px';
 tool.style.top=Math.max(bounds.bottom+4,Math.min(innerHeight-tool.offsetHeight-85,rect.bottom+13))+'px';
}
function selection(){
 if(folio)return bookSelection();
 if(view!=='read'||paperSession||layer.children.length)return;
 const s=getSelection();
 if(!s?.rangeCount||s.isCollapsed||!s.toString().trim()){pick=null;tool.hidden=true;return}
 const r=s.getRangeAt(0);
 const parent=node=>(node.nodeType===1?node:node.parentElement)?.closest('[data-line]');
 const a=parent(r.startContainer),b=parent(r.endContainer);if(!a||!b){tool.hidden=true;return}
 const offset=(node,pos,el)=>{const p=document.createRange();p.selectNodeContents(el);p.setEnd(node,pos);return p.toString().length};
 const line=+a.dataset.line,endLine=+b.dataset.line;
 pick={book:active.id,unit:active.unit,line,endLine,start:offset(r.startContainer,r.startOffset,a),end:offset(r.endContainer,r.endOffset,b),quote:s.toString().trim()};
 tool.innerHTML=txt('selectionAsk','问 AI','','','Sparkles')+txt('mark','高亮','highlight','','Highlighter')+txt('mark','划线','line','','Underline')+txt('mark','便签','memo','','NotebookPen');
 tool.hidden=false;positionTool();
}
document.addEventListener('selectionchange',()=>{clearTimeout(selectionDelay);selectionDelay=setTimeout(selection,180)});
tool.addEventListener('mousedown',e=>e.preventDefault());
tool.addEventListener('touchstart',e=>{const el=e.target.closest('[data-a]');if(el){e.preventDefault();run(el.dataset.a,el.dataset.v)}},{passive:false});
function makeNote(kind){
 if(!pick)return;
 const n={...pick,time:Date.now(),id:uid(),kind,color:'honey',body:''};
 clearPick();
 if(kind==='memo')editNote(n);
 else{db.notes.unshift(n);refreshNotes();say(kind==='line'?'已划线 · 轻点划线可编辑':'已高亮 · 轻点高亮可换色')}
}
function rangesFor(ns){
 const lines=active.units[active.unit].lines;
 return ns.flatMap(n=>{
   const items=[];
   for(let i=n.line;i<=(n.endLine??n.line);i++)items.push({...n,line:i,start:i===n.line?n.start:0,end:i===(n.endLine??n.line)?n.end:lines[i].length});
   return items;
 });
}
function refreshNotes(){
 save(true);dismiss();
 if(paperSession){paperCall('marks',{marks:paperMarks()}).catch(()=>say('标注刷新失败，请重新打开文档'));if(folio)repaintBook();return}
 if(view==='read'&&$('.bodytext')){
   const marks=rangesFor(db.notes.filter(n=>n.book===active.id&&n.unit===active.unit));
   $('.bodytext').innerHTML=active.units[active.unit].lines.map((l,i)=>markup(l,i,marks)).join('');
 }else if(view==='notes')notesPage();
}
function editNote(n){
 pendingNote={...n};clearPick();
 sheet('研读便签',(n.quote?'<blockquote>'+esc(n.quote)+'</blockquote>':'')+
 '<div class="swatches">'+paints.map((c,i)=>'<button data-color="'+c+'" data-a="color" data-v="'+c+'" aria-label="'+['麦黄','薄荷','天蓝','玫瑰'][i]+'" class="'+(c===n.color?'on':'')+'"><i></i></button>').join('')+'</div><textarea rows="5" placeholder="记下想法，或留一个问题…" id="memo">'+esc(n.body)+'</textarea><div class="actions">'+(noteBy(n.id)?btn('removeNote','Trash2','删除笔记',n.id,'danger')+btn('makeCard','Layers','转为卡片',n.id):'')+txt('saveNote','保存笔记','','primary','Check')+'</div>');
}
function readingStyle(){
 sheet('阅读设置','<h4>外观</h4><div class="choices">'+[['auto','系统'],['light','白昼'],['paper','纸张'],['dark','夜间']].map(([v,t])=>txt('theme',t,v,db.prefs.theme===v?'on':'')).join('')+'</div><h4>字体</h4><div class="choices">'+txt('fontface','宋体','yes',db.prefs.serif?'on':'')+txt('fontface','黑体','no',!db.prefs.serif?'on':'')+'</div><label class="slide">字号　<output id="sizeLabel">'+db.prefs.font+'</output><input id="font" type="range" min="15" max="32" value="'+db.prefs.font+'"></label><label class="slide">行距　<output id="spaceLabel">'+db.prefs.space+'</output><input id="space" type="range" min="1.45" max="2.5" step=".05" value="'+db.prefs.space+'"></label>');
 for(const k of ['font','space'])$('#'+k).oninput=e=>{db.prefs[k]=+e.target.value;$(k==='font'?'#sizeLabel':'#spaceLabel').value=db.prefs[k];theme();save()};
}
function stopVoice(){
 if(!voice)return;
 voice=false;
 if(native)bridge('speak',{text:''}).catch(()=>{});else window.speechSynthesis?.cancel();
}
function voiceEnded(){voice=false;const b=$('[data-a="voice"]');if(b){b.innerHTML=ic('Headphones');b.setAttribute('aria-label','朗读本节')}}
window.voiceEnded=voiceEnded;
async function speak(){
 if(voice){stopVoice();voiceEnded();return}
 const book=active,page=book.unit;
 const text=await readMaterial(book,page);
 if(view!=='read'||active!==book||book.unit!==page)return;
 if(!text.trim())return say('本页没有可朗读的文字');
 const b=$('[data-a="voice"]');b.innerHTML=ic('Pause');b.setAttribute('aria-label','停止朗读');voice=true;
 if(native)return bridge('speak',{text});
 if(!window.speechSynthesis){voiceEnded();return say('当前环境未提供语音引擎')}
 const item=new SpeechSynthesisUtterance(text);item.lang='zh-CN';item.onend=voiceEnded;item.onerror=()=>{voiceEnded();say('请在 iOS 应用中使用朗读')};window.speechSynthesis.speak(item);
}
let chatBook,contextQuote='';
const aiThread=()=>db.messages.filter(m=>m.book===chatBook.id);
function messages(){
 const feed=$('#feed');if(!feed)return;
 feed.innerHTML=aiThread().map(m=>'<div class="msg '+m.role+'">'+(m.scopeLabel?'<small class="askedScope">'+esc(m.scopeLabel)+'</small>':'')+(m.quote?'<blockquote>'+esc(m.quote.slice(0,200))+'</blockquote>':'')+richHTML(m)+studyRefs(m)+(m.role==='assistant'?txt('toMemo','存入笔记',m.id,'mini','NotebookPen'):'')+'</div>').join('')+
 studyLoading();
 if(!feed.children.length)feed.innerHTML=studyEmpty();feed.scrollTop=feed.scrollHeight;
 const last=feed.lastElementChild;
 if(last?.classList.contains('assistant')&&last.offsetHeight>feed.clientHeight){
   feed.scrollTop=Math.max(0,last.offsetTop-12);
 }
}
function chat(b,quote='',unit=b.unit,restore=false){
 if(!restore)studyStart(b,quote,unit);
 chatBook=b;contextQuote=quote;recentAsk=unit;

 sheet('研读助手','<div class="chatmeta">'+btn('model','SlidersHorizontal','刷题 AI 设置')+'<span>'+esc(b.title)+(b.kind==='PDF'?' · '+esc(pageTitle(b,unit)):'')+'</span>'+btn('clearChat','Trash2','清除本书对话')+'</div>'+
 modelBar()+'<div id="feed"></div>'+
  '<div id="studyScope"></div><div class="quick">'+['解释一下','提炼要点','出道题','做表格','画图解释'].map((t,j)=>txt('suggest',t,j,'soft')).join('')+'</div>'+
 '<div class="compose"><textarea rows="1" id="query" placeholder="就'+(quote?'选段':nativePdf(b)?'本页':'本节')+'提问…"></textarea>'+btn(inFlight?'cancel':'send',inFlight?'Square':'ArrowUp',inFlight?'停止生成':'发送','','plus')+'</div>','chat','chat');
 studyRefresh();
}
function setSending(on){
 document.querySelectorAll('.chat .modelbar button').forEach(el=>el.disabled=on);
 const button=$('.compose button');if(!button)return;
 button.innerHTML=ic(on?'Square':'ArrowUp');button.dataset.a=on?'cancel':'send';button.setAttribute('aria-label',on?'停止生成':'发送');
}
