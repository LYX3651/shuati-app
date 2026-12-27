// Book view: PDF pages as the facing leaves of an open book. Native code supplies page
// images and character positions. Everything here must parse on iOS 14.
let folio=null,inkForce=false,folioSerial=0;
const isWide=()=>innerWidth>innerHeight&&innerWidth>=900;
const viewKey=()=>isWide()?'wide':'tall';
const bookChosen=()=>((db.prefs.pdfView||{})[viewKey()]||(isWide()?'book':'scroll'))==='book';
const bookWanted=()=>inkForce||bookChosen();
const clamp=(v,a,b)=>Math.max(a,Math.min(b,v));
const calm=()=>matchMedia('(prefers-reduced-motion: reduce)').matches;
// Page 1 is a right-hand page, as in a printed book: [cover|1] [2|3] [4|5] …
const spreadOf=p=>folio.two?(p+1)>>1:p;
const lastSpread=()=>folio.two?folio.count>>1:folio.count-1;
function pagesOf(s){
 if(!folio.two)return [-1,s];
 const l=2*s-1,r=2*s;return [l>=0?l:-1,r<folio.count?r:-1];
}
const visiblePages=()=>pagesOf(folio.spread).filter(p=>p>=0);
// A question or narration covers what the reader sees: both pages of an open spread.
function materialPages(b,page){
 return folio&&folio.two&&b===active&&spreadOf(page)===folio.spread?visiblePages():[page];
}
function pageTitle(b,page){
 const ps=materialPages(b,page);
 return ps.length>1?'第 '+(ps[0]+1)+'–'+(ps[1]+1)+' 页':b.units[page].title;
}

// ---- Page coordinates. The view space is the page as displayed: points, origin top left.
function toView(info,x,y){
 const u=x-info.box[0],v=y-info.box[1],w=info.box[2],h=info.box[3];
 switch(((info.rotation%360)+360)%360){
  case 90:return [v,u];
  case 180:return [w-u,v];
  case 270:return [h-v,w-u];
 }
 return [u,h-v];
}
function toPage(info,x,y){
 const w=info.box[2],h=info.box[3];let u,v;
 switch(((info.rotation%360)+360)%360){
  case 90:u=y;v=x;break;
  case 180:u=w-x;v=y;break;
  case 270:u=w-y;v=h-x;break;
  default:u=x;v=h-y;
 }
 return [u+info.box[0],v+info.box[1]];
}
function mapRect(fn,info,x,y,w,h){
 const a=fn(info,x,y),b=fn(info,x+w,y+h);
 return [Math.min(a[0],b[0]),Math.min(a[1],b[1]),Math.abs(a[0]-b[0]),Math.abs(a[1]-b[1])];
}

// ---- Page images
const wantedWidth=()=>Math.min(2400,Math.ceil(folio.leafW*Math.min(3,devicePixelRatio||1)*folio.zoom.k));
const readyPage=p=>{const e=folio&&folio.cache.get(p);return e&&e.data};
function loadPage(p){
 const f=folio,width=wantedWidth();let e=f.cache.get(p);
 if(e&&e.width>=width*.85)return e.promise;
 const old=e&&e.data;
 e={width,data:old,promise:null};
 e.promise=(async()=>{
  const r=await bridge('pageImage',{file:f.file,page:p,width});
  if(!r||!r.image)throw Error('无法绘制第 '+(p+1)+' 页');
  const img=new Image();
  await new Promise((ok,no)=>{img.onload=ok;img.onerror=()=>no(Error('无法显示第 '+(p+1)+' 页'));img.src='data:image/jpeg;base64,'+r.image});
  return e.data={img,w:r.w,h:r.h,box:r.box,rotation:r.rotation||0};
 })();
 e.promise.catch(()=>{if(f.cache.get(p)===e)f.cache.delete(p)});
 f.cache.set(p,e);
 if(f.cache.size>12){
  const here=spreadOf(active.unit),far=Array.from(f.cache.keys()).sort((a,b)=>Math.abs(spreadOf(b)-here)-Math.abs(spreadOf(a)-here));
  for(const k of far.slice(0,f.cache.size-12))if(k!==p)f.cache.delete(k);
 }
 return e.promise;
}
async function preload(){
 const f=folio,s=f.spread;
 for(const p of [...pagesOf(s+1),...pagesOf(s-1)]){
  if(folio!==f||f.spread!==s)return;
  if(p>=0&&p<f.count)await loadPage(p).catch(()=>{});
 }
}

// ---- Layout
function fitLeaf(){
 const f=folio,st=f.stage.getBoundingClientRect(),padX=f.two?44:26,padY=document.documentElement.classList.contains('immersive')?30:st.height<420?10:20;
 let h=st.height-2*padY,w=h*f.ratio;
 const max=(st.width-2*padX)/(f.two?2:1);
 if(w>max){w=max;h=w/f.ratio}
 f.leafW=Math.floor(w);f.leafH=Math.floor(h);
 f.left=Math.round((st.width-f.leafW*(f.two?2:1))/2);f.top=Math.round((st.height-f.leafH)/2);
 f.spineX=f.left+(f.two?f.leafW:0);f.width=st.width;f.height=st.height;
 const body=f.body.style;
 body.width=f.leafW*(f.two?2:1)+'px';body.height=f.leafH+'px';body.left=f.left+'px';body.top=f.top+'px';
 for(const el of [f.l,f.r]){el.style.width=f.leafW+'px';el.style.height=f.leafH+'px'}
 f.r.style.left=(f.two?f.leafW:0)+'px';
 const d=Math.min(2,devicePixelRatio||1);
 f.curl.width=Math.round(f.width*d);f.curl.height=Math.round(f.height*d);
 edges();
}
// The stacks of paper at each side grow and shrink with reading progress.
function edges(){
 const f=folio,done=f.count>1?f.spread/Math.max(1,lastSpread()):0,total=clamp(4+f.count/14,5,17);
 f.el.style.width=(f.two?Math.round(done*total)+1:0)+'px';f.er.style.width=Math.round((1-done)*total)+1+'px';
}
function fillLeaf(el,p){
 const f=folio;
 el.dataset.page=p;
 const data=p>=0?readyPage(p):null;
 el.classList.toggle('blank',p<0);
 if(data)placePage(el,p,data);
 else{
  el.innerHTML=p<0?'':'<div class="pgwait">'+(p+1)+'</div>';
 }
 if(p<0)return;
 loadPage(p).then(d=>{
  if(folio===f&&+el.dataset.page===p&&(!el.firstChild||el.firstChild.info!==d))placePage(el,p,d);
 }).catch(e=>{if(folio===f&&+el.dataset.page===p&&!readyPage(p))el.innerHTML='<div class="pgwait">'+esc(e.message)+'</div>'});
}
function pageBox(d){
 const f=folio,k=Math.min(f.leafW/d.w,f.leafH/d.h);
 return {k,w:d.w*k,h:d.h*k,x:(f.leafW-d.w*k)/2,y:(f.leafH-d.h*k)/2};
}
function placePage(el,p,d){
 const b=pageBox(d),pg=document.createElement('div');
 pg.className='pg';pg.info=d;pg.page=p;
 pg.style.cssText='left:'+b.x+'px;top:'+b.y+'px;width:'+b.w+'px;height:'+b.h+'px';
 const img=d.img.cloneNode();img.alt='第 '+(p+1)+' 页';img.draggable=false;
 pg.appendChild(img);
 for(const name of ['marks','ink','live']){const c=document.createElement('canvas');c.className=name;pg.appendChild(c)}
 const words=document.createElement('div');words.className='words';pg.appendChild(words);
 el.innerHTML='';el.appendChild(pg);
 paintPage(pg);layWords(pg);
}
const shownPages=()=>folio?Array.from(folio.body.querySelectorAll('.pg')):[];
function canvasFor(pg,name){
 const c=pg.querySelector('.'+name),w=parseFloat(pg.style.width),h=parseFloat(pg.style.height);
 const d=Math.min((devicePixelRatio||1)*folio.zoom.k,2600/Math.max(w,h));
 const W=Math.round(w*d),H=Math.round(h*d);
 if(c.width!==W||c.height!==H){c.width=W;c.height=H}
 const g=c.getContext('2d');g.setTransform(1,0,0,1,0,0);g.clearRect(0,0,W,H);
 const k=W/pg.info.w;g.setTransform(k,0,0,k,0,0);return g;
}
const markInk={honey:'250,178,31',mint:'43,196,133',sky:'59,156,255',rose:'255,89,117'};
function drawMarks(g,p,info){
 for(const n of db.notes)if(n.book===active.id&&n.pdfRects)for(const r of n.pdfRects)if(r[0]===p){
  const [x,y,w,h]=mapRect(toView,info,r[1],r[2],r[3],r[4]),line=n.kind==='line';
  g.fillStyle='rgba('+(markInk[n.color]||markInk.honey)+','+(line?1:.4)+')';
  if(line)g.fillRect(x,y+h-Math.max(1,h*.07),w,Math.max(1,h*.07));else g.fillRect(x,y,w,h);
 }
}
function paintPage(pg){
 drawMarks(canvasFor(pg,'marks'),pg.page,pg.info);
 const g=canvasFor(pg,'ink');for(const s of inkOf(pg.page))drawStroke(g,s);
}
const repaintBook=()=>shownPages().forEach(paintPage);

// ---- Selectable text. One transparent span per run, stretched to the printed width.
function textRuns(raw,info){
 const text=raw&&raw.text||'',cells=[];
 for(const b of raw&&raw.boxes||[]){
  const c=String.fromCodePoint(text.codePointAt(b[0])||32);
  if(c==='\n'||c==='\r'||!(b[4]>0))continue;
  const [x,y,w,h]=mapRect(toView,info,b[1],b[2]-b[3]/2,b[4],b[3]);
  cells.push({c,x,y,w,h});
 }
 const runs=[];let down=0,up=0;
 for(const c of cells){
  const run=runs[runs.length-1],a=run&&run[run.length-1];
  const same=a&&Math.abs((a.y+a.h/2)-(c.y+c.h/2))<.5*Math.min(a.h,c.h);
  if(same&&Math.abs(c.x-a.x)<3.2*Math.max(a.h,a.w,c.w))run.push(c);
  else{if(a&&!same)c.y>a.y?down++:up++;runs.push([c])}
 }
 for(const r of runs)r.sort((a,b)=>a.x-b.x);
 return up>down*1.5?runs.reverse():runs;
}
async function layWords(pg){
 const f=folio,p=pg.page;
 let raw=f.text.get(p);
 if(!raw){
  try{raw=await paperCall('text',{page:p,file:f.file})}catch(_){return}
  if(folio!==f)return;f.text.set(p,raw);if(f.text.size>24)f.text.delete(f.text.keys().next().value);
 }
 const box=pg.querySelector('.words'),k=parseFloat(pg.style.width)/pg.info.w;
 if(!pg.isConnected||box.firstChild)return;
 for(const run of textRuns(raw,pg.info)){
  const s=document.createElement('span'),first=run[0],last=run[run.length-1];
  const h=Math.max.apply(null,run.map(c=>c.h)),y=Math.min.apply(null,run.map(c=>c.y)),size=Math.max(1,h*k*.86);
  s.textContent=run.map(c=>c.c).join('');s.cells=run;
  s.wide=(last.x+last.w-first.x)*k;
  s.style.cssText='left:'+first.x*k+'px;top:'+y*k+'px;height:'+h*k+'px;line-height:'+h*k+'px;font-size:'+size+'px';
  box.appendChild(s);
 }
 // Measure every span first, then stretch: one layout instead of hundreds.
 const spans=Array.from(box.children),natural=spans.map(s=>s.getBoundingClientRect().width/f.zoom.k||1);
 spans.forEach((s,i)=>s.style.transform='scaleX('+s.wide/natural[i]+')');
}
function bookSelection(){
 if(!folio||folio.turn||inkMode||layer.children.length)return;
 const sel=getSelection(),range=sel&&sel.rangeCount&&!sel.isCollapsed?sel.getRangeAt(0):null;
 const rects=[],quote=[];let rest=10000;
 if(range)for(const pg of shownPages()){
  if(!range.intersectsNode(pg))continue;
  for(const s of pg.querySelectorAll('.words span')){
   if(!rest||!range.intersectsNode(s))continue;
   const node=s.firstChild,n=s.cells.length;
   // Offsets are UTF-16. Convert them to whole characters.
   const at=o=>Array.from(node.data.slice(0,o)).length;
   const a=range.startContainer===node?at(range.startOffset):0,b=range.endContainer===node?at(range.endOffset):n;
   const cells=s.cells.slice(a,Math.min(b,a+rest));if(!cells.length)continue;
   const x=cells[0].x,y=Math.min.apply(null,cells.map(c=>c.y)),e=cells[cells.length-1];
   const r=mapRect(toPage,pg.info,x,y,e.x+e.w-x,Math.max.apply(null,cells.map(c=>c.h)));
   if(rects.length<600)rects.push([pg.page,...r.map(v=>Math.round(v*100)/100)]);
   quote.push(cells.map(c=>c.c).join(''));rest-=cells.length;
  }
 }
 const text=quote.join('\n').trim();
 clearTimeout(clearTimer);
 // Tapping a toolbar button may drop the selection just before its click arrives.
 if(!text){clearTimer=setTimeout(()=>{if(pdfSelected){pdfSelected=null;pdfFooter()}},220);return}
 const fresh=!pdfSelected;pdfSelected={quote:text,rects};if(fresh)pdfFooter();
}

// ---- Opening and closing
async function openFolio(){
 const b=active,f=folio={id:++folioSerial,file:b.file,count:b.units.length,two:isWide(),spread:0,ratio:.707,zoom:{k:1,x:0,y:0},
  cache:new Map(),text:new Map(),pointers:new Map(),turn:null,gesture:null};
 f.spread=spreadOf(b.unit);
 const st=f.stage=document.createElement('section');
 st.className='bookstage'+(f.two?' two':' one');st.setAttribute('aria-label','书本视图');
 st.innerHTML='<div class="bookzoom"><div class="bookbody"><div class="board"></div><div class="edge el"></div><div class="edge er"></div><div class="leaf l"></div><div class="leaf r"></div><div class="spine"></div></div></div><canvas class="curl"></canvas>'+
  '<button class="zoomreset" data-a="bookFit" hidden></button>';
 const q=s=>st.querySelector(s);
 Object.assign(f,{wrap:q('.bookzoom'),body:q('.bookbody'),l:q('.l'),r:q('.r'),el:q('.el'),er:q('.er'),curl:q('.curl'),pill:q('.zoomreset')});
 app.insertBefore(st,$('.readfoot'));document.documentElement.classList.add('book-mode');
 paperCall('cover',{on:true}).catch(()=>{});
 stageEvents(f);placeStage();fitLeaf();
 try{
  const d=await loadPage(b.unit);if(folio!==f)return;
  f.ratio=clamp(d.w/d.h,.4,1.9);
 }catch(e){if(folio!==f)return;say(e.message)}
 fitLeaf();showSpread();
}
function placeStage(){
 const m=metrics(),hidden=document.documentElement.classList.contains('immersive');
 folio.stage.style.top=(hidden?0:m.top)+'px';
 folio.stage.style.height=(hidden?app.clientHeight:m.bottom-m.top)+'px';
}
function showSpread(){
 const [l,r]=pagesOf(folio.spread);
 if(folio.two)fillLeaf(folio.l,l);
 fillLeaf(folio.r,r);edges();pdfPage(active.unit);preload();
}
function closeFolio(keepNative){
 const f=folio;if(!f)return;
 stopTurn();folio=null;f.stage.remove();
 if(f.gl){const x=f.gl.getExtension('WEBGL_lose_context');if(x)x.loseContext()}
 document.documentElement.classList.remove('book-mode','immersive');
 bridge('pageImage',{}).catch(()=>{}); // releases the native drawing document
 if(keepNative&&paperSession){
  paperCall('cover',{on:false}).catch(()=>{});paperCall('marks',{marks:paperMarks()}).catch(()=>{});
  paperCall('fit',metrics()).catch(()=>{});
 }
}
// Called after opening, rotating, resizing, or changing the view.
function syncBook(){
 if(!paperSession)return;
 if(!bookWanted()){closeFolio(true);pdfFooter();pdfPage(active.unit);return}
 if(folio&&folio.two===isWide()){
  stopTurn();resetZoom();placeStage();fitLeaf();showSpread();
 }else{closeFolio(false);openFolio()}
 pdfFooter();pdfPage(active.unit);
}
function toggleView(){
 const next=bookChosen()?'scroll':'book';
 db.prefs.pdfView={...(db.prefs.pdfView||{}),[viewKey()]:next};save();
 dismiss();pdfClear();syncBook();
}
function immerse(on){
 document.documentElement.classList.toggle('immersive',on);
 if(!folio)return;placeStage();fitLeaf();showSpread();
}

// ---- Turning
function bookStep(dir){stopTurn();turnTo(clamp(folio.spread+dir,0,lastSpread()))}
function bookGo(page){
 active.unit=page;save();turnTo(spreadOf(page),page);
}
function turnTo(target,unit){
 const f=folio;stopTurn();
 if(target===f.spread){pdfPage(unit===undefined?active.unit:unit);return}
 resetZoom();
 if(calm()||!beginTurn(target,unit)){commitSpread(target,unit);return}
 f.turn.slant=f.turn.fwd?.55:-.55;release(1);
}
function commitSpread(s,unit){
 folio.spread=s;
 const ps=visiblePages();
 pdfPage(unit!==undefined&&ps.includes(unit)?unit:ps[0]);
 showSpread();
}
// The leaf is drawn from t=0, lying on the right, to t=1, lying on the left.
function beginTurn(target,unit){
 const f=folio,fwd=target>f.spread,[l0,r0]=pagesOf(f.spread),[l1,r1]=pagesOf(target);
 if(!curlReady(f))return false;
 const front=fwd?r0:r1,back=f.two?(fwd?l1:l0):-2;
 f.turn={target,unit,fwd,front,back,from:f.spread,t:fwd?0:1,slant:0,raf:0};
 const sel=getSelection();if(sel)sel.removeAllRanges();
 if(pdfSelected){pdfSelected=null;pdfFooter()}
 setTexture(f,0,front,'r');setTexture(f,1,back,'l');
 f.stage.classList.add('turning');
 drawCurl(f);
 if(fwd)fillLeaf(f.r,r1);else if(f.two)fillLeaf(f.l,l1);
 for(const p of [front,back])if(p>=0&&!readyPage(p))loadPage(p).then(()=>{
  if(folio===f&&f.turn&&f.turn.target===target){setTexture(f,0,front,'r');setTexture(f,1,back,'l');drawCurl(f)}
 }).catch(()=>{});
 return true;
}
// done=1 completes the turn and 0 lets the page fall back.
function release(done,speed=0){
 const f=folio,n=f.turn;if(!n)return;
 const end=done?(n.fwd?1:0):(n.fwd?0:1),from=n.t,slant=n.slant,dist=Math.abs(end-from);
 const time=Math.max(170,(760*Math.sqrt(dist))/(1+Math.min(1.2,speed))),began=performance.now();
 n.settling=true;n.done=done;cancelAnimationFrame(n.raf);
 const step=now=>{
  if(folio!==f||f.turn!==n)return;
  const q=clamp((now-began)/time,0,1),held=dist<.92,e=held?1-Math.pow(1-q,2.4):q<.5?4*q*q*q:1-Math.pow(-2*q+2,3)/2;
  n.t=from+(end-from)*e;n.slant=slant*(1-.6*e);
  if(q<1){drawCurl(f);n.raf=requestAnimationFrame(step)}else finishTurn(done);
 };
 n.raf=requestAnimationFrame(step);
}
function finishTurn(done){
 const f=folio,n=f.turn;if(!n)return;
 cancelAnimationFrame(n.raf);f.turn=null;
 commitSpread(done?n.target:n.from,done?n.unit:undefined);
 // The page below is in place before the animated sheet disappears.
 requestAnimationFrame(()=>{if(folio===f&&!f.turn){clearCurl(f);f.stage.classList.remove('turning')}});
}
function stopTurn(){
 const f=folio;if(!f||!f.turn)return;
 finishTurn(f.turn.settling?f.turn.done:0);
}

// ---- The sheet. Its outer edge leads, so the paper bends as it is lifted over the spine.
const bendAt=(t,u)=>{const k=.62,q=clamp(t*(1+k)-k*(1-u),0,1);return Math.PI*q*q*(3-2*q)*.5+Math.PI*q*.5};
const tiltAt=(t,slant,v)=>clamp(t+slant*(v-.5)*1.1*t*(1-t),0,1);
function edgeAt(t){let x=0;for(let i=0;i<24;i++)x+=Math.cos(bendAt(t,(i+.5)/24))/24;return x}
function timeFor(edge){let a=0,b=1;for(let i=0;i<20;i++){const m=(a+b)/2;edgeAt(m)>edge?a=m:b=m}return (a+b)/2}
const NX=36,NY=14;
function sheetMesh(f){
 const {t,slant}=f.turn,W=f.leafW,H=f.leafH,D=2.5*Math.max(2*W,H),vx=f.two?f.spineX:f.spineX+W/2,vy=f.top+H/2;
 const out=f.mesh||(f.mesh=new Float32Array((NX+1)*(NY+1)*6));let o=0;
 for(let j=0;j<=NY;j++){
  const v=j/NY,tv=tiltAt(t,slant,v);let x=0,z=0;
  for(let i=0;i<=NX;i++){
   const u=i/NX,a=bendAt(tv,u);
   if(i){const m=bendAt(tv,u-.5/NX);x+=Math.cos(m)*W/NX;z+=Math.sin(m)*W/NX}
   const s=D/(D-z),y=f.top+v*H;
   out[o++]=vx+(f.spineX+x-vx)*s;out[o++]=vy+(y-vy)*s;out[o++]=z/D;
   out[o++]=u;out[o++]=v;out[o++]=.35*Math.sin(a)+.94*Math.cos(a);
  }
 }
 return out;
}
// The shadow is the outline of the sheet, row by row, pushed away from the light.
const SOFT=13;
function shadowMesh(f,pass){
 const {t,slant}=f.turn,W=f.leafW,H=f.leafH,out=f.dark||(f.dark=new Float32Array((NY+1)*2*6));let o=0;
 const reach=.10+.34*pass/SOFT,grow=(pass/SOFT-.5)*W*.08;
 for(let j=0;j<=NY;j++){
  const v=j/NY,tv=tiltAt(t,slant,v);let x=0,z=0,a=0,b=0,top=0;
  for(let i=0;i<24;i++){
   const m=bendAt(tv,(i+.5)/24);x+=Math.cos(m)*W/24;z+=Math.sin(m)*W/24;
   a=Math.min(a,x+z*reach);b=Math.max(b,x+z*reach);top=Math.max(top,z);
  }
  const high=clamp(top/(W*.16),0,1),y=f.top+v*H+top*.05+(v-.5)*grow*1.2,dark=.029*high*(1-.35*top/W);
  for(const q of [a-grow*high,b+grow*high]){out[o++]=f.spineX+q;out[o++]=y;out[o++]=0;out[o++]=0;out[o++]=0;out[o++]=dark}
 }
 return out;
}
function curlReady(f){
 if(f.gl)return !f.gl.isContextLost();
 const g=f.curl.getContext('webgl',{alpha:true,antialias:true,depth:true,premultipliedAlpha:true});
 if(!g)return false;
 const shader=(type,code)=>{const s=g.createShader(type);g.shaderSource(s,code);g.compileShader(s);if(!g.getShaderParameter(s,g.COMPILE_STATUS))throw Error(g.getShaderInfoLog(s));return s};
 const p=g.createProgram();
 try{
  g.attachShader(p,shader(g.VERTEX_SHADER,'attribute vec3 pos;attribute vec2 uv;attribute float lit;uniform vec2 size;varying vec2 t;varying float l;void main(){gl_Position=vec4(pos.x/size.x*2.-1.,1.-pos.y/size.y*2.,-pos.z,1.);t=uv;l=lit;}'));
  g.attachShader(p,shader(g.FRAGMENT_SHADER,'precision mediump float;uniform sampler2D img;uniform float shadow;uniform float side;uniform float fade;varying vec2 t;varying float l;void main(){if(shadow>.5){float a=l*fade;gl_FragColor=vec4(0.05*a,0.04*a,0.03*a,a);return;}vec2 c=side>0.?t:vec2(1.-t.x,t.y);float b=min(1.,.66+.34*max(side*l,0.)/.94);vec3 k=texture2D(img,c).rgb*b;gl_FragColor=vec4(k*fade,fade);}'));
  g.linkProgram(p);if(!g.getProgramParameter(p,g.LINK_STATUS))throw Error(g.getProgramInfoLog(p));
 }catch(e){console.warn('page curl unavailable: '+e.message);return false}
 g.useProgram(p);
 const idx=[];
 for(let j=0;j<NY;j++)for(let i=0;i<NX;i++){const a=j*(NX+1)+i,b=a+NX+1;idx.push(a,b,a+1,a+1,b,b+1)}
 g.bindBuffer(g.ELEMENT_ARRAY_BUFFER,g.createBuffer());g.bufferData(g.ELEMENT_ARRAY_BUFFER,new Uint16Array(idx),g.STATIC_DRAW);
 g.bindBuffer(g.ARRAY_BUFFER,g.createBuffer());
 [['pos',3,0],['uv',2,12],['lit',1,20]].forEach(([name,n,at])=>{const l=g.getAttribLocation(p,name);g.enableVertexAttribArray(l);g.vertexAttribPointer(l,n,g.FLOAT,false,24,at)});
 f.uni={};for(const n of ['size','shadow','side','fade'])f.uni[n]=g.getUniformLocation(p,n);
 f.tex=[0,1].map(()=>{const t=g.createTexture();g.bindTexture(g.TEXTURE_2D,t);for(const [k,v] of [[g.TEXTURE_WRAP_S,g.CLAMP_TO_EDGE],[g.TEXTURE_WRAP_T,g.CLAMP_TO_EDGE],[g.TEXTURE_MIN_FILTER,g.LINEAR],[g.TEXTURE_MAG_FILTER,g.LINEAR]])g.texParameteri(g.TEXTURE_2D,k,v);return t});
 g.enable(g.DEPTH_TEST);g.depthFunc(g.LESS);g.enable(g.BLEND);g.blendFunc(g.ONE,g.ONE_MINUS_SRC_ALPHA);
 f.index=idx.length;f.gl=g;return true;
}
// The same page the reader sees: paper, print, marks, handwriting and the shade at the gutter.
function sheetImage(f,p,side){
 const d=Math.min(2,devicePixelRatio||1,2048/f.leafH),c=document.createElement('canvas');
 c.width=Math.round(f.leafW*d);c.height=Math.round(f.leafH*d);
 const g=c.getContext('2d');g.scale(d,d);
 const css=getComputedStyle(f.stage),paper=css.getPropertyValue('--leaf').trim()||'#fffdf7';
 g.fillStyle=p===-1?(css.getPropertyValue('--endpaper').trim()||'#d9cfb8'):paper;g.fillRect(0,0,f.leafW,f.leafH);
 const data=p>=0&&readyPage(p);
 if(data){
  const b=pageBox(data);g.save();g.globalCompositeOperation='multiply';g.drawImage(data.img,b.x,b.y,b.w,b.h);g.restore();
  g.save();g.translate(b.x,b.y);g.scale(b.k,b.k);g.beginPath();g.rect(0,0,data.w,data.h);g.clip();
  drawMarks(g,p,data);for(const s of inkOf(p))drawStroke(g,s);g.restore();
 }
 // The verso UVs are already reversed by the shader. Mirror ink in paper space
 // just once at upload, leaving the true facing page and its annotations intact.
 const reverse=!f.turn?-1:(side==='l'?f.turn.front:f.turn.back);
 const ghost=reverse>=0&&readyPage(reverse);
 if(ghost&&p!==-1){
  const b=pageBox(ghost);g.save();g.translate(f.leafW,0);g.scale(-1,1);
  g.globalCompositeOperation='multiply';g.globalAlpha=p===-2 ? .092:.045;
  g.drawImage(ghost.img,b.x,b.y,b.w,b.h);g.restore();
 }
 const w=f.leafW,x=side==='r'?0:w,s=side==='r'?1:-1,shade=g.createLinearGradient(x,0,x+s*w*.13,0);
 shade.addColorStop(0,'rgba(58,42,22,.34)');shade.addColorStop(.28,'rgba(58,42,22,.12)');shade.addColorStop(1,'rgba(58,42,22,0)');
 g.fillStyle=shade;g.fillRect(0,0,w,f.leafH);
 return c;
}
function setTexture(f,i,p,side){
 const g=f.gl;g.activeTexture(g.TEXTURE0);g.bindTexture(g.TEXTURE_2D,f.tex[i]);
 g.texImage2D(g.TEXTURE_2D,0,g.RGBA,g.RGBA,g.UNSIGNED_BYTE,sheetImage(f,p,side));
}
function clearCurl(f){if(f.gl){f.gl.viewport(0,0,f.curl.width,f.curl.height);f.gl.clearColor(0,0,0,0);f.gl.clear(f.gl.COLOR_BUFFER_BIT|f.gl.DEPTH_BUFFER_BIT)}}
function drawCurl(f){
 const g=f.gl,u=f.uni,draw=()=>g.drawElements(g.TRIANGLES,f.index,g.UNSIGNED_SHORT,0);
 clearCurl(f);
 g.uniform2f(u.size,f.width,f.height);
 // A single page leaves the screen instead of landing on a facing page.
 const fade=f.two?1:1-clamp((f.turn.t-.72)/.26,0,1);g.uniform1f(u.fade,fade);
 g.disable(g.CULL_FACE);g.disable(g.DEPTH_TEST);g.uniform1f(u.shadow,1);
 for(let k=0;k<SOFT;k++){g.bufferData(g.ARRAY_BUFFER,shadowMesh(f,k),g.DYNAMIC_DRAW);g.drawArrays(g.TRIANGLE_STRIP,0,(NY+1)*2)}
 g.enable(g.DEPTH_TEST);g.uniform1f(u.shadow,0);g.enable(g.CULL_FACE);
 g.bufferData(g.ARRAY_BUFFER,sheetMesh(f),g.DYNAMIC_DRAW);
 for(const [i,side,face] of [[0,1,g.BACK],[1,-1,g.FRONT]]){
  g.cullFace(face);g.uniform1f(u.side,side);g.bindTexture(g.TEXTURE_2D,f.tex[i]);draw();
 }
}

// ---- Zoom
function applyZoom(){
 const f=folio,z=f.zoom;
 if(z.k<=1.02){z.k=1;z.x=z.y=0}
 // Keep the book within reach of the screen.
 const limX=f.width*(z.k-1),limY=f.height*(z.k-1);
 z.x=clamp(z.x,-limX,0);z.y=clamp(z.y,-limY,0);
 f.wrap.style.transform=z.k===1?'':'translate('+z.x+'px,'+z.y+'px) scale('+z.k+')';
 f.pill.hidden=z.k===1;f.pill.textContent=Math.round(z.k*100)+'%　还原';
}
function sharpen(){
 const f=folio;if(!f)return;
 for(const pg of shownPages()){
  paintPage(pg);
  loadPage(pg.page).then(d=>{if(folio===f&&pg.isConnected&&pg.info!==d){pg.querySelector('img').src=d.img.src;pg.info=d}}).catch(()=>{});
 }
}
function resetZoom(){if(folio&&folio.zoom.k!==1){folio.zoom={k:1,x:0,y:0};applyZoom();repaintBook()}}

// ---- Touch, pencil, mouse
function stageEvents(f){
 const st=f.stage,pts=f.pointers;
 const local=e=>{const r=st.getBoundingClientRect();return {x:e.clientX-r.left,y:e.clientY-r.top}};
 st.addEventListener('pointerdown',e=>{
  if(e.target.closest('button')||layer.children.length)return;
  const p=local(e);
  if(inkMode&&e.pointerType==='pen'){
   // The hand usually lands before the pencil. The pencil wins.
   pts.clear();f.pinch=null;f.gesture=null;if(f.turn&&!f.turn.settling)release(0);
  }else if(inkMode&&e.pointerType==='touch'&&penBusy())return;
  pts.set(e.pointerId,{...p,type:e.pointerType});
  if(pts.size===2){startPinch(f);return}
  if(pts.size>2)return;
  if(inkMode&&inkDown(e))return;
  const outer=p.x<f.left+f.leafW*.12||p.x>f.width-f.left-f.leafW*.12;
  f.gesture={id:e.pointerId,x:p.x,y:p.y,at:performance.now(),mode:'',mouse:e.pointerType==='mouse',
   text:!!e.target.closest('.words span'),outer,had:!!pdfSelected};
 });
 st.addEventListener('pointermove',e=>{
  if(!pts.has(e.pointerId))return;
  const p=local(e);Object.assign(pts.get(e.pointerId),p);
  if(f.pinch){movePinch(f);e.preventDefault();return}
  if(inkMode&&inkMove(e))return;
  const g=f.gesture;if(!g||g.id!==e.pointerId)return;
  const dx=p.x-g.x,dy=p.y-g.y,now=performance.now();
  if(!g.mode){
   if(Math.hypot(dx,dy)<9)return;
   const sel=getSelection(),selecting=sel&&!sel.isCollapsed;
   // A long press starts a text selection. The mouse selects over words and turns at the margins.
   if(!inkMode&&(selecting||!g.mouse&&now-g.at>420||g.mouse&&g.text&&!g.outer)){g.mode='select';return}
   if(f.zoom.k>1){g.mode='pan';g.zx=f.zoom.x;g.zy=f.zoom.y}
   else if(Math.abs(dx)>Math.abs(dy)*1.1)dragTurn(f,g,dx);
   else{g.mode='none';return}
   try{st.setPointerCapture(e.pointerId)}catch(_){}
  }
  if(g.mode==='pan'){f.zoom.x=g.zx+dx;f.zoom.y=g.zy+dy;applyZoom()}
  if(g.mode==='turn'&&f.turn&&!f.turn.settling){
   const n=f.turn,edge=clamp((n.fwd?1:-1)+dx*g.gain/f.leafW,-1,1);
   n.t=timeFor(edge);n.slant=clamp((g.y+dy*.6-f.top)/f.leafH*2-1,-1,1)*(n.fwd?.9:-.9);
   g.v=.6*(g.v||0)+.4*(p.x-(g.lx===undefined?g.x:g.lx))/Math.max(1,now-(g.lt||g.at));g.lx=p.x;g.lt=now;
   if(!n.raf)n.raf=requestAnimationFrame(()=>{n.raf=0;if(folio===f&&f.turn===n&&!n.settling)drawCurl(f)});
  }
  e.preventDefault();
 });
 const up=e=>{
  if(!pts.delete(e.pointerId))return;
  if(f.pinch){if(pts.size<2){f.pinch=null;f.gesture=null;sharpen()}return}
  if(inkMode&&inkUp(e))return;
  const g=f.gesture;f.gesture=null;if(!g||g.id!==e.pointerId)return;
  if(g.mode==='turn'&&f.turn&&!f.turn.settling){
   const n=f.turn,v=(g.v||0)*(n.fwd?-1:1),progress=n.fwd?n.t:1-n.t;
   release(e.type!=='pointercancel'&&(v>.35||v>-.25&&progress>.42)?1:0,Math.abs(g.v||0));return;
  }
  if(g.mode||e.type==='pointercancel'||performance.now()-g.at>320)return;
  const sel=getSelection();
  if(g.had||sel&&!sel.isCollapsed){if(sel)sel.removeAllRanges();pdfClear();return}
  if(f.zoom.k>1||inkMode)return;
  if(g.x<f.left+f.leafW*(f.two?.2:.18))bookStep(-1);
  else if(g.x>f.width-f.left-f.leafW*(f.two?.2:.18))bookStep(1);
  else immerse(!document.documentElement.classList.contains('immersive'));
 };
 st.addEventListener('pointerup',up);st.addEventListener('pointercancel',up);
 // WebKit can still start its own pan or magnifier while a pencil or finger is drawing.
 st.addEventListener('touchmove',e=>{if(inkMode||f.turn||f.pinch||f.zoom.k>1)e.preventDefault()},{passive:false});
 st.addEventListener('contextmenu',e=>{if(inkMode)e.preventDefault()});
}
function dragTurn(f,g,dx){
 stopTurn();
 const target=f.spread+(dx<0?1:-1);
 if(target<0||target>lastSpread()){g.mode='none';say(dx<0?'已是最后一页':'已是第一页');return}
 g.mode='turn';
 if(calm()||!beginTurn(target)){commitSpread(target);g.mode='none';return}
 f.turn.dragged=true;
 // Near the margin the edge follows the finger exactly. From mid-page it catches up.
 const reach=f.turn.fwd?g.x-(f.spineX-f.leafW):(f.spineX+f.leafW)-g.x;
 g.gain=clamp(2*f.leafW/Math.max(reach,f.leafW*.6),1,f.two?2.4:2);
}
function startPinch(f){
 if(inkMode)inkCancel();
 if(f.turn&&!f.turn.settling)release(0);
 f.gesture=null;
 const [a,b]=Array.from(f.pointers.values());
 f.pinch={d:Math.max(20,Math.hypot(a.x-b.x,a.y-b.y)),x:(a.x+b.x)/2,y:(a.y+b.y)/2,z:{...f.zoom}};
}
function movePinch(f){
 const [a,b]=Array.from(f.pointers.values());if(!b)return;
 const s=f.pinch,k=clamp(s.z.k*Math.hypot(a.x-b.x,a.y-b.y)/s.d,1,4),x=(a.x+b.x)/2,y=(a.y+b.y)/2;
 f.zoom={k,x:x-(s.x-s.z.x)*k/s.z.k,y:y-(s.y-s.z.y)*k/s.z.k};applyZoom();
}
document.addEventListener('keydown',e=>{
 if(!folio||layer.children.length||/^(INPUT|TEXTAREA|SELECT)$/.test(e.target.tagName))return;
 if(e.key==='ArrowRight'||e.key==='PageDown'){e.preventDefault();bookStep(1)}
 if(e.key==='ArrowLeft'||e.key==='PageUp'){e.preventDefault();bookStep(-1)}
});
