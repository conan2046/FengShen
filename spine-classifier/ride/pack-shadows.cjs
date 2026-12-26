// node pack-shadows.cjs <导出的站点.json>，需 pngjs 和 @napi-rs/canvas。标准输出为 Lua 站点表。
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {createCanvas,loadImage}=require('@napi-rs/canvas');
const root=path.resolve(__dirname,'../..');
const dir=path.join(root,'assets/image/ride');
const read=file=>JSON.parse(fs.readFileSync(file,'utf8'));

const {PNG}=require('pngjs');
const loadPNG=file=>PNG.sync.read(fs.readFileSync(path.join(dir,file+'.png')));

async function shadows(stem,s,frames,w,h,cw,ch){
  const image=await loadImage(path.join(dir,stem+'.png'));
  const sheet=createCanvas(cw*8,ch*2),out=sheet.getContext('2d');
  for(const [j,{frame:f}] of frames.entries()){
    const mask=createCanvas(cw,ch),g=mask.getContext('2d');
    g.fillStyle='#123757';
    if(s.mode==='oval'){
      g.beginPath();g.ellipse(cw/2,ch/2,w/2,h/2,0,0,Math.PI*2);g.fill();
    }else{
      g.drawImage(image,f.x,f.y,f.w,f.h,7,7,w,h);
      g.globalCompositeOperation='source-in';g.fillRect(0,0,cw,ch);
    }
    for(let row=0;row<2;row++){
      out.save();
      out.beginPath();out.rect(j*cw,row*ch,cw,ch);out.clip();
      const sigma=((s.mode==='oval'?2.4:.8)+2.2*row)*2/3;
      out.filter='blur('+sigma+'px)';
      out.drawImage(mask,j*cw,row*ch);
      out.restore();
    }
  }
  return PNG.sync.read(sheet.toBuffer('image/png'));
}

async function pack(){
  // --merge 仅用于首次从独立高清帧和投影迁移。以后直接更新合图底部的投影区。
  const merge=process.argv.includes('--merge');
  const dest=process.argv[3] && process.argv[3]!=='--merge'?path.resolve(process.argv[3]):dir;
  fs.mkdirSync(dest,{recursive:true});
  const {validShadow}=await import('./shadow.mjs');
  const {items,designWidth,version}=read(process.argv[2]);
  assert(version===1 && designWidth===1080 && items.length===20);
  const rows=['-- 站点与投影均为 1080 宽设计像素。由 spine-classifier/ride/pack-shadows.cjs 导出。','return {'];
  const pending=[];
  for(const [i,r] of items.entries()){
    const {id,x,y,width,height,shadow:s}=r;
    const stem=id===11?'flying_sword':'R_'+id+'_qczd';
    assert(id===i+1 && r.src==='image/ride/'+stem+'.sprite.json' && validShadow(s));
    assert([width,height,x,y].every(Number.isFinite));
    const source=merge && id!==11?'display_'+id:stem;
    const atlas=read(path.join(dir,source+'.sprite.json'));
    const frames=atlas.animations[0].frames.map(k=>atlas.frames[k]);
    assert(frames.length===8 && frames.every(f=>f.duration===frames[0].duration));
    const body=loadPNG(source);
    const bw=Math.max(...frames.map(f=>f.frame.x+f.frame.w));
    const bh=Math.max(...frames.map(f=>f.frame.y+f.frame.h));
    const w=Math.round(s.width*2/3),h=Math.round(s.height*2/3),cw=w+14,ch=h+14;
    const output=new PNG({width:Math.max(bw,cw*4),height:bh+ch*4});
    PNG.bitblt(body,output,0,0,bw,bh,0,0);
    const prev=atlas.meta.ride;
    // 每档投影 4 列 × 2 行。坐标和透明度只影响绘制，不需要重新栅格化。
    const mask={mode:s.mode,w:cw,h:ch};
    if(!merge && prev && Object.keys(mask).every(k=>prev.mask[k]===mask[k])){
      PNG.bitblt(body,output,0,bh,cw*4,ch*4,0,bh);
    }else{
      const sheet=merge?loadPNG('shadow_'+id):await shadows(source,s,frames,w,h,cw,ch);
      assert(sheet.width===8*cw && sheet.height===2*ch);
      for(let row=0;row<4;row++){
        PNG.bitblt(sheet,output,(row%2)*4*cw,(row>>1)*ch,4*cw,ch,0,bh+row*ch);
      }
    }
    atlas.meta.image=stem+'.png';
    atlas.meta.size={w:output.width,h:output.height};
    atlas.meta.ride={width,height,mask};
    pending.push([path.join(dest,stem+'.png'),PNG.sync.write(output)],
      [path.join(dest,stem+'.sprite.json'),JSON.stringify(atlas,null,2)+'\n']);
    rows.push('    ['+id+']={x='+x+',y='+y+',w='+width+',h='+height+',fps='+atlas.animations[0].fps+
      ',dx='+s.x+',dy='+s.y+',opacity='+(s.mode==='none'?0:s.opacity/100)+',maskW='+cw+',maskH='+ch+'},');
  }
  for(const [file,bytes] of pending) fs.writeFileSync(file,bytes);
  console.log([...rows,'}'].join('\n'));
}
pack().catch(e=>{console.error(e);process.exitCode=1});
