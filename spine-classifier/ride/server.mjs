import http from 'node:http';
import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawn} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {validShadow} from './shadow.mjs';

const home = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(home, '../..');
const draft = path.join(root, '.local/ride-calibration/站点.json');
const files = new Map([
  ['/', path.join(home,'index.html')],
  ['/app.js',path.join(home,'app.js')],
  ['/shadow.mjs',path.join(home,'shadow.mjs')],
  ['/landscape.png',path.join(root,'assets/image/ui_atlases/landscape.png')],
  ['/landscape.json',path.join(root,'assets/image/ui_atlases/landscape.json')],
  ['/style.css',path.join(home,'style.css')],
  ['/spine.js',path.resolve(home,'../node_modules/@esotericsoftware/spine-webgl/dist/iife/spine-webgl.min.js')]
]);
for (const ext of ['atlas','json','png']) {
  files.set('/hero.'+ext,path.join(root,'assets/sprites/012_12/hero_2101.'+ext));
}
const mime = {'.js':'text/javascript','.mjs':'text/javascript','.html':'text/html','.css':'text/css','.png':'image/png',
  '.json':'application/json','.atlas':'text/plain'};

// 初值以 1080 设计坐标计。11 号从原 200×72 容器扣除 contain 留白。
const points = [[170,37],[65,48],[115,65],[110,49],[131,60],[97,49],[88,51],[128,80],[75,67],[71,42],
  [117.5,33.4],[158,40],[155,58],[199,73],[89,163],[74,36],[68,71],[80,66],[110,71],[55,62]];
const rides = await Promise.all(points.map(async ([x,y],i)=>{
  const id=i+1, name='R_'+id+'_qczd', stem=id===11?'flying_sword':name;
  const src='image/ride/'+stem+'.sprite.json';
  const atlas=JSON.parse(await fs.readFile(path.join(root,'assets',src),'utf8'));
  const frames=atlas.animations[0].frames.map(key=>atlas.frames[key]);
  const {w,h}=frames[0].frame;
  const url='/ride/'+id+'.png';
  files.set(url,path.join(root,'assets/image/ride',stem+'.png'));
  return {id,name,src,x,y,url,frames,width:id===11?200:w*1.5,height:id===11?200*h/w:h*1.5};
}));
function validate(data) {
  if(data?.version!==1 || !Array.isArray(data.items) || data.items.length!==rides.length) return false;
  return data.items.every((v,i)=>v?.id===rides[i].id && typeof v.checked==='boolean' &&
    (v.shadow===undefined || validShadow(v.shadow)) &&
    [v.x,v.y].every(n=>Number.isFinite(n) && Math.abs(n)<=500));
}
async function readDraft(){
  try {
    const data=JSON.parse(await fs.readFile(draft,'utf8'));
    if (!validate(data)) throw Error('站点文件格式异常，已停止写入');
    return data;
  } catch(e) {
    if(e.code!=='ENOENT') throw e;
    return {version:1,revision:null,items:rides.map(({id,x,y})=>({id,x,y,checked:false}))};
  }
}
function send(res,status,data) {
  res.writeHead(status,{'Content-Type':'application/json; charset=utf-8'});
  res.end(JSON.stringify(data));
}
let saving=false;
async function save(req,res){
  if(req.headers.origin!=='http://'+req.headers.host) return send(res,403,{error:'来源不匹配'});
  let body='';
  for await(const chunk of req){
    body+=chunk;
    if(body.length>16000) return send(res,413,{error:'文件过大'});
  }
  const data=JSON.parse(body);
  if(!validate(data)) return send(res,400,{error:'站点数据无效'});
  if(saving) return send(res,409,{error:'其他页面正在保存'});
  saving=true;
  try {
    const previous=await readDraft();
    if(previous.revision!==data.revision) return send(res,409,{error:'其他页面已修改，请先导出备份再刷新'});
    const revision=randomUUID();
    const items=rides.map(({id,src,width,height},i)=>{
      const {x,y,checked}=data.items[i];
      const shadow=data.items[i].shadow??previous.items[i].shadow;
      return {id,src,width,height,x,y,checked,shadow};
    });
    await fs.mkdir(path.dirname(draft),{recursive:true});
    await fs.writeFile(draft+'.tmp',JSON.stringify({version:1,designWidth:1080,revision,items},null,2)+'\n','utf8');
    await fs.rename(draft+'.tmp',draft);
    send(res,200,{revision});
  } finally {saving=false;}
}
const server=http.createServer(async(req,res)=>{
  res.setHeader('Cache-Control','no-store');
  try {
    if(req.headers.host!=='127.0.0.1:'+server.address().port) return send(res,403,{error:'仅本机访问'});
    if(req.method==='PUT' && req.url==='/draft') return await save(req,res);
    if(req.method!=='GET') return send(res,405,{error:'请求无效'});
    if(req.url==='/catalog') return send(res,200,{rides,...await readDraft()});
    const file=files.get(req.url);
    if(!file) return send(res,404,{error:'未找到'});
    const data=await fs.readFile(file);
    res.writeHead(200,{'Content-Type':mime[path.extname(file)]});
    res.end(data);
  } catch(e){send(res,500,{error:e.message});}
});
const port=6174;
const url='http://127.0.0.1:'+port+'/';
const open=()=>spawn('explorer.exe',[url],{stdio:'ignore',detached:true}).unref();
server.on('error',async e=>{
  if(e.code==='EADDRINUSE' && process.argv.includes('--open')){
    const other=await fetch(url+'catalog').then(r=>r.json()).catch(()=>null);
    if(other?.rides?.[10]?.src===rides[10].src) return open();
  }
  console.error(e.message);
  process.exitCode=1;
});
server.listen(port,'127.0.0.1',()=>{
  console.log('坐骑站点核对  '+url+'\n自动保存到 '+draft+'\n核对期间请保留此窗口，结束后可关闭。');
  if(process.argv.includes('--open')) open();
});
