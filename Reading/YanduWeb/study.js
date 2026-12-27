// Book text stays local until a question is sent. Each index is a separate,
// replace-on-success sidecar. Page ids are zero-based internally, one-based in UI.
const studyUnit=b=>b.kind==='PDF'?'页':'节';
const studyAll=b=>b.units.map((_,i)=>i);
const studyVersion=2;
// The fallback IPA uses the existing PDFKit bridge. New Xcode builds lack this marker.
const studyCompat=!!document.querySelector('meta[name="yd-compat-150"]');
let study,studyCache;
function studyStart(b,quote,unit){
 study={book:b,quote,unit,mode:quote?'quote':'current',range:''};
}
function parsePages(input,count){
 const out=new Set();
 if(!input.trim())throw Error('请填写范围，如 2–5, 8, 12–14');
 for(const raw of input.replace(/[０-９]/g,x=>String.fromCharCode(x.charCodeAt(0)-65248)).split(/[,，、;；]/)){
  const m=raw.trim().match(/^(\d+)(?:\s*(?:[-~～—–至])\s*(\d+))?$/);
  if(!m)throw Error('格式示例：2-5, 8, 12-14');
  const from=Number(m[1]),to=Number(m[2]||m[1]);
  if(from<1||to<from||to>count)throw Error('范围应在 1 到 '+count+' 之间，起点不能大于终点');
  for(let p=from;p<=to;p++)out.add(p-1);
 }
 return Array.from(out).sort((a,b)=>a-b);
}
function studyNumbers(ps){
 const parts=[];
 for(let i=0;i<ps.length;i++){
  let a=ps[i];while(ps[i+1]===ps[i]+1)i++;
  parts.push((a+1)+(a!==ps[i]?'–'+(ps[i]+1):''));
 }
 return parts.join('、');
}
function studySpec(s){
 const b=s.book,mode=s.mode;
 let pages=mode==='range'?parsePages(s.range,b.units.length):mode==='quote'?[s.unit]:mode==='current'?materialPages(b,s.unit):studyAll(b);
 const desc=mode==='quote'?'选段':mode==='rag'?'知识库':mode==='all'?'全书':'第 '+studyNumbers(pages)+' '+studyUnit(b);
 return {pages,desc,mode,scope:mode==='quote'?mode+':'+s.unit+':'+s.quote:mode==='rag'||mode==='all'?mode:mode+':'+pages.join(',')};
}
function studyGuard(task){
 if(task.controller.signal.aborted)throw Error('已停止');
}
async function studyTick(task,status){
 studyGuard(task);task.status=status;
 const node=$('#studyProgress');if(node)node.textContent=status;
 if(Date.now()-(task.tick||0)>38){
  task.tick=Date.now();await new Promise(resolve=>setTimeout(resolve,1));studyGuard(task);
 }
}
async function studyRead(b,page,task){
 if(!nativePdf(b)){
  const u=b.units[page],body=u.lines.join('\n').trim();
  return body?(u.title+'\n'+body):'';
 }
 if(studyCompat){
  const part=await paperCall('text',{file:b.file,page,session:b===active?paperSession:''});
  if(part?.text?.length>=12000)throw Error('第 '+(page+1)+' 页达到兼容版的 12000 字上限，请缩小范围或使用原生新版');
  return orderedText(part);
 }
 let offset=0,parts=[];
 do{
  studyGuard(task);
  const packet=await bridge('studyText',{file:b.file,page,offset});
  if(!packet||typeof packet!=='object')throw Error('请使用新版研读读取 PDF');
  if(packet.part)parts.push(orderedText(packet.part));
  if(packet.next&&packet.next<=offset)throw Error('PDF 文字定位失败');
  offset=packet.next;
 }while(offset);
 return parts.join('\n').trim();
}
async function studyWalk(b,pages,task,onPage){
 const missing=[];let chars=0;
 try{
  for(let i=0;i<pages.length;i++){
   const page=pages[i];
   await studyTick(task,(task.build?'建立知识库':'读取原文')+' · '+(i+1)+' / '+pages.length);
   const body=await studyRead(b,page,task);studyGuard(task);
   if(!body){missing.push(page);continue}
   chars+=body.length;
   if(chars>9000000)throw Error('本次文字超过 900 万字，请按章节分开处理');
   onPage(page,body);
  }
 }finally{if(nativePdf(b)&&!studyCompat)bridge('studyText',{}).catch(()=>{})}
 if(!chars)throw Error('所选范围没有可提取的文字。扫描件请先进行 OCR 文字识别。');
 return missing;
}
async function indexStore(b,op,text){
 if(op==='remove')delete b.studyChunks;
 if(studyCompat)return;
 if(native)return bridge('studyIndex',{op,key:b.id,text:text||''});
 const key='yd-study-'+b.id;
 if(op==='save')localStorage.setItem(key,text);
 else if(op==='remove')localStorage.removeItem(key);
 else return localStorage.getItem(key);
}
async function forgetIndex(b){
 if(inFlight?.book===b)throw Error('请先停止当前任务');
 await indexStore(b,'remove');
 if(studyCache?.id===b.id)studyCache=null;
 delete b.studyIndex;
}
function indexStamp(b){return [studyVersion,b.id,b.file||'',b.stamp,b.units.length].join(':')}
function studyReady(b){return b.studyIndex?.stamp===indexStamp(b)}
async function readIndex(b,task){
 if(studyCache?.stamp===indexStamp(b))return studyCache;
 if(b.studyChunks?.stamp===indexStamp(b)){
  const data=b.studyChunks;
  const idx={id:b.id,stamp:data.stamp,missing:data.missing,chunks:[],postings:Object.create(null),total:0};
  for(const chunk of data.chunks){
   if(task&&idx.chunks.length%20===0)await studyTick(task,'正在打开知识库…');
   indexChunk(idx,chunk.page,chunk.text);
  }
  studyCache=idx;return idx;
 }
 const raw=await indexStore(b,'load');
 let item;try{item=JSON.parse(raw)}catch(e){}
 if(!item||item.stamp!==indexStamp(b)||!item.chunks?.length||!item.postings){
  delete b.studyIndex;save();throw Error('本地索引不可用，请重新建立知识库');
 }
 studyCache=item;return item;
}
// Mixed Chinese bigrams, single CJK characters, Latin words and numbers.
// Term keys are prefixed so words like "constructor" can't address prototypes.
function studyWords(text){
 const terms=[],tokens=text.toLowerCase().match(/[\u3400-\u9fff]+|[a-z0-9]+(?:[.][0-9]+)?|[\u0370-\u03ff]+/g)||[];
 for(const word of tokens){
  if(!/^[\u3400-\u9fff]/.test(word)){terms.push('w'+word);continue}
  for(let i=0;i<word.length;i++){
   if(!'的是和在有了这与及或对把将一个为吗呢什么如何请问书中'.includes(word[i]))terms.push('c'+word[i]);
   if(i)terms.push('b'+word.slice(i-1,i+1));
  }
 }
 return terms;
}
function indexChunk(idx,page,text){
 const id=idx.chunks.length,terms=studyWords(text);
 idx.chunks.push({page,text,size:terms.length});idx.total+=terms.length;
 const counts=new Map();
 for(const word of terms)counts.set(word,(counts.get(word)||0)+1);
 for(const [word,n] of counts){
  const list=idx.postings[word]||(idx.postings[word]=[]);
  list.push(id,n);
 }
}
async function makeIndex(b,task){
 const idx={stamp:indexStamp(b),id:b.id,chunks:[],postings:Object.create(null),total:0};
 idx.missing=await studyWalk(b,studyAll(b),task,(page,body)=>{
  for(let i=0;i<body.length;){
   if(idx.total>3900000)throw Error("索引过大，请将书按章节拆分后再建库");
   let end=Math.min(i+740,body.length);
   if(end<body.length){
    const cut=Math.max(body.lastIndexOf('。',end-1),body.lastIndexOf('\n',end-1));
    if(cut>i+420)end=cut+1;
   }
   indexChunk(idx,page,body.slice(i,end));
   if(end===body.length)break;
   i=end-88;
  }
 });
 await studyTick(task,'正在保存本地知识库…');studyGuard(task);
 const raw=studyCompat?'':JSON.stringify(idx);
 if(raw.length>24000000)throw Error('索引超过容量上限，请把书按章节拆分后再建库');
 task.saving=true;
 const previous=b.studyChunks,info=b.studyIndex;
 if(studyCompat){
  // Rehydrate postings on first use instead of duplicating a large dictionary in reading.json.
  b.studyChunks={stamp:idx.stamp,missing:idx.missing,chunks:idx.chunks};
 }else{
  await indexStore(b,'save',raw);
  delete b.studyChunks;
 }
 studyCache=idx;
 b.studyIndex={stamp:idx.stamp,count:idx.chunks.length,missing:idx.missing.length};
 if(!await save(true)){
  if(studyCompat){b.studyChunks=previous;b.studyIndex=info;studyCache=null}
  throw Error('书库状态未保存，请检查设备空间后重试');
 }
}
function rankStudy(idx,q,prior='',expanded=''){
 const {chunks,postings,total}=idx,N=chunks.length,avg=total/N||1,scores=new Float64Array(N);
 function add(text,weight){
  for(const term of new Set(studyWords(text.slice(0,650)))){
   const list=postings[term];if(!list)continue;
   const df=list.length/2,idf=Math.log(1+(N-df+.5)/(df+.5));
   const boost=weight*(term[0]==='c' ? .15 : 1);
   for(let k=0;k<list.length;k+=2){
    const i=list[k],tf=list[k+1];
    scores[i]+=boost*idf*(2.2*tf)/(tf+1.2*(.25+.75*chunks[i].size/avg));
   }
  }
 }
 add(q,1);if(expanded)add(expanded,.75);
 if(prior&&(/^(那|它|这|上述|继续|再|为什么|还有|举例|具体|怎么)/.test(q)||q.length<=5))add(prior,.55);
 const order=chunks.map((_,i)=>i).filter(i=>scores[i]>0).sort((a,b)=>scores[b]-scores[a]);
 const found=[],count=new Map();
 for(const id of order){
  const hit=chunks[id],p=hit.page;
  if((count.get(p)||0)>=3)continue;
  found.push(hit);count.set(p,(count.get(p)||0)+1);
  if(found.length===9)break;
 }
 if(!found.length)throw Error('没有匹配的原文，请换用书中的关键词，或切换到全书模式。');
 return found;
}
function sourceLabel(b,page){return '第 '+(page+1)+' '+studyUnit(b)}
function studyBlock(b,page,text){return '【'+sourceLabel(b,page)+'】\n'+text}
const studyLimit=14000;
function packStudy(blocks){
 const groups=[];let pack='';
 for(const block of blocks){
  if(pack&&pack.length+block.length+2>studyLimit){groups.push(pack);pack=''}
  pack+=(pack?'\n\n':'')+block;
 }
 if(pack)groups.push(pack);
 return groups;
}
function studyHistory(p,b,spec){
 if(!p.history)return [];
 return db.messages.filter(m=>m.book===b.id&&m.scope===spec.scope).slice(-p.history)
  .map(m=>({role:m.role,content:plainAnswer(m).slice(0,1800)}));
}
async function studyMaterial(s,spec,task,q,history,p){
 const b=s.book,blocks=[],sources=[],mode=spec.mode;
 let missing=[];
 function put(page,text){
  if(!sources.includes(page))sources.push(page);
  for(let i=0;i<text.length;i+=13000)blocks.push(studyBlock(b,page,text.slice(i,i+13000)));
 }
 if(mode==='quote')put(s.unit,s.quote);
 else if(mode==='rag'){
  if(!studyReady(b))throw Error('请先建立这本书的知识库');
  await studyTick(task,'正在检索原文…');
  const idx=await readIndex(b,task);missing=idx.missing;
  const prior=history.slice().reverse().find(m=>m.role==='user');
  let expanded='';
  if(db.prefs.studyExpand){
   await studyTick(task,'AI 正在整理检索词…');
   const prompt='将问题改写为检索词，补充相关专业术语、同义词和英文缩写。不回答问题，只输出最多 8 个词，用空格分隔。问题：'+q;
   try{
    const r=await answerOnce({...p,web:'off',tools:'off',max:500},b,s.unit,prior?.content||'无前一个问题',prompt,[],task);
    expanded=r.text.slice(0,180);
   }catch(e){studyGuard(task);say('扩词失败，已使用原问题检索')}
  }
  for(const hit of rankStudy(idx,q,prior?.content,expanded))put(hit.page,hit.text);
 }else missing=await studyWalk(b,spec.pages,task,put);
 studyGuard(task);
 return {groups:packStudy(blocks),sources,missing};
}
function studyCitations(text,allowed){
 const out=[];
 for(const m of text.matchAll(/第\s*(\d+)\s*[页节]/g)){
  const n=Number(m[1])-1;
  if(allowed.includes(n)&&!out.includes(n))out.push(n);
 }
 return out;
}
// Long books: read every batch with the same question, then reduce notes in
// bounded groups. Only the final request can use charts and online search.
async function reduceStudy(groups,p,b,unit,q,task){
 let level=0;
 while(groups.length>1){
  level++;const notes=[];
  for(let i=0;i<groups.length;i++){
   await studyTick(task,(level===1?'分段研读':'合并要点')+' · '+(i+1)+' / '+groups.length);
   const prompt='仅针对以下问题提取本批材料的有关事实，引用【第 N '+studyUnit(b)+'】原编号，保留数字、公式、限定条件；不相关时写“无相关内容”。不要补充外部信息。最多 700 字。\n问题：'+q;
   const sub={...p,web:'off',tools:'off',max:1400};
   const result=await answerOnce(sub,b,unit,groups[i],prompt,[],task);studyGuard(task);
   if(result.text.length>3700||result.incomplete)throw Error('分段笔记过长或输出不完整，请缩小范围后重试');
   notes.push(result.text);
  }
  groups=packStudy(notes);
 }
 return groups[0];
}


function renderScope(){
 const box=$('#studyScope');if(!box)return;
 const s=study,b=s.book,mode=s.mode,n=b.units.length,u=studyUnit(b),ready=studyReady(b);
 const choices=[['current',materialPages(b,s.unit).length>1?'对开页':'本'+u],['range','选'+u],['all','全书'],['rag','知识库']];
 if(s.quote)choices.unshift(['quote','选段']);
 let extra='';
 if(mode==='range'){
  extra='<div class="rangePick"><label for="studyRange">'+(u==='页'?'页码':'节号')+'</label><input id="studyRange" placeholder="如 2-5, 8" autocomplete="off" value="'+esc(s.range)+'"><span id="rangeCount"></span></div><small id="rangeError" role="status"></small>';
 }else if(mode==='rag'){
  const info=b.studyIndex;
  extra='<div class="indexRow">'+ic('Layers')+'<div><strong>'+(ready?'已建库 · '+info.count+' 个片段':'本地知识库 · RAG')+'</strong><small>'+(ready?'已收录 '+(n-info.missing)+' / '+n+' '+u+' · '+(db.prefs.studyExpand?'扩词多 1 次请求':'仅发送匹配片段'):'本机分段检索，建库不上传原文')+'</small></div>'+
   (ready?'<button class="expandTerms" aria-pressed="'+!!db.prefs.studyExpand+'" data-a="studyExpand">AI 扩词</button>'+btn('indexBuild','RefreshCw','重建索引')+btn('indexRemove','Trash2','删除索引'):txt('indexBuild','建立索引','','primary'))+'</div>';
 }else if(mode==='quote')extra='<blockquote class="citation">'+esc(s.quote.slice(0,400))+'</blockquote>';
 else if(mode==='all')extra='<div class="allHint">'+ic('BookOpen')+'共 '+n+' '+u+' · 原文发给所选模型，长书分批研读</div>';
 box.innerHTML='<div class="scopeTabs" role="group" aria-label="提问范围">'+choices.map(([key,label])=>'<button data-a="scope" data-v="'+key+'" aria-pressed="'+(mode===key)+'">'+label+'</button>').join('')+'</div>'+extra;
 const input=$('#studyRange');
 if(input){
  const update=()=>{
   s.range=input.value;
   let count=0,error='';
   if(s.range.trim())try{count=parsePages(s.range,n).length}catch(e){error=e.message}
   $('#rangeCount').textContent=count?'已选 '+count+' '+u:'共 '+n+' '+u;
   $('#rangeError').textContent=error;input.setAttribute('aria-invalid',String(!!error));
  };input.oninput=update;update();
 }
 $('#query').placeholder=({quote:'询问选段…',current:'就本'+u+'提问…',range:'询问指定范围…',all:'向全书提问…',rag:'输入关键词或问题，检索原文…'})[mode];
 box.querySelectorAll('button,input').forEach(el=>el.disabled=!!inFlight);
}
function studyEmpty(){
 const b=study.book;
 const pair=({
  quote:['解释这段话','可以追问细节，也可以切换范围。'],
  current:[pageTitle(b,study.unit),'问问这里的概念，或切换到更大的阅读范围。'],
  range:['对照几段原文','支持连续或分散的范围，例如 2–5, 8。'],
  all:['梳理全书脉络','适合总结、跨章节比较和制作复习提纲。'],
  rag:studyReady(b)?['从书中找答案','按关键词检索，可追问并跳回原文。']:['为这本书建立索引','建库只需一次，扫描图片需要先识别为文字。']
 })[study.mode];
 return '<div class="studyEmpty">'+ic(study.mode==='rag'?'Layers':'BookOpen')+'<h3>'+esc(pair[0])+'</h3><p>'+pair[1]+'</p></div>';
}
function studyRefs(m){
 if(!m.refs?.length)return '';
 const b=chatBook,refs=m.refs;
 const chips=refs.map(page=>txt('studyJump',sourceLabel(b,page),page,'studyChip')).join('');
 return '<div class="studyRefs"><small>'+esc(m.refLabel)+'</small><div>'+chips+'</div></div>';
}
function studyRefresh(){
 renderScope();messages();setSending(!!inFlight);
}
function studyTask(b,build){
 const task={id:uid(),book:b,build,controller:new AbortController(),status:build?'准备建库':'准备原文'};
 inFlight=task;studyRefresh();return task;
}
function studyStop(task){
 if(task.saving)return say('正在保存索引');
 task.controller.abort();
 if(task.confirm)task.confirm(false);
 if(native&&!task.build)bridge('cancel').catch(()=>{});
}
function studyFinish(task){
 if(inFlight===task){inFlight=null;studyRefresh()}
}
async function buildStudy(){
 if(inFlight)return;
 const b=study.book,task=studyTask(b,true);
 try{
  await makeIndex(b,task);
  const info=b.studyIndex;
  say('已建立 '+info.count+' 个片段'+(info.missing?'，跳过 '+info.missing+' '+studyUnit(b)+'无文字内容':''));
 }catch(e){say(task.controller.signal.aborted?'已取消建库':e.message)}
 finally{studyFinish(task)}
}
function studyLoading(){
 if(!inFlight)return '';
 if(inFlight.confirm)return '<div class="confirmStudy" role="status"><strong>长文将分 '+inFlight.batches+' 批发送</strong><p>按问题逐批阅读原文，再合并回答。会多次调用所选模型，可能产生额外费用。</p>'+txt('studyNo','取消','','soft')+txt('studyYes','继续研读','','primary')+'</div>';
 return '<div class="loading" role="status"><i></i><span id="studyProgress">'+esc(inFlight.status||'正在思考')+'</span></div>';
}
async function studyConfirm(task,total){
 task.batches=total;
 const ok=await new Promise(resolve=>{task.confirm=resolve;messages()});
 task.confirm=null;
 if(!ok)task.controller.abort();
 studyGuard(task);messages();
}
async function ask(){
 const el=$('#query'),q=el?.value.trim();if(!q||inFlight)return;
 const s=study,b=s.book,unit=s.unit,p={...profile,history:8,web:useSearch&&profile.search?'on':'off'};
 if(!p.configured)return run('model');
 let spec;
 try{spec=studySpec(s)}catch(e){say(e.message);$('#studyRange')?.focus();return}
 if(spec.mode==='rag'&&!studyReady(b))return say('请先点「建立索引」');
 const task=studyTask(b,false);
 task.title=spec.desc;
 try{
  const history=studyHistory(p,b,spec);
  const {groups,sources,missing}=await studyMaterial(s,spec,task,q,history,p);
  if(groups.length>1)await studyConfirm(task,groups.length);
  studyGuard(task);
  const common={book:b.id,unit,scope:spec.scope};
  db.messages.push({...common,role:'user',id:task.id,quote:spec.mode==='quote'?s.quote:'',text:q,scopeLabel:spec.desc});
  el.value='';messages();
  const material=await reduceStudy(groups,p,b,unit,q,task);
  await studyTick(task,groups.length>1?'正在汇总答案':'正在思考');
  task.title=spec.desc+(groups.length>1?' · 根据各批次的原文笔记汇总':'')+(missing.length?' · 有 '+missing.length+' '+studyUnit(b)+'无文字，未纳入':'');
  const result=await answerOnce(p,b,unit,material,q,history,task);
  studyGuard(task);
  const cited=studyCitations(result.text,sources);
  const refs=spec.mode==='rag'?sources:cited.length?cited:sources.slice(0,10);
  const refLabel=(spec.mode==='rag'?'检索命中':cited.length?'回答提及':sources.length>10?'原文入口（前 10 处）':'原文入口')+
   (missing.length?' · '+missing.length+' '+studyUnit(b)+'无文字':'');
  db.messages.push({...common,role:'assistant',id:uid(),...result,refs:refs.slice(0,24),refLabel});
 }catch(e){
  db.messages=db.messages.filter(m=>m.id!==task.id);
  if($('#query')&&study===s&&!$('#query').value)$('#query').value=q;
  say(task.controller.signal.aborted?'已停止，问题已保留':e.message);
 }finally{studyFinish(task);save(true)}
}
