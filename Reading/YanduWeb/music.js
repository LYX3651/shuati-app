// Covers are stored separately: reading progress never serializes a GIF.
async function jacketFile(op,key,data){
 if(native)return bridge('jacket',{op,key,data});
 const k='yd-jacket-'+key;
 if(op==='write')localStorage.setItem(k,data);
 else if(op==='delete')localStorage.removeItem(k);
 else return localStorage.getItem(k);
}
const jacketMotion=matchMedia('(prefers-reduced-motion: reduce)');
async function fillJacket(el){
 const key=el.dataset.jacket;
 if(!key||el.dataset.loading)return;
 el.dataset.loading='1';
 try{
  const src=await jacketFile('read',key);
  if(!el.isConnected||!/^data:image\/(gif|png|jpeg|webp|apng);base64,/i.test(src))return;
  const image=new Image();image.alt='';
  image.onload=()=>{
   if(!el.isConnected)return;
   let picture=image;
   if(jacketMotion.matches){
    picture=document.createElement('canvas');picture.width=image.naturalWidth;picture.height=image.naturalHeight;
    picture.getContext('2d').drawImage(image,0,0);
   }
   el.insertBefore(picture,el.firstChild);
  };
  image.src=src;
 }catch(e){delete el.dataset.loading}
}
const visibleJackets=new IntersectionObserver(entries=>entries.forEach(({target,isIntersecting})=>{
 if(isIntersecting){visibleJackets.unobserve(target);fillJacket(target)}
}),{rootMargin:'120px'});
new MutationObserver(changes=>{
 for(const change of changes){
  for(const el of change.addedNodes)if(el.nodeType===1){
   if(el.matches('[data-jacket]'))visibleJackets.observe(el);
   el.querySelectorAll('[data-jacket]').forEach(x=>visibleJackets.observe(x));
  }
  for(const el of change.removedNodes)if(el.nodeType===1&&el.childElementCount){
   visibleJackets.unobserve(el);el.querySelectorAll('[data-jacket]').forEach(x=>visibleJackets.unobserve(x));
  }
 }
}).observe(document.body,{childList:true,subtree:true});
function jacketMenu(b){
 sheet('更换封面','<div class="jacketPreview">'+cover(b)+'</div><label class="jacketPick">'+ic('FolderOpen')+'选择图片或动图<input type="file" id="jacketPick" accept=".gif,.webp,.png,.apng,.jpg,.jpeg,image/gif,image/webp,image/png,image/jpeg"></label><p class="fine">支持 GIF、动态 WebP、PNG 和 JPEG，单张最多 4 MB。建议使用竖版 5:7 图片。</p>'+(b.jacket?txt('defaultJacket','恢复原封面',b.id,'soft'):''));
 $('#jacketPick').onchange=e=>{const file=e.target.files[0];if(file)changeJacket(b,file).catch(e=>say(e.message))};
}
async function changeJacket(b,file){
 const old=b.jacket;
 let key;
 if(file){
  if(file.size>4194304||!file.size)throw Error('请选择 4 MB 内的封面');
  const data=await new Promise((ok,no)=>{
   const r=new FileReader();r.onload=()=>ok(r.result);r.onerror=()=>no(Error('图片读取失败'));r.readAsDataURL(file);
  });
  if(!/^data:image\/(gif|png|jpeg|webp|apng);base64,/i.test(data))throw Error('请选择 GIF、WebP、PNG 或 JPEG 图片');
  const img=new Image();
  await new Promise((ok,no)=>{img.onload=ok;img.onerror=()=>no(Error('图片无法显示'));img.src=data});
  if(img.naturalWidth*img.naturalHeight>12000000)throw Error('请使用不超过 1200 万像素的图片');
  key=uid();await jacketFile('write',key,data);
 }
 b.jacket=key;
 if(!await save(true)){b.jacket=old;if(key)await jacketFile('delete',key);return}
 if(old)await jacketFile('delete',old).catch(()=>{});
 show('shelf');
}
function liftJacket(button){
 if(jacketMotion.matches)return;
 const book=byId(button.dataset.v);if(!book)return;
 document.querySelectorAll('.liftBook').forEach(el=>el.remove());
 const source=button.querySelector('.cover'),r=(source||button).getBoundingClientRect();
 if(!r.width||!r.height)return;
 const h=Math.min(innerHeight*.77,innerWidth*1.19,760),w=h/1.44;
 const pane=document.createElement('div');pane.className='liftBook';pane.setAttribute('aria-hidden','true');
 const scale=Math.min(r.width/w,r.height/h);
 pane.style.cssText='width:'+w+'px;height:'+h+'px;--lift-x:'+(r.left+r.width/2-innerWidth/2)+'px;--lift-y:'+(r.top+r.height/2-innerHeight/2)+'px;--lift-scale:'+scale;
 pane.innerHTML='<div class="liftPages"></div><div class="liftFront">'+(source?source.outerHTML:cover(book))+'</div>';
 const copied=pane.querySelector('[data-jacket]');
 if(copied&&!copied.querySelector('img'))delete copied.dataset.loading;
 const curtain=document.createElement('div');curtain.className='liftCurtain';
 document.body.append(curtain,pane);setTimeout(()=>{pane.remove();curtain.remove()},740);
}

function audioIcon(body){
 return '<svg aria-hidden="true" width="23" height="23" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round">'+body+'</svg>';
}
ICONS.Music=audioIcon('<path d="M9 18V5l12-3v13M9 9l12-3"/><ellipse cx="6" cy="18" rx="3" ry="2.6"/><ellipse cx="18" cy="15" rx="3" ry="2.6"/>');
ICONS.StartMusic=audioIcon('<path d="M6 4L20 12 6 20Z" fill="currentColor"/>');
ICONS.PrevMusic=audioIcon('<path d="M5 5v14M19 5L9 12l10 7Z" fill="currentColor"/>');
ICONS.NextMusic=audioIcon('<path d="M19 5v14M5 5l10 7-10 7Z" fill="currentColor"/>');
ICONS.Sound=audioIcon('<path d="M3 9h4l5-4v14l-5-4H3zM16 9q3 3 0 6M19 6q6 6 0 12"/>');
const songTime=t=>Math.floor(t/60)+':'+String(Math.floor(t%60)).padStart(2,'0');
let audioState={tracks:[]},musicTimer,musicDrag='',musicPending='',pollBusy=false;
function renderMusic(fresh){
 const root=$('#player');if(!root)return;
 const s=audioState,track=s.tracks.find(t=>t.id===s.selected);
 const changed=root.dataset.current!==s.selected||root.dataset.playing!==String(s.playing);
 if(fresh||changed){
  root.dataset.current=s.selected;root.dataset.playing=s.playing;
  $('#songTitle').textContent=track?track.title:'把喜欢的音乐带进书里';
  $('#songInfo').textContent=track?track.format+'   /   '+(s.playing?'正在播放':'已暂停'):'阅读时也能听歌，和朗读分别控制';
  root.querySelectorAll('.transport button,#position').forEach(el=>el.disabled=!track);
  const toggle=$('.transport [data-v="toggle"]');
  toggle.innerHTML=ic(s.playing?'Pause':'StartMusic');toggle.setAttribute('aria-label',toggle.title=s.playing?'暂停':'播放');
  $('#trackCount').textContent=s.tracks.length+' 首';
  $('#songList').innerHTML=s.tracks.map((t,i)=>'<div class="songRow'+(t===track?' chosen':'')+'"><button data-a="track" data-v="'+esc(t.id)+'"><small>'+(t===track?ic('Music'):String(i+1).padStart(2,'0'))+'</small><span>'+esc(t.title)+'</span><time>'+songTime(t.length)+'</time></button>'+btn('dropSong','Trash2','移除歌曲',t.id)+'</div>').join('')||'<p class="fine">从「文件」多选 MP3、WAV、FLAC、M4A、AAC 等本地音频，单首最多 256 MB。</p>';
 }
 const duration=track?track.length:0;
 if(musicDrag!=='position'){
  $('#position').max=duration||1;$('#position').value=s.position||0;
  $('#elapsed').textContent=songTime(s.position||0);
 }
 $('#duration').textContent=songTime(duration);
 if(musicDrag!=='level'){$('#level').value=Math.round(100*s.volume);$('#levelText').textContent=$('#level').value+'%'}
 $('#songStatus').textContent=s.status||(musicPending?'正在导入…':'');
 $('#songStatus').hidden=!$('#songStatus').textContent;
 root.querySelectorAll('.songAdd button').forEach(b=>b.disabled=!!musicPending);
}
async function musicCall(op,p={}){
 const result=await bridge('music',{op,...p});
 if(!result||typeof result!=='object')throw Error('此版本暂不支持音乐');
 Object.assign(audioState,result);renderMusic(!!result.tracks);
}
async function musicSheet(){
 await musicCall('list');
 sheet('阅读音乐','<div id="player"><div class="nowMusic"><div class="record"><i></i></div><div><strong id="songTitle"></strong><small id="songInfo"></small></div></div>'+
 '<div class="seekRow"><time id="elapsed"></time><input aria-label="播放进度" id="position" type="range" min="0" step=".1"><time id="duration"></time></div>'+
 '<div class="transport">'+btn('song','PrevMusic','上一首','prev')+btn('song','StartMusic','播放','toggle')+btn('song','NextMusic','下一首','next')+'</div>'+
 '<div class="musicLevel">'+ic('Sound')+'<label for="level">音乐音量</label><input type="range" id="level" min="0" max="100"><output id="levelText"></output></div>'+
 '<div class="libraryHead"><h3>我的曲库</h3><small id="trackCount"></small><div class="songAdd">'+txt('song','本地','pick','soft','Plus')+'</div></div><div id="songStatus" role="status" hidden></div><div id="songList"></div></div>','musicPanel','music');
 renderMusic(true);
 for(const id of ['level','position']){
  const input=$('#'+id);
  input.oninput=()=>{
   musicDrag=id;
   if(id==='level'){
    $('#levelText').textContent=input.value+'%';
    bridge('music',{op:'volume',value:input.value/100}).catch(e=>say(e.message));
   }else $('#elapsed').textContent=songTime(+input.value);
  };
  input.onchange=async()=>{
   try{await musicCall(id==='level'?'volume':'seek',{value:id==='level'?input.value/100:+input.value,commit:true})}
   catch(e){say(e.message)}finally{musicDrag=''}
  };
  input.onpointercancel=()=>{musicDrag=''};
 }
 clearInterval(musicTimer);musicDrag='';
 musicTimer=setInterval(async()=>{
  if(!$('#player')){clearInterval(musicTimer);return}
  if(pollBusy||document.hidden||musicDrag)return;
  pollBusy=true;try{await musicCall('state')}catch(e){clearInterval(musicTimer);say(e.message)}finally{pollBusy=false}
 },650);
}
async function musicCommand(op){
 if(op!=='pick')return musicCall(op);
 if(musicPending)return;
  const count=audioState.tracks.length;
 musicPending=op;renderMusic();
 try{await musicCall(op);if(audioState.tracks.length>count)say('已加入曲库')}
 catch(e){await musicCall('list');throw e}
 finally{musicPending='';renderMusic()}
}
