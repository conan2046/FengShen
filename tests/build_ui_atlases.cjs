// Rebuild from the repository root with Node.js and the sharp package installed.
const fs=require('fs'), path=require('path'), sharp=require('sharp');
const out='assets/image/ui_atlases'; fs.mkdirSync(out,{recursive:true});
const previous={};
for(const name of ['nav','glyphs','icons','skill_gems']){const p=`${out}/${name}.json`;if(fs.existsSync(p))previous[name]=JSON.parse(fs.readFileSync(p,'utf8'));}
// Existing atlas frames are the source when individual runtime PNGs have been removed.
const list=(dir,filter,group,prefix='')=>{
  const names=new Set(fs.existsSync(dir)?fs.readdirSync(dir).filter(filter):[]);
  for(const key of Object.keys(previous[group]?.frames||{}))if(key.startsWith(prefix)){
    const name=key.slice(prefix.length)+'.png';if(filter(name))names.add(name);
  }
  return [...names].sort().map(f=>({path:`${dir}/${f}`,key:path.parse(f).name,previousGroup:group,previousKey:prefix+path.parse(f).name}));
};
// Pack the original peach pavilion onto the same 320×350 canvas as nav_skill.
// Keep the source artwork in hero_home. Column 414 starts the neighbouring scroll.
async function campFrames(){
  const width=320,height=350,side=205;
  const icon=await sharp(`${out}/hero_home.png`)
    .extract({left:9,top:836,width:380,height:392}).resize(side,side,{fit:'contain',background:'#00000000'})
    .ensureAlpha().raw().toBuffer();
  const normal=Buffer.alloc(width*height*4);
  for(let y=0;y<side;y++)icon.copy(normal,((42+y)*width+57)*4,y*side*4,(y+1)*side*4);
  // Match the navigation gold halo. Ignore transparent noise when outlining the silhouette.
  const alpha=Buffer.alloc(width*height);
  for(let i=0;i<alpha.length;i++){
    if(normal[4*i+3]<100)continue;
    const x=i%width,y=Math.floor(i/width);
    for(let dy=-9;dy<=9;dy++){
      const dx=Math.round(Math.sqrt(81-dy*dy)),k=(y+dy)*width+x;
      alpha.fill(255,k-dx,k+dx+1);
    }
  }
  const blur=await sharp(alpha,{raw:{width,height,channels:1}}).blur(11).greyscale().raw().toBuffer();
  const selected=Buffer.from(normal);
  for(let i=0;i<alpha.length;i++){
    const p=i*4,a=normal[p+3]/255;
    const rim=Math.max(alpha[i]*0.88,blur[i]*0.82)/255*(1-a);
    if(!rim)continue;
    const sum=a+rim;
    selected[p]=Math.round((a*normal[p]+rim*255)/sum);
    selected[p+1]=Math.round((a*normal[p+1]+rim*205)/sum);
    selected[p+2]=Math.round((a*normal[p+2]+rim*67)/sum);
    selected[p+3]=Math.round(sum*255);
  }
  return {nav_camp_normal:normal,nav_camp_selected:selected};
}
const groups=[
  {name:'nav',cols:4,files:list('assets/image/fengshen_ui',f=>/^nav_.*_(normal|selected)\.png$/.test(f),'nav')},
  {name:'glyphs',cols:8,files:list('assets/image/combat_power/glyphs',f=>f.endsWith('.png'),'glyphs')},
  {name:'icons',cols:8,files:[...list('assets/image/skill_icons',f=>f.endsWith('.png'),'icons','skill_').map(x=>({...x,key:`skill_${x.key}`})),...list('assets/image/skill_icons',f=>f.endsWith('.png'),'icons','skill_').map(x=>({...x,key:`tree_${x.key}`,round:true})),...list('assets/image/equipment_runes_v1',f=>f.endsWith('.png')&&f!=='shortcut.png','icons','rune_').map(x=>({...x,key:`rune_${x.key}`})),...list('assets/image',f=>/^ui_dikuang_icon_0[1-8]\.png$/.test(f),'icons','frame_').map(x=>({...x,key:`frame_${x.key}`}))]},
  {name:'skill_gems',cols:3,files:list('assets/image',f=>/^Skill_Gen_[1-6]\.png$/.test(f),'skill_gems','gem_').map(x=>({...x,key:`gem_${x.key}`}))}
];
async function build(g){
  const padding=2, entries=[];
  const camp=g.name==='nav'?await campFrames():{};
  const files=g.files.filter(f=>!camp[f.key]).concat(Object.keys(camp).map(key=>({key})));
  for(const x of files){let m,raw;
    if(camp[x.key]){m={width:320,height:350};raw=camp[x.key]}
    else if(fs.existsSync(x.path)){let img=sharp(x.path);m=await img.metadata();raw=await img.ensureAlpha().raw().toBuffer()}
    else {const old=previous[x.previousGroup]?.frames[x.previousKey];if(!old)throw Error(`missing source ${x.path}`);const f=old.frame,s=old.sourceSize,o=old.spriteSourceSize;const cut=await sharp(`${out}/${x.previousGroup}.png`).extract({left:f.x,top:f.y,width:f.w,height:f.h}).ensureAlpha().raw().toBuffer();m={width:s.w,height:s.h};raw=Buffer.alloc(s.w*s.h*4);for(let y=0;y<f.h;y++)cut.copy(raw,((y+o.y)*s.w+o.x)*4,y*f.w*4,(y+1)*f.w*4)}
    let ox=0,oy=0,w=m.width,h=m.height;
    if(g.name==='nav'){let x0=w,y0=h,x1=-1,y1=-1;for(let y=0;y<h;y++)for(let xx=0;xx<w;xx++)if(raw[(y*w+xx)*4+3]){x0=Math.min(x0,xx);x1=Math.max(x1,xx);y0=Math.min(y0,y);y1=Math.max(y1,y)};if(x1>=x0){ox=x0;oy=y0;let rw=x1-x0+1,rh=y1-y0+1,cut=Buffer.alloc(rw*rh*4);for(let y=0;y<rh;y++)raw.copy(cut,y*rw*4,((y+y0)*w+x0)*4,((y+y0)*w+x0+rw)*4);raw=cut;w=rw;h=rh}}
    if(x.round){const radius=w/12;for(let y=0;y<h;y++)for(let xx=0;xx<w;xx++){const cx=xx+.5,cy=y+.5,dx=Math.max(radius-cx,0,cx-(w-radius)),dy=Math.max(radius-cy,0,cy-(h-radius));if(dx&&dy){const cover=Math.max(0,Math.min(1,radius+.5-Math.sqrt(dx*dx+dy*dy)));raw[(y*w+xx)*4+3]=Math.round(raw[(y*w+xx)*4+3]*cover)}}}
    entries.push({...x,w,h,ox,oy,sourceW:m.width,sourceH:m.height,raw})}
  let cw=Math.max(...entries.map(x=>x.w))+padding*2,ch=Math.max(...entries.map(x=>x.h))+padding*2;
  let w=cw*Math.min(g.cols,entries.length),h=ch*Math.ceil(entries.length/g.cols);
  const frames={},pixels=Buffer.alloc(w*h*4);
  entries.forEach((x,i)=>{let left=(i%g.cols)*cw,top=Math.floor(i/g.cols)*ch;frames[x.key]={frame:{x:left+padding,y:top+padding,w:x.w,h:x.h},rotated:false,trimmed:x.w!==x.sourceW||x.h!==x.sourceH,spriteSourceSize:{x:x.ox,y:x.oy,w:x.w,h:x.h},sourceSize:{w:x.sourceW,h:x.sourceH}};for(let y=-padding;y<x.h+padding;y++){let sy=Math.max(0,Math.min(x.h-1,y));for(let xx=-padding;xx<x.w+padding;xx++){let sx=Math.max(0,Math.min(x.w-1,xx));x.raw.copy(pixels,((top+y+padding)*w+left+xx+padding)*4,(sy*x.w+sx)*4,(sy*x.w+sx)*4+4)}}});
  await sharp(pixels,{raw:{width:w,height:h,channels:4}}).png().toFile(`${out}/${g.name}.png`);
  fs.writeFileSync(`${out}/${g.name}.json`,JSON.stringify({frames,meta:{image:`${g.name}.png`,size:{w,h},scale:'1'}},null,2)+'\n');
  for(const x of entries){const f=frames[x.key].frame;const extracted=await sharp(`${out}/${g.name}.png`).extract({left:f.x,top:f.y,width:f.w,height:f.h}).ensureAlpha().raw().toBuffer();if(!x.raw.equals(extracted))throw Error(`pixel mismatch ${x.path}`)}
  console.log(`${g.name}: ${entries.length} frames, ${w}x${h}, png ${Math.round(fs.statSync(`${out}/${g.name}.png`).size/1024)} KiB, RGBA ${(w*h*4/1048576).toFixed(2)} MiB, pixels verified`);
}
(async()=>{for(const g of groups)if(!process.argv.includes('--nav-only')||g.name==='nav')await build(g)})()
  .catch(e=>{console.error(e);process.exitCode=1});
