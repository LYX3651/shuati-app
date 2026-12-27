// Handwriting on PDF pages. Strokes are vectors in displayed page points, stored per
// document in a file of their own, so writing never rewrites the whole library.
let inkMode=false,inkPages={},inkFile='',inkReady=false,inkTimer,inkDirty=false,inkSerial=Promise.resolve(),inkUndo=[],inkRedo=[],stroke=null,penSeen=false,inkInfo={};
const inkColors=[['#1d2a44','墨蓝'],['#202020','黑色'],['#c8372d','朱红'],['#1f7a5c','松绿'],['#e0962a','琥珀']];
const inkSizes=[[.0022,'细'],[.004,'中'],[.0075,'粗']];
const inkTool={kind:'pen',color:0,size:1,finger:null};
const inkOf=p=>inkPages[p]||[];
let lastPen=0;
const penBusy=()=>!!(stroke&&stroke.pen)||performance.now()-lastPen<600;
const fingerDraws=()=>inkTool.finger===null?!penSeen:inkTool.finger;

async function loadInk(b){
 flushInk();
 inkPages={};inkInfo={};inkUndo=[];inkRedo=[];inkReady=false;inkFile=b.file;inkDirty=false;
 await inkSerial; // a save of the same file may still be on its way
 try{
  const text=await bridge('inkLoad',{file:b.file});
  if(inkFile!==b.file)return;
  const saved=text?JSON.parse(text):{pages:{}},pages=saved.pages;
  if(!pages||typeof pages!=='object')throw Error();
  inkPages=pages;inkInfo=saved.info||{};inkReady=true;
 }catch(_){if(inkFile===b.file)say('手写笔记读取失败，本次不能书写。原文件未改动。')}
}
function saveInk(){inkDirty=true;clearTimeout(inkTimer);inkTimer=setTimeout(flushInk,700)}
function flushInk(){
 clearTimeout(inkTimer);if(!inkDirty||!inkReady)return inkSerial;
 inkDirty=false;
 const pages={},info={};for(const p of Object.keys(inkPages))if(inkPages[p].length){pages[p]=inkPages[p];info[p]=inkInfo[p]}
 const file=inkFile,text=Object.keys(pages).length?JSON.stringify({v:1,pages,info}):'';
 return inkSerial=inkSerial.then(()=>bridge('inkSave',{file,text})).catch(e=>{if(inkFile===file)inkDirty=true;say(e.message||'手写笔记保存失败')});
}
document.addEventListener('visibilitychange',()=>{if(document.hidden)flushInk()});
window.addEventListener('pagehide',flushInk);

// ---- Drawing. p is a flat list: x, y, pressure, x, y, pressure, …
function drawStroke(g,s){
 const p=s.p,n=p.length/3;if(!n)return;
 g.save();g.strokeStyle=g.fillStyle=s.c;g.lineCap=g.lineJoin='round';
 const width=i=>s.w*(.45+1.1*p[i*3+2]);
 if(s.k==='marker'){g.globalAlpha=.36;g.globalCompositeOperation='multiply'}
 if(n===1){g.beginPath();g.arc(p[0],p[1],(s.k==='marker'?s.w:width(0))/2,0,7);g.fill();g.restore();return}
 const mid=(i,j)=>[(p[i*3]+p[j*3])/2,(p[i*3+1]+p[j*3+1])/2];
 if(s.k==='marker'){
  g.lineWidth=s.w;g.beginPath();g.moveTo(p[0],p[1]);
  for(let i=1;i<n-1;i++){const m=mid(i,i+1);g.quadraticCurveTo(p[i*3],p[i*3+1],m[0],m[1])}
  g.lineTo(p[n*3-3],p[n*3-2]);g.stroke();
 }else{
  // The width follows the pencil in small steps. Curves of one width share a path,
  // otherwise the overlapping round ends show up as beads.
  const step=Math.max(.01,s.w*.12);let a=[p[0],p[1]],now=-1;
  for(let i=1;i<n;i++){
   const e=i===n-1?[p[i*3],p[i*3+1]]:mid(i,i+1),w=Math.max(step,Math.round((width(i-1)+width(i))/2/step)*step);
   if(w!==now){if(now>=0)g.stroke();now=g.lineWidth=w;g.beginPath();g.moveTo(a[0],a[1])}
   g.quadraticCurveTo(p[i*3],p[i*3+1],e[0],e[1]);a=e;
  }
  g.stroke();
 }
 g.restore();
}
function pointOn(pg,e){
 const r=pg.getBoundingClientRect(),k=pg.info.w/r.width;
 return [(e.clientX-r.left)*k,(e.clientY-r.top)*k];
}
function inkChange(page,before){
 inkUndo.push({page,before,after:inkOf(page)});if(inkUndo.length>80)inkUndo.shift();
 inkRedo=[];saveInk();inkButtons();
}
function inkRevert(from,to,key){
 const op=from.pop();if(!op)return;
 to.push(op);inkPages[op.page]=op[key];saveInk();
 if(folio&&!visiblePages().includes(op.page))bookGo(op.page);else repaintBook();
 inkButtons();
}
// Each returns true when the touch belongs to the pen rather than to page turning.
function inkDown(e){
 if(e.pointerType==='pen'&&!penSeen){
  penSeen=true;if(inkTool.finger===null)say('已识别手写笔：笔用来书写，手指用来翻页和缩放');pdfFooter();
 }
 if(e.pointerType==='touch'&&!fingerDraws())return false;
 if(e.button>0)return true;
 let pg=e.target.closest('.pg');if(!pg)return false;
 if(folio.turn)stopTurn();
 if(!pg.isConnected)pg=shownPages().find(x=>x.page===pg.page);
 if(!pg)return true;
 if(!inkReady){say('手写笔记未能读取，暂时不能书写');return true}
 const [x,y]=pointOn(pg,e),kind=inkTool.kind,pen=e.pointerType==='pen';
 stroke={id:e.pointerId,pg,page:pg.page,kind,pen,before:inkOf(pg.page)};
 if(kind==='rub')rubAt(x,y);
 else{
  stroke.s={k:kind,c:inkColors[inkTool.color][0],w:round2(pg.info.w*inkSizes[inkTool.size][0]*(kind==='marker'?6.5:1)),p:[]};
  addPoint(e);drawLive();
 }
 try{folio.stage.setPointerCapture(e.pointerId)}catch(_){}
 e.preventDefault();return true;
}
const round2=v=>Math.round(v*100)/100;
function addPoint(e){
 const [x,y]=pointOn(stroke.pg,e),p=stroke.s.p,n=p.length;
 const step=stroke.pg.info.w/parseFloat(stroke.pg.style.width)/folio.zoom.k*.8;
 if(n&&Math.hypot(x-p[n-3],y-p[n-2])<step)return;
 p.push(round2(x),round2(y),stroke.pen?round2(e.pressure||.3):.5);
}
function drawLive(){
 if(!stroke||stroke.raf)return;
 stroke.raf=requestAnimationFrame(()=>{
  if(!stroke)return;stroke.raf=0;
  if(stroke.pg.isConnected&&stroke.s)drawStroke(canvasFor(stroke.pg,'live'),stroke.s);
 });
}
function inkMove(e){
 if(!stroke||stroke.id!==e.pointerId)return false;
 if(stroke.pen)lastPen=performance.now();
 const list=e.getCoalescedEvents?e.getCoalescedEvents():[];
 for(const q of list.length?list:[e]){
  if(stroke.kind==='rub'){const [x,y]=pointOn(stroke.pg,q);rubAt(x,y)}else addPoint(q);
 }
 drawLive();e.preventDefault();return true;
}
function inkUp(e){
 if(!stroke||stroke.id!==e.pointerId)return false;
 if(stroke.pen)lastPen=performance.now();
 const {pg,page,s,before}=stroke;cancelAnimationFrame(stroke.raf);stroke=null;
 if(s){inkPages[page]=[...before,s];const {w,h,box,rotation}=pg.info;inkInfo[page]={w,h,box,rotation}}
 if(inkOf(page)!==before)inkChange(page,before);
 if(pg.isConnected){if(s)canvasFor(pg,'live');paintPage(pg)}
 return true;
}
// A second finger means zooming. Drop the mark the first finger has just started.
function inkCancel(){
 if(!stroke)return;
 const {pg,page,before}=stroke;cancelAnimationFrame(stroke.raf);stroke=null;
 inkPages[page]=before;if(pg.isConnected){canvasFor(pg,'live');paintPage(pg)}
}
function nearStroke(s,x,y,r){
 const p=s.p,reach=r+s.w/2;
 for(let i=0;i<p.length;i+=3){
  const x1=p[i],y1=p[i+1],j=i+3<p.length?i+3:i,dx=p[j]-x1,dy=p[j+1]-y1,len=dx*dx+dy*dy;
  const t=len?clamp(((x-x1)*dx+(y-y1)*dy)/len,0,1):0;
  if(Math.hypot(x-x1-t*dx,y-y1-t*dy)<reach)return true;
 }
 return false;
}
function rubAt(x,y){
 const list=inkOf(stroke.page),r=9*stroke.pg.info.w/parseFloat(stroke.pg.style.width)/folio.zoom.k,rest=list.filter(s=>!nearStroke(s,x,y,r));
 if(rest.length!==list.length){inkPages[stroke.page]=rest;paintPage(stroke.pg)}
}

// ---- The tray
function inkBar(){
 const b=(a,icon,title,on,v='')=>'<button data-a="'+a+'" data-v="'+v+'" aria-label="'+title+'" title="'+title+'" aria-pressed="'+!!on+'" class="'+(on?'on':'')+'">'+ic(icon)+'</button>';
 return '<div class="tray">'+
 '<div class="set">'+b('inkTool','PenLine','钢笔',inkTool.kind==='pen','pen')+b('inkTool','Highlighter','荧光笔',inkTool.kind==='marker','marker')+b('inkTool','Eraser','橡皮',inkTool.kind==='rub','rub')+'</div>'+
 '<div class="set">'+inkColors.map(([c,t],i)=>'<button class="well'+(i===inkTool.color?' on':'')+'" data-a="inkColor" data-v="'+i+'" aria-label="'+t+'" title="'+t+'" aria-pressed="'+(i===inkTool.color)+'"><i style="background:'+c+'"></i></button>').join('')+'</div>'+
 '<div class="set">'+inkSizes.map(([,t],i)=>'<button class="nib'+(i===inkTool.size?' on':'')+'" data-a="inkSize" data-v="'+i+'" aria-label="'+t+'" title="'+t+'" aria-pressed="'+(i===inkTool.size)+'"><i style="width:'+(5+i*5)+'px;height:'+(5+i*5)+'px"></i></button>').join('')+'</div>'+
 '<div class="set">'+b('inkUndo','Undo2','撤销')+b('inkRedo','Redo2','重做')+b('inkFinger','Hand',fingerDraws()?'手指书写：开':'手指书写：关',fingerDraws())+b('inkClear','Trash2','清除本页手写')+'</div>'+
 '</div>'+txt('inkDone','完成','','primary','Check');
}
function inkButtons(){
 const u=$('[data-a="inkUndo"]'),r=$('[data-a="inkRedo"]');
 if(u)u.disabled=!inkUndo.length;if(r)r.disabled=!inkRedo.length;
}
function startInk(){
 dismiss();pdfClear();
 if(!inkReady)return say('手写笔记未能读取，请重新打开文档');
 stopVoice();voiceEnded();
 inkMode=inkForce=true;document.documentElement.classList.remove('immersive');document.documentElement.classList.add('ink-mode');
 syncBook();
}
function endInk(){
 if(!inkMode)return;
 inkCancel();inkMode=false;flushInk();document.documentElement.classList.remove('ink-mode');
 inkForce=false;if(paperSession)syncBook();
}
function clearInkPages(v){
 const pages=v===''?visiblePages().filter(p=>inkOf(p).length):[+v];
 if(!pages.length)return say('本页还没有手写内容');
 if(pages.length>1)return sheet('清除哪一页？',pages.map(p=>listItem('inkClear','Trash2','第 '+(p+1)+' 页',p)).join(''));
 const p=pages[0],before=inkOf(p);dismiss();inkPages[p]=[];inkChange(p,before);repaintBook();say('已清除第 '+(p+1)+' 页手写，可以撤销');
}
function inkAction(a,v){
 switch(a){
  case 'ink':startInk();break;
  case 'inkDone':endInk();break;
  case 'inkTool':inkTool.kind=v;pdfFooter();break;
  case 'inkColor':inkTool.color=+v;if(inkTool.kind==='rub')inkTool.kind='pen';pdfFooter();break;
  case 'inkSize':inkTool.size=+v;pdfFooter();break;
  case 'inkFinger':inkTool.finger=!fingerDraws();pdfFooter();say(inkTool.finger?'手指可以书写，双指缩放':'手指用来翻页和缩放，书写请用手写笔');break;
  case 'inkUndo':inkRevert(inkUndo,inkRedo,'before');break;
  case 'inkRedo':inkRevert(inkRedo,inkUndo,'after');break;
  case 'inkClear':clearInkPages(v);break;
 }
}
const inkedPages=()=>Object.keys(inkPages).map(Number).filter(p=>inkOf(p).length).sort((a,b)=>a-b);
// For the scrolling view. PDFKit draws one width per annotation, so group equal pens.
function inkMarks(){
 const out=[];
 for(const page of inkedPages()){
  const info=inkInfo[page];if(!info)continue;
  const groups={};
  for(const s of inkOf(page)){
   let mean=0;for(let i=2;i<s.p.length;i+=3)mean+=s.p[i];mean/=s.p.length/3;
   const w=round2(s.k==='marker'?s.w:s.w*(.45+1.1*Math.round(mean*5)/5)),key=s.k+s.c+w,line=[];
   for(let i=0;i<s.p.length;i+=3){const q=toPage(info,s.p[i],s.p[i+1]);line.push(round2(q[0]),round2(q[1]))}
   if(line.length===2)line.push(line[0]+.1,line[1]);
   const n=parseInt(s.c.slice(1),16);
   (groups[key]=groups[key]||{kind:'ink',page,width:w,rgba:[(n>>16)/255,(n>>8&255)/255,(n&255)/255,s.k==='marker'?.36:1],paths:[]}).paths.push(line);
  }
  out.push(...Object.values(groups));
 }
 return out;
}
