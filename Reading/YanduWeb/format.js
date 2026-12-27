// Answers are untrusted. No raw HTML, image downloads or model-supplied DOM attributes.
const answerMD=(()=>{
 const md=window.markdownit({html:false,linkify:false,breaks:true,typographer:false,maxNesting:28});
 md.renderer.rules.image=(ts,i)=>esc(ts[i].content);
 const symbols={tip:'Lightbulb',idea:'Lightbulb',note:'NotebookPen',check:'Check',star:'Star',book:'BookOpen',target:'Target',brain:'Brain',sparkles:'Sparkles',warning:'CircleHelp',clock:'Clock3'};
 for(const key of Object.keys(ICONS))symbols[key.toLowerCase()]=key;
 md.inline.ruler.before('escape','study_symbol',(s,silent)=>{
   if(s.src[s.pos]!==':')return false;
   const m=/^:(?:icon[-:])?([a-z][\w-]{0,32}):/i.exec(s.src.slice(s.pos,s.pos+42));
   if(!m)return false;
   const key=symbols[m[1].replace(/[-_]/g,'').toLowerCase()];
   if(typeof key!=='string')return false;
   if(!silent)s.push('study_symbol','',0).content=key;
   s.pos+=m[0].length;return true;
 });
 md.renderer.rules.study_symbol=(ts,i)=>'<span class="studyIcon">'+ic(ts[i].content)+'</span>';
 function formula(source,block){
   const text=source.trim();if(!text||text.length>3600)return esc(source);
   try{
    const result=katex.renderToString(text,{displayMode:block,throwOnError:true,trust:false,strict:'ignore',maxExpand:500,maxSize:12});
    return '<span class="'+(block?'equation':'mathInline')+'">'+result+'</span>';
   }catch(_){return '<code class="mathSource">'+esc(source)+'</code>'}
 }
 md.inline.ruler.before('escape','study_math',(s,silent)=>{
   const start=s.pos,src=s.src;
   const lead=src.slice(start,start+2);
   const end=lead==='\\('? '\\)':lead==='\\['?'\\]':lead==='$$'?'$$':src[start]==='$'?'$':'';
   if(!end)return false;
   const begin=start+end.length;
   if(end==='$'&&/\s/.test(src[begin]||''))return false;
   let p=begin;
   while((p=src.indexOf(end,p))>=0&&p<s.posMax&&src[p-1]==='\\')p+=end.length;
   if(p<=begin||p+end.length>s.posMax||p-begin>3600)return false;
   const value=src.slice(begin,p);
   if(end==='$'&&(/\s$/.test(value)||value.includes('\n')||/\d/.test(src[p+1]||'')))return false;
   if(!silent){const token=s.push('study_math','',0);token.content=value;token.meta=end==='$$'||end==='\\]'}
   s.pos=p+end.length;return true;
 });
 md.renderer.rules.study_math=(ts,i)=>formula(ts[i].content,ts[i].meta);
 md.renderer.rules.link_open=(ts,i)=>{
   const href=safeLink(ts[i].attrGet('href'));
   return href?'<span class="studyLink" data-a="source" data-v="'+esc(href)+'" role="link" tabindex="0">':'<span>';
 };
 md.renderer.rules.link_close=()=>'</span>';
 md.renderer.rules.table_open=()=>'<div class="dataTable"><table>';
 md.renderer.rules.table_close=()=>'</table></div>';
 const alias={js:'javascript',ts:'typescript',py:'python',sh:'bash',shell:'bash',html:'markup',xml:'markup','c++':'cpp','c#':'csharp',rs:'rust'};
 function codeBlock(tokens,i){
   const t=tokens[i],code=t.content.replace(/\n$/,''),tag=(t.info||'').trim().split(/\s+/)[0].toLowerCase().slice(0,22);
   if(['math','tex','latex'].includes(tag))return formula(code,true);
   const name=alias[tag]||tag,lang=Object.prototype.hasOwnProperty.call(Prism.languages,name)?Prism.languages[name]:null;
   let body=esc(code);
   if(lang&&typeof lang==='object'&&code.length<24000)try{body=Prism.highlight(code,lang,name)}catch(_){}
   return '<section class="snippet"><div><span>'+esc(tag||'代码')+'</span>'+txt('copyCode','复制','','','Copy')+'</div><pre><code>'+body+'</code></pre></section>';
 }
 md.renderer.rules.fence=md.renderer.rules.code_block=codeBlock;
 return md;
})();
const formattedCache=new Map();
function formatAnswer(text,inline=false){
 text=String(text||'');
 const key=(inline?'i':'b')+text;
 if(formattedCache.has(key))return formattedCache.get(key);
 try{
   const html=inline?answerMD.renderInline(text):answerMD.render(text);
   if(html.length<90000){
     if(formattedCache.size>=48)formattedCache.delete(formattedCache.keys().next().value);
     formattedCache.set(key,html);
   }
   return html;
 }catch(_){return esc(text)}
}
document.addEventListener('click',async event=>{
 const button=event.target.closest('[data-a="copyCode"]');
 if(!button)return;
 const text=button.closest('.snippet').querySelector('code').textContent;
 try{if(native)await bridge('copyCode',{text});else await navigator.clipboard.writeText(text);say('代码已复制')}
 catch(_){say('请长按代码，选中后复制')}
});
document.addEventListener('keydown',e=>{if(e.key==='Enter'&&e.target.matches('.studyLink'))e.target.click()});
let offeredTransfer=null,receivingTransfer=false;
async function offerTransfer(){
 if(!native||layer.children.length||receivingTransfer)return;
 const state=await bridge('transferStatus');
 if(state?.ready&&state.change!==offeredTransfer&&!layer.children.length){
   offeredTransfer=state.change;
   sheet('收到微信分享的 PDF','<p>点下方按钮读取本机临时副本。若系统询问，请允许粘贴。成功保存后会清除本次临时副本。</p>'+txt('pastePDF','粘贴导入','','primary','FileInput'));
 }
}
async function pastePDF(){
 if(receivingTransfer)return;
 receivingTransfer=true;
 try{
   const pending=bridge('transferPDF');
   sheet('正在导入 PDF','<div class="loading" role="status"><i></i>正在检查文档…</div>','busy');
   const d=await pending;
   if(!d?.file||!d.pageCount)throw Error('没有读到 PDF，请重新分享');
   const book=insert(d.name.replace(/\.pdf$/i,''),'PDF',await ingest(d),d.file);
   if(!await save(true)){
     db.books=db.books.filter(b=>b!==book);await bridge('remove',{file:d.file});
     throw Error('书库保存失败，临时副本仍可重试');
   }
   await bridge('transferAck').catch(()=>{});
   openBook(book.id);say('PDF 已加入书架');
 }catch(e){
   sheet('导入未完成','<p>'+esc(e.message)+'</p>'+txt('pastePDF','重新粘贴','','primary','FileInput'));
 }finally{receivingTransfer=false}
}
