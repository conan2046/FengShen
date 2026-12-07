// Each 256px portrait has a 2px extruded border; 45 portraits fit in 2048².
const fs=require('fs'),sharp=require('sharp');
const root='assets/image/monster_atlas_spine',out='assets/image/ui_atlases';
async function build(group){
  const png=`${out}/monster_${group}.png`,json=`${out}/monster_${group}.json`;
  const old=fs.existsSync(json)?JSON.parse(fs.readFileSync(json,'utf8')):null;
  const folder=`${root}/${group}`,names=new Set(fs.existsSync(folder)?fs.readdirSync(folder).filter(n=>/^\d{3}\.png$/.test(n)):[]);
  if(old)for(const key of Object.keys(old.frames))names.add(key+'.png');
  const entries=[];
  for(const n of [...names].sort()){
    let raw;
    if(fs.existsSync(`${folder}/${n}`)) raw=await sharp(`${folder}/${n}`).ensureAlpha().raw().toBuffer({resolveWithObject:true});
    else {const f=old.frames[n.slice(0,-4)].frame;raw=await sharp(png).extract({left:f.x,top:f.y,width:f.w,height:f.h}).ensureAlpha().raw().toBuffer({resolveWithObject:true})}
    if(raw.info.width!==256||raw.info.height!==256)throw Error('Unexpected portrait size: '+n);
    entries.push({name:n.slice(0,-4),data:raw.data});
  }
  if(entries.length>49||entries.length===0)throw Error('Portrait count out of range '+entries.length);
  const pixels=Buffer.alloc(2048*2048*4),frames={};
  entries.forEach((e,i)=>{
    const x=(i%7)*260+2,y=Math.floor(i/7)*260+2;
    frames[e.name]={frame:{x,y,w:256,h:256},rotated:false,trimmed:false,
      spriteSourceSize:{x:0,y:0,w:256,h:256},sourceSize:{w:256,h:256}};
    for(let yy=-2;yy<258;yy++)for(let xx=-2;xx<258;xx++){
      let sy=Math.max(0,Math.min(255,yy)),sx=Math.max(0,Math.min(255,xx));
      e.data.copy(pixels,((y+yy)*2048+x+xx)*4,(sy*256+sx)*4,(sy*256+sx)*4+4);
    }
  });
  await sharp(pixels,{raw:{width:2048,height:2048,channels:4}}).png().toFile(png+'.tmp');fs.renameSync(png+'.tmp',png);
  fs.writeFileSync(json,JSON.stringify({frames,meta:{image:`monster_${group}.png`,size:{w:2048,h:2048},scale:'1'}},null,2)+'\n');
  for(const e of entries){const f=frames[e.name].frame;const got=await sharp(png).extract({left:f.x,top:f.y,width:256,height:256}).ensureAlpha().raw().toBuffer();if(!got.equals(e.data))throw Error('Pixel mismatch '+e.name)}
  console.log(group+': '+entries.length+' frames 2048x2048');
}
(async()=>{await build('display');await build('icon')})().catch(e=>{console.error(e);process.exitCode=1});
