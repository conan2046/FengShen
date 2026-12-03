import http from 'node:http';
import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const home=path.dirname(fileURLToPath(import.meta.url));
const assets=path.resolve(home,'../assets/sprites');
const player=path.join(home,'node_modules/@esotericsoftware/spine-player/dist');
const saved=path.join(home,'classifications.json');
const allowed=new Set(['unclassified','ally','normal','elite','boss']);
const mime={'.html':'text/html; charset=utf-8','.css':'text/css; charset=utf-8','.js':'text/javascript; charset=utf-8','.mjs':'text/javascript; charset=utf-8','.json':'application/json; charset=utf-8','.atlas':'text/plain; charset=utf-8','.png':'image/png'};
const report=JSON.parse(await fs.readFile(path.join(assets,'conversion_report.json'),'utf8'));
const records=[];
for(const entry of report.records){
  const stem=path.basename(entry.source,'.skel');
  const file=path.join(assets,entry.folder,stem+'.json');
  const data=JSON.parse(await fs.readFile(file,'utf8'));
  const pieces=(data.skeleton?.audio||'').split(/[\\/]/).filter(s=>s && !/^sp_/i.test(s));
  const candidate=pieces.at(-1)||'';
  const name=/[\u4e00-\u9fff]/.test(candidate)?candidate:'';
  records.push({id:entry.folder,stem,name,animations:entry.animations||Object.keys(data.animations||{}),url:`/assets/${entry.folder}/${encodeURIComponent(stem)}`});
}
const ids=new Set(records.map(r=>r.id));
async function readSaved(){try{return JSON.parse(await fs.readFile(saved,'utf8'));}catch(e){if(e.code==='ENOENT')return {version:1,items:{}};throw e;}}
function send(res,status,data){res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store','X-Content-Type-Options':'nosniff'});res.end(JSON.stringify(data));}
async function serve(res,root,relative){
 const file=path.resolve(root,relative); if(file!==root&&!file.startsWith(root+path.sep))return send(res,403,{error:'路径无效'});
 const data=await fs.readFile(file);res.writeHead(200,{'Content-Type':mime[path.extname(file).toLowerCase()]||'application/octet-stream','X-Content-Type-Options':'nosniff'});res.end(data);
}
const server=http.createServer(async(req,res)=>{
 try{
  const url=new URL(req.url,'http://localhost');
  if(req.method==='GET'&&url.pathname==='/api/catalog')return send(res,200,{records,...await readSaved()});
  if(req.method==='PUT'&&url.pathname==='/api/classifications'){
   if(req.headers.origin && new URL(req.headers.origin).host!==req.headers.host)return send(res,403,{error:'来源不匹配'});
   let text='';for await(const chunk of req){text+=chunk;if(text.length>50000)return send(res,413,{error:'内容过大'});}
   const data=JSON.parse(text);if(!data.items||typeof data.items!=='object'||Array.isArray(data.items))return send(res,400,{error:'分类数据无效'});
   for(const [id,value] of Object.entries(data.items))if(!ids.has(id)||!allowed.has(value))return send(res,400,{error:'存在无效的分类或素材'});
   const result={version:1,updatedAt:new Date().toISOString(),items:data.items};
   const tmp=saved+'.tmp';await fs.writeFile(tmp,JSON.stringify(result,null,2)+'\n','utf8');await fs.rename(tmp,saved);return send(res,200,{ok:true,updatedAt:result.updatedAt});
  }
  if(req.method!=='GET')return send(res,405,{error:'不支持的请求'});
  if(url.pathname.startsWith('/assets/'))return await serve(res,assets,decodeURIComponent(url.pathname.slice(8)));
  if(url.pathname.startsWith('/player/'))return await serve(res,player,decodeURIComponent(url.pathname.slice(8)));
  const name=url.pathname==='/'?'index.html':decodeURIComponent(url.pathname.slice(1));
  if(!['index.html','app.js','style.css'].includes(name))return send(res,404,{error:'未找到'});
  return await serve(res,home,name);
 }catch(e){send(res,e.code==='ENOENT'?404:500,{error:e.code==='ENOENT'?'文件不存在':String(e.message)});}
});
server.listen(Number(process.env.SPINE_CLASSIFIER_PORT||6173),'127.0.0.1',()=>console.log(`Spine 分类工具: http://127.0.0.1:${server.address().port}`));
