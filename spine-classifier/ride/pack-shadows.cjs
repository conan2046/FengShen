// node pack-shadows.cjs <导出的站点.json>，需 @napi-rs/canvas。标准输出为 Lua 站点表。
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {createCanvas,loadImage}=require('@napi-rs/canvas');
const root=path.resolve(__dirname,'../..');
const dir=path.join(root,'assets/image/ride');
const read=file=>JSON.parse(fs.readFileSync(file,'utf8'));

async function pack(){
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
    const atlas=read(path.join(dir,stem+'.sprite.json'));
    const frames=atlas.animations[0].frames.map(k=>atlas.frames[k]);
    assert(frames.length===8 && frames.every(f=>f.duration===frames[0].duration));
    const image=await loadImage(path.join(dir,stem+'.png'));
    // 720 宽输出，四周各留 7px 给柔化边缘；各帧单独模糊，避免邻帧串色。
    const w=Math.round(s.width*2/3),h=Math.round(s.height*2/3),cw=w+14,ch=h+14;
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
    pending.push([path.join(dir,'shadow_'+id+'.png'),sheet.toBuffer('image/png')]);
    rows.push('    ['+id+']={x='+x+',y='+y+',w='+width+',h='+height+',fps='+atlas.animations[0].fps+
      ',dx='+s.x+',dy='+s.y+',opacity='+(s.mode==='none'?0:s.opacity/100)+',maskW='+cw+',maskH='+ch+'},');
  }
  for(const [file,bytes] of pending) fs.writeFileSync(file,bytes);
  console.log([...rows,'}'].join('\n'));
}
pack().catch(e=>{console.error(e);process.exitCode=1});
