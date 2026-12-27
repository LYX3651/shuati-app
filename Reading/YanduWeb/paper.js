// PDFKit sits behind the transparent reading area. HTML owns the toolbars and sheets.
let paperSession='',paperOutline=[],pdfSelected=null,resizeTimer,clearTimer,draining=false,recheck=false;
const nativePdf=b=>native&&b?.kind==='PDF'&&!!b.file;
const pdfUnits=n=>Array.from({length:n},(_,i)=>({title:'第 '+(i+1)+' 页',lines:[]}));
const paperCall=(op,args={})=>bridge('paper',{op,session:paperSession,...args});
function paperBlock(blocked){
 if(paperSession)paperCall('block',{blocked}).catch(()=>{});
}
function closePaper(){
 if(!paperSession)return;
 const was=paperSession;paperSession='';endInk();closeFolio(false);flushInk();paperSession=was;
 clearTimeout(clearTimer);clearTimeout(resizeTimer);clearTimeout(readerTick);
 paperCall('close').catch(()=>{});
 paperSession='';pdfSelected=null;paperOutline=[];progressBar=null;
 document.documentElement.classList.remove('native-paper');
}
const pdfWhole=()=>db.prefs.pdfWhole??(innerWidth>=740);
function metrics(){
 return {page:active.unit,whole:pdfWhole(),blocked:!!layer.children.length,
         top:$('.readhead').getBoundingClientRect().bottom,bottom:$('.readfoot').getBoundingClientRect().top};
}
function paperMarks(){
 return db.notes.filter(n=>n.book===active.id&&n.pdfRects?.length)
   .map(({pdfRects,color,kind})=>({pdfRects,color,kind})).concat(inkMarks());
}
function pdfFooter(){
 const bar=$('.readfoot');if(!bar||!paperSession)return;
 const roomy=innerWidth>=740;
 if(inkMode){
  const at=bar.querySelector('.tray')?bar.querySelector('.tray').scrollLeft:0;
  bar.classList.remove('selected-text');bar.innerHTML=inkBar();inkButtons();bar.querySelector('.tray').scrollLeft=at;return;
 }
 bar.classList.toggle('selected-text',!!pdfSelected);
 bar.innerHTML=pdfSelected?
   btn('pdfClear','X','取消选区')+txt('pdfNote','高亮','highlight','','Highlighter')+
   txt('pdfNote','划线','line','','Underline')+txt('pdfNote','便签','memo','','NotebookPen')+
   txt('pdfAsk','问 AI','','ask','Sparkles'):
   txt('toc','目录','','','List')+txt('bookNotes','笔记','','','NotebookPen')+
   (folio?'':txt('pdfFit',pdfWhole()?'适宽':'整页','','',pdfWhole()?'Ruler':'FileText'))+
   (roomy||folio?txt('pdfView',folio?'滚动':'书本','','',folio?'GalleryVerticalEnd':'BookOpen'):'')+txt('ink','手写','','','PenLine')+
   txt('chat','问 AI',active.id,'ask','Sparkles');
}
function pdfPage(n){
 if(!paperSession||!Number.isInteger(n)||n<0||n>=active.units.length)return;
 if(active.unit!==n){active.unit=n;active.pos=0;save()}
 const count=active.units.length,ps=folio?pagesOf(spreadOf(n)).filter(p=>p>=0):[n];
 $('#pdfNumber span').textContent=ps.map(p=>p+1).join('–')+' / '+count;
 $('#pdfPrev').disabled=ps[0]===0;$('#pdfNext').disabled=ps[ps.length-1]===count-1;
 progressBar.style.width=(100*(n+1)/count)+'%';
}
async function openPaper(){
 clearTimeout(readerTick);const b=active,session=paperSession=uid();
 document.documentElement.classList.add('native-paper');
 app.innerHTML='<div class="readhead">'+btn('back','ArrowLeft','返回')+'<b>'+esc(b.title)+'</b>'+
 '<div class="pager"><button id="pdfPrev" data-a="pdfStep" data-v="-1" aria-label="上一页">'+ic('ChevronLeft')+
 '</button><button id="pdfNumber" data-a="toc" aria-label="页码与目录"><span></span></button>'+
 '<button id="pdfNext" data-a="pdfStep" data-v="1" aria-label="下一页">'+ic('ChevronRight')+'</button></div>'+
 btn('voice','Headphones','朗读本页')+btn('more','Ellipsis','文档菜单')+
 '<div class="track"><i></i></div></div><footer class="readfoot"></footer>';
 progressBar=$('.track i');pdfFooter();pdfPage(b.unit);
 try{
   await loadInk(b);if(session!==paperSession)return;
   const r=await paperCall('open',{...metrics(),file:b.file,marks:paperMarks()});
   if(session!==paperSession)return;
   if(!r?.count)throw Error(r?.error||'未能打开 PDF 原件');
   if(r.count!==b.units.length){b.units=pdfUnits(r.count);b.unit=Math.min(b.unit,r.count-1);save()}
   paperOutline=r.outline||[];pdfPage(b.unit);syncBook();
 }catch(e){
   if(session!==paperSession)return;
   closePaper();app.innerHTML='<div class="readhead">'+btn('back','ArrowLeft','返回')+'<b>'+esc(b.title)+'</b></div>'+
    empty('FileText','PDF 暂时无法打开',esc(e.message),txt('original','用系统预览',b.id,'primary','Files'));
 }
}
function pdfClear(){
 clearTimeout(clearTimer);
 if(!paperSession)return;
 if(folio&&getSelection())getSelection().removeAllRanges();
 if(pdfSelected){pdfSelected=null;pdfFooter()}
 paperCall('clear').catch(()=>{});
}
function pdfJump(n){
 if(!Number.isInteger(n)||n<0||n>=active.units.length)return say('请输入 1 到 '+active.units.length+' 之间的页码');
 dismiss();pdfClear();stopVoice();voiceEnded();
 if(folio)return bookGo(n);
 pdfPage(n);
 return paperCall('jump',{page:n});
}
function pdfToc(){
 const b=active;
 const entries=paperOutline.length?paperOutline:b.units.map((u,page)=>({page,name:u.title,depth:0}));
 let current=-1;
 entries.forEach((x,i)=>{if(x.page<=b.unit)current=i});
 sheet('目录与页码','<div class="goto"><label for="pdfTarget">前往</label><input type="number" inputmode="numeric" id="pdfTarget" min="1" max="'+b.units.length+'" value="'+(b.unit+1)+'"><small>共 '+b.units.length+' 页</small>'+txt('pdfGo','跳转','','primary')+'</div>'+
 entries.map(({name,page,depth},i)=>listItem('pdfJump',i===current?'BookOpen':depth?'AlignLeft':'Bookmark',name,page,String(page+1),'outline'+(depth?' child':'')+(i===current?' highlighted':''))).join(''),'tall');
 const input=$('#pdfTarget');input.onfocus=()=>input.select();input.onkeydown=e=>{if(e.key==='Enter')run('pdfGo')};
 const selected=$('.outline.highlighted');if(selected)$('.inside').scrollTop=Math.max(0,selected.offsetTop-200);
}
function pdfNote(kind){
 if(!pdfSelected)return;
 const {quote,rects}=pdfSelected;
 if(!rects?.length)return say('选区没有位置，请重新选择文字');
 const n={book:active.id,unit:rects[0][0],line:0,start:0,end:0,quote,pdfRects:rects,id:uid(),time:Date.now(),kind,color:'honey',body:''};
 pdfClear();
 if(kind==='memo')return editNote(n);
 db.notes.unshift(n);refreshNotes();say((kind==='line'?'已划线':'已高亮')+' · 可在笔记中编辑');
}

// Keep normal text intact. Only reorder when positions show reversed horizontal text
// or bottom-to-top lines. Use UTF-16 offsets because PDFKit returns NSRange.
function orderedText({text='',boxes=[]}={}){
 if(boxes.length<2||!text)return text.trim();
 const pts=[];let missing=0;
 const map=new Map(boxes.map(b=>[b[0],b]));
 for(let i=0;i<text.length;){
  const c=String.fromCodePoint(text.codePointAt(i)),r=map.get(i);i+=c.length;
  if(r&&c!=='\r'&&c!=='\n')pts.push({c,x:r[1],y:r[2],h:r[3]});
  else if(c.trim())missing++;
 }
 if(missing>pts.length*.15||pts.length<2)return text.trim();
 let left=0,right=0,down=0,up=0;
 for(let i=1;i<pts.length;i++){
  const a=pts[i-1],b=pts[i],dy=b.y-a.y;
  if(Math.abs(dy)<.45*Math.min(a.h,b.h)){
   if(a.x>b.x+.05)left++;else if(b.x>a.x+.05)right++;
  }else if(dy>a.h*.75)up++;else if(dy<-a.h*.75)down++;
 }
 if(left<=right*1.25&&up<=down*1.5)return text.trim();
 if(/[\u0590-\u08ff]/.test(text))return text.trim();
 const rows=[];
 for(const pt of pts.sort((a,b)=>b.y-a.y)){
   let row=rows[rows.length-1];
   if(!row||row.y-pt.y>.45*Math.max(pt.h,row.h)){row={y:pt.y,h:pt.h,items:[]};rows.push(row)}
   row.items.push(pt);
 }
 return rows.map(row=>row.items.sort((a,b)=>a.x-b.x).map(pt=>pt.c).join('').trim()).filter(Boolean).join('\n');
}
async function readMaterial(b,page){
 if(!nativePdf(b))return b.units[page].lines.join('\n');
 const out=[];
 for(const p of materialPages(b,page))out.push(orderedText(await paperCall('text',{page:p,file:b.file,session:b===active?paperSession:''})));
 return out.filter(Boolean).join('\n\n');
}
window.ydPaperEvent=({session,data})=>{
 if(!paperSession||session!==paperSession||folio)return;
 if(data.type==='page')return pdfPage(data.page);
 clearTimeout(clearTimer);
 if(data.type==='clear'){
   clearTimer=setTimeout(()=>{if(session===paperSession&&pdfSelected){pdfSelected=null;pdfFooter()}},220);return;
 }
 if(data.type==='selection'&&data.quote?.trim()){
   const corrected=(data.parts||[]).map(orderedText).filter(Boolean).join('\n');
   const quote=corrected&&corrected.replace(/\s/g,'').length>=data.quote.replace(/\s/g,'').length*.92?corrected:data.quote.trim();
   const fresh=!pdfSelected;pdfSelected={quote,rects:data.rects||[]};
   if(fresh)pdfFooter();
 }
};
window.addEventListener('resize',()=>{
 clearTimeout(resizeTimer);
 if(paperSession)resizeTimer=setTimeout(()=>{if(!paperSession)return;if(!folio||!bookWanted())paperCall('resize',metrics()).catch(()=>{});if(folio||bookWanted())syncBook();else pdfFooter()},140);
});
// A URL can arrive before the web content has loaded or while the app is already open.
let inboxDeferred=false;
async function drainInbox(){
 const batch=await bridge('inbox');
 if(!batch?.items?.length)return;
 const pending=[],problems=[];let latest;
 for(const d of batch.items){
  if(d.error){
   problems.push(d.error+(d.broken?'，请重新分享':''));
   // Unreadable for good: drop the shared copy, or the same message returns on every launch.
   if(d.broken&&d.shareID)await bridge('discardInbox',{shareID:d.shareID});
   continue;
  }
  if(!d.shareID||!d.file||!d.name)continue;
  if(!db.books.some(b=>b.file===d.file)){
    latest=insert(d.name.replace(/\.pdf$/i,''),'PDF',await ingest(d),d.file);
  }
  pending.push(d.shareID);
 }
 if(problems.length)say(problems[0]+(problems.length>1?'（共 '+problems.length+' 份）':''));
 if(!pending.length||!(await save(true)))return;
 for(const shareID of pending)await bridge('ackInbox',{shareID});
 if(latest){openBook(latest.id);say('已从分享导入 '+pending.length+' 份 PDF'+(problems.length?'，'+problems.length+' 份未导入':''))}
}
window.ydIncoming=async()=>{
 if(!native||!db)return;
 if(draining){recheck=true;return}
 if(layer.children.length){inboxDeferred=true;return}
 draining=true;
 try{
   do{
     recheck=false;
     const doc=await bridge('incoming');
     if(doc?.error){say(doc.error);recheck=true}
     else if(doc?.file){await importDoc(doc);recheck=true}
     else {await drainInbox();await offerTransfer()}
   }while(recheck);
 }catch(e){say(e.message)}finally{draining=false}
};
