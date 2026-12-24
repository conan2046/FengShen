// Both frames span the full texture width so GPU repeat wraps inside each row.
const fs=require('fs'),sharp=require('sharp');
const dir='assets/image/ui_atlases', json=dir+'/landscape.json', out=dir+'/landscape.png';
const old=fs.existsSync(json)?JSON.parse(fs.readFileSync(json,'utf8')):null;
const inputs=[{key:'cloud',path:'assets/image/fengshen_ui/cloud_ground.png',width:2048},
  {key:'ocean',path:'assets/image/fengshen_ui/ocean_surface.png',width:2048},
  {key:'mountain',path:'assets/image/fengshen_ui/mountains_panorama_long.png',width:2048,height:579}];
async function main(){
  const compression=require('../Luban/quantize_atlas.cjs');
  const original=old ? compression.source(out) : null;
  const entries=[];
  for(const x of inputs){
    let buf,w,h;
    if(fs.existsSync(x.path)){
      const img=sharp(x.path);const m=await img.metadata();
      const raw=await img.resize(x.width,x.height||m.height,{fit:'fill'}).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      buf=raw.data;w=raw.info.width;h=raw.info.height;
    }else{
      const f=old&&old.frames[x.key].frame;if(!f)throw Error('Missing '+x.path);
      const raw=await sharp(original).extract({left:f.x,top:f.y,width:f.w,height:f.h}).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      buf=raw.data;w=f.w;h=f.h;
    }
    entries.push({...x,buf,w,h});
  }
  const pad=2,width=2048,height=2048,usedHeight=entries.reduce((n,e)=>n+e.h+pad*2,0);
  if(usedHeight>height)throw Error('Landscape atlas exceeds 2048');
  const pixels=Buffer.alloc(width*height*4),frames={};let y=0;
  for(const e of entries){
    const x=0,top=y+pad;frames[e.key]={frame:{x,y:top,w:e.w,h:e.h},rotated:false,trimmed:false,
      spriteSourceSize:{x:0,y:0,w:e.w,h:e.h},sourceSize:{w:e.w,h:e.h}};
    for(let yy=-pad;yy<e.h+pad;yy++){
      const sy=Math.max(0,Math.min(e.h-1,yy));
      e.buf.copy(pixels,(top+yy)*width*4,sy*e.w*4,(sy+1)*e.w*4);
    }
    y+=e.h+pad*2;
  }
  await sharp(pixels,{raw:{width,height,channels:4}}).png().toFile(out+'.tmp');fs.renameSync(out+'.tmp',out);
  fs.writeFileSync(json,JSON.stringify({frames,meta:{image:'landscape.png',size:{w:width,h:height},scale:'1'}},null,2)+'\n');
  for(const e of entries){const f=frames[e.key].frame;const got=await sharp(out).extract({left:f.x,top:f.y,width:f.w,height:f.h}).ensureAlpha().raw().toBuffer();if(!got.equals(e.buf))throw Error('Pixel mismatch '+e.key)}
  compression.quantize(out);
  console.log(JSON.stringify({width,height,frames:entries.map(e=>({name:e.key,w:e.w,h:e.h}))}));
}
main().catch(e=>{console.error(e);process.exitCode=1});
