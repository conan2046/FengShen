// Rebuild the common UI atlas. After loose files are removed, existing atlas frames
// remain the lossless source for the next rebuild.
const fs=require('fs'),path=require('path'),sharp=require('sharp');
const dir='assets/image/ui_atlases', json=dir+'/common.json', png=dir+'/common.png';
const previous=fs.existsSync(json)?JSON.parse(fs.readFileSync(json,'utf8')):null;
const excluded=new Set(['Tabs_Icon_Arena.png','Tabs_Icon_Evolution.png','Tabs_Icon_Gem.png']);
const backgrounds=new Set(['approved_background.png','cloud_ground.png','ocean_surface.png','nav_backdrop_fade.png','mountains_panorama_long.png']);
const inputs=new Set();
function add(folder,filter){
  const dir='assets/'+folder;
  if(!fs.existsSync(dir)) return;
  for(const n of fs.readdirSync(dir).filter(n=>n.endsWith('.png')&&filter(n))) inputs.add(folder+'/'+n);
}
add('image',n=>!excluded.has(n));
add('image/pet-ui-icons',()=>true);
add('image/pets-20261103',()=>true);
add('image/fengshen_ui',n=>!backgrounds.has(n));
add('image/equipment_defaults',n=>n.includes('_Helmet_')||n.includes('_Belt_'));
add('image/equipment_detail',()=>true);
add('image/equipment_page',n=>!['shortcut_gem_v2.png','05_Icon_General_Close_Default_003.png',
  '05_Icon_General_RedEquipmentSlot_Default_002.png','06_Icon_Item_EmptySocket_Default_004.png'].includes(n));
add('image/equipment_runes_v1',n=>n==='shortcut.png');
inputs.add('image/skill_tree/skill_point.png');
if(previous) for(const k of Object.keys(previous.frames)) inputs.add(k.replaceAll('__','/')+'.png');
const key=p=>p.slice(0,-4).replaceAll('/','__');
async function main(){
  const entries=[];
  for(const p of inputs){
    let data,w,h;
    if(fs.existsSync('assets/'+p)){
      const res=await sharp('assets/'+p).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      data=res.data; w=res.info.width; h=res.info.height;
    } else {
      const old=previous&&previous.frames[key(p)]; if(!old) throw Error('Missing source '+p);
      const f=old.frame,res=await sharp(png).extract({left:f.x,top:f.y,width:f.w,height:f.h}).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      data=res.data;w=f.w;h=f.h;
    }
    entries.push({p,k:key(p),data,w,h});
  }
  // Height-sorted shelves, with edge extrusion to avoid filtering neighbours.
  entries.sort((a,b)=>b.h-a.h||b.w-a.w||a.p.localeCompare(b.p));
  const padding=2,limit=2048;let x=0,y=0,row=0;
  for(const e of entries){
    if(e.w+padding*2>limit) throw Error('Oversized '+e.p);
    if(x+e.w+padding*2>limit){y+=row; x=0;row=0}
    e.x=x+padding;e.y=y+padding;x+=e.w+padding*2;row=Math.max(row,e.h+padding*2);
  }
  const h=y+row;if(h>limit) throw Error('Common atlas exceeds 2048: '+h);
  const pixels=Buffer.alloc(limit*h*4),frames={};
  for(const e of entries){
    frames[e.k]={frame:{x:e.x,y:e.y,w:e.w,h:e.h},rotated:false,trimmed:false,spriteSourceSize:{x:0,y:0,w:e.w,h:e.h},sourceSize:{w:e.w,h:e.h}};
    for(let yy=-padding;yy<e.h+padding;yy++)for(let xx=-padding;xx<e.w+padding;xx++){
      let sy=Math.max(0,Math.min(e.h-1,yy)),sx=Math.max(0,Math.min(e.w-1,xx));
      e.data.copy(pixels,((e.y+yy)*limit+e.x+xx)*4,(sy*e.w+sx)*4,(sy*e.w+sx)*4+4);
    }
  }
  await sharp(pixels,{raw:{width:limit,height:h,channels:4}}).png().toFile(png+'.tmp');
  fs.renameSync(png+'.tmp',png);
  fs.writeFileSync(json,JSON.stringify({frames,meta:{image:'common.png',size:{w:limit,h},scale:'1'}},null,2)+'\n');
  for(const e of entries){const got=await sharp(png).extract({left:e.x,top:e.y,width:e.w,height:e.h}).ensureAlpha().raw().toBuffer();if(!got.equals(e.data))throw Error('Pixel mismatch '+e.p)}
  const hp=frames[key('image/HPBars_Frame_Dark_160.png')].frame;
  const sf=(x,w)=>({frame:{x:hp.x+x,y:hp.y,w,h:26},rotated:false,trimmed:false,spriteSourceSize:{x:0,y:0,w,h:26},sourceSize:{w,h:26}});
  fs.writeFileSync('assets/image/hp_frame_slices.json',JSON.stringify({frames:{left:sf(0,13),center:sf(13,134),right:sf(147,13)},meta:{image:'ui_atlases/common.png',size:{w:limit,h},scale:'1'}},null,2)+'\n');
  console.log(JSON.stringify({frames:entries.length,width:limit,height:h,bytes:fs.statSync(png).size}));
}
main().catch(e=>{console.error(e);process.exitCode=1});
