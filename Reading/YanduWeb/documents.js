/* Text-only extraction. No imported HTML is inserted into the interface. */
const native=!!(window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.reader);
const pending=new Map();let requestNo=Math.floor(Math.random()*1000000000);
function bridge(action,payload={}){
 if(!native)return Promise.reject(Error('该功能需要 iOS 版本'));
 return new Promise((ok,fail)=>{
   const id=++requestNo;
   pending.set(id,{ok,fail});
   window.webkit.messageHandlers.reader.postMessage({id,action,payload});
 });
}
window.receiveNative=function(packet){
 const req=pending.get(packet.id);if(!req)return;
 pending.delete(packet.id);
 if(packet.error)req.fail(Error(packet.error));else req.ok(packet.data);
};
function decode(b64){
 const str=atob(b64),bytes=new Uint8Array(str.length);
 for(let i=0;i<str.length;i++)bytes[i]=str.charCodeAt(i);
 return bytes;
}
const textNodes=(el,name)=>Array.from(el.getElementsByTagNameNS('*',name));
const xml=s=>{
 if(!s||s.length>25000000||/<!ENTITY/i.test(s))throw Error('文档过大或包含不支持的引用');
 const parsed=new DOMParser().parseFromString(s,'application/xml');
 if(parsed.querySelector('parsererror'))throw Error('文件中的 XML 数据无效');
 return parsed;
};
function sections(lines,heading='正文'){
 let units=[],current=[],size=0,title=heading;
 function add(){if(current.length)units.push({title,lines:current});current=[];size=0}
 for(let raw of lines){
   let line=raw.trim();if(!line)continue;
   if(/^#{1,3}\s+/.test(line)){add();title=line.replace(/^#+\s+/,'');continue}
   if(size>4500){add();title=heading+' · '+(units.length+1)}
   while(line.length>5000){current.push(line.slice(0,5000));line=line.slice(5000);add();title=heading+' · '+(units.length+1)}
   if(line){current.push(line);size+=line.length}
 }
 add();return units;
}
function resolvePart(file,ref){
 const dir=file.split('/').slice(0,-1);
 if(ref[0]==='/')dir.length=0;
 for(const bit of decodeURIComponent(ref.split('#')[0]).split('/')){
   if(bit==='..')dir.pop();else if(bit&&bit!=='.')dir.push(bit);
 }
 return dir.join('/');
}
async function bookText(kind,buffer){
 if(['txt','md','csv','tsv'].includes(kind)){
   let text;
   try{text=new TextDecoder('utf-8',{fatal:true}).decode(buffer)}
   catch(_){text=new TextDecoder('gb18030').decode(buffer)}
   return sections(text.split(/\r\n?|\n/));
 }
 if(kind==='pdf')throw Error('请在 iOS 应用中通过系统 PDF 引擎导入');
 if(!['docx','pptx','xlsx','epub'].includes(kind))throw Error('请选择 PDF、DOCX、XLSX、PPTX、EPUB、TXT、MD 或 CSV 文件');
 const zip=await JSZip.loadAsync(buffer);
 const paths=Object.keys(zip.files);let total=0;
 for(const p of paths){total+=Number(zip.files[p]._data?.uncompressedSize||0)}
 if(paths.length>9000||total>180000000)throw Error('文档解压后过大，请先拆分');
 const read=async path=>{const f=zip.file(path);if(!f)throw Error('缺少文件内容：'+path);return f.async('string')};
 const part=async path=>xml(await read(path));
 const paragraphs=doc=>textNodes(doc,'p').map(p=>textNodes(p,'t').map(t=>t.textContent).join('').trim()).filter(Boolean);
 const units=[];
 if(kind==='docx'){
   const doc=await part('word/document.xml');
   return sections(textNodes(doc,'p').map(node=>{
     const style=textNodes(node,'pStyle')[0]?.getAttribute('w:val')||'';
     const line=textNodes(node,'t').map(t=>t.textContent).join('').trim();
     return (/^(Heading[123]|标题[123])$/i.test(style)&&line?'## ':'')+line;
   }));
 }
 if(kind==='pptx'||kind==='xlsx'){
   const ppt=kind==='pptx',file=ppt?'ppt/presentation.xml':'xl/workbook.xml';
   const rels=await part(file.replace(/(.*\/)(.*)/,'$1_rels/$2.rels'));
   const targets=new Map(textNodes(rels,'Relationship').filter(r=>r.getAttribute('TargetMode')!=='External').map(r=>[r.getAttribute('Id'),resolvePart(file,r.getAttribute('Target'))]));
   const strings=!ppt&&zip.file('xl/sharedStrings.xml')?textNodes(await part('xl/sharedStrings.xml'),'si').map(el=>el.textContent):[];
   for(const entry of textNodes(await part(file),ppt?'sldId':'sheet')){
     const path=targets.get(entry.getAttribute('r:id'));if(!path)continue;
     const doc=await part(path);
     if(ppt){
       const lines=paragraphs(doc);
       units.push({title:'第 '+(units.length+1)+' 张幻灯片',lines:lines.length?lines:['本页无可选文字，可查看原件。']});
     }else{
       const lines=[];
       for(const row of textNodes(doc,'row')){
         const cells=textNodes(row,'c').map(c=>{
           const type=c.getAttribute('t'),v=textNodes(c,'v')[0]?.textContent;
           const raw=type==='s'?strings[+v]:type==='inlineStr'?textNodes(c,'t').map(t=>t.textContent).join(''):v||textNodes(c,'f')[0]?.textContent;
           return raw?c.getAttribute('r')+'  '+raw:'';
         }).filter(Boolean);
         if(cells.length)lines.push(cells.join('    ·    '));
       }
       units.push(...sections(lines,entry.getAttribute('name')||'工作表'));
     }
   }
 }else{
   const container=await part('META-INF/container.xml'),opf=textNodes(container,'rootfile')[0].getAttribute('full-path');
   const doc=await part(opf),manifest=new Map(textNodes(doc,'item').map(e=>[e.id,resolvePart(opf,e.getAttribute('href'))]));
   for(const entry of textNodes(doc,'itemref')){
     const path=manifest.get(entry.getAttribute('idref'));if(!path||!zip.file(path))continue;
     const ch=await part(path),heading=ch.querySelector('h1,h2,h3,title')?.textContent?.trim();
     const lines=Array.from(ch.querySelectorAll('p,li,h1,h2,h3,h4,blockquote')).filter(e=>!e.querySelector('p,li')).map(el=>el.textContent.trim()).filter(Boolean);
     if(lines.length)units.push(...sections(lines,heading||'第 '+(units.length+1)+' 节'));
   }
 }
 return units;
}
async function ingest(file){
 const name=file.name,kind=name.split('.').pop().toLowerCase();
 if(kind==='pdf'&&file.file&&Number.isInteger(file.pageCount)&&file.pageCount>0&&file.pageCount<=3000)return pdfUnits(file.pageCount);
 if(file.size>32000000)throw Error('请导入小于 32 MB 的文档');
 if(file.units)return file.units;
 const units=await bookText(kind,file.base64?decode(file.base64):new Uint8Array(await file.arrayBuffer()));
 if(!units.length)throw Error('未找到可阅读文字，试试其他文件');
 return units;
}
