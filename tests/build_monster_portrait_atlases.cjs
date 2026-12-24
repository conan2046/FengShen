// 45 个透明头像与一张共用底图。portrait_* 只存裁切和偏移，不重复存像素。
// 原图不在项目时从现有图集回读。迁移时可显式传入提取的底图路径。
const fs=require('fs'),sharp=require('sharp');
const root='assets/image/monster_atlas_spine',out='assets/image/ui_atlases/monster_icon';
const old=JSON.parse(fs.readFileSync(out+'.json','utf8'));
const keys=Object.keys(old.frames).filter(k=>/^\d{3}$/.test(k));
const src=root+'/icon';
if(fs.existsSync(src))for(const file of fs.readdirSync(src)){
  if(/^\d{3}\.png$/.test(file)&&!keys.includes(file.slice(0,3)))keys.push(file.slice(0,3));
}
// 由各编号原 display 与 icon 的轮廓对齐得到，依次为等比缩放和相对中心的偏移。
const placement={
  '001':[0.96631,-0.21,-4.21],
  '002':[0.96631,0.45,-4.21],
  '003':[0.96681,-0.05,-4.26],
  '004':[0.96681,0.45,-4.26],
  '005':[1.02255,0,-4.26],
  '006':[0.96631,0.45,-4.21],
  '007':[0.96881,0,-4.21],
  '008':[0.96631,0.19,-4.21],
  '009':[0.96631,0,-4.21],
  '010':[0.984,-0.26,-4.26],
  '011':[0.96631,0.19,-4.21],
  '012':[0.96631,-0.05,-4.21],
  '013':[0.96631,-0.26,-4.26],
  '014':[1.02655,0,15.49],
  '015':[0.96631,0.21,-4.21],
  '016':[0.96631,0,-4.21],
  '017':[0.96631,0,-4.21],
  '018':[1.02605,-0.05,-1.49],
  '019':[0.96631,0,-4.21],
  '020':[0.96631,-0.31,-4.21],
  '021':[0.96581,-0.05,-4.26],
  '022':[0.9935,0.05,-4.21],
  '023':[0.96681,0.45,-4.26],
  '024':[0.96431,-0.26,-4.26],
  '025':[0.96731,-0.26,-4.26],
  '026':[0.96681,0,-4.26],
  '027':[1.02655,0,-3.74],
  '028':[0.96581,-0.26,-4.26],
  '029':[0.96631,0.45,-4.21],
  '030':[0.96781,0.21,-4.21],
  '031':[0.96881,0.21,-4.21],
  '032':[0.96731,0.49,-4.26],
  '033':[0.96681,0.21,-4.26],
  '034':[0.96681,0.49,-4.26],
  '035':[0.96481,0,-4.26],
  '037':[0.96681,-0.26,-4.26],
  '038':[0.96731,0,-4.26],
  '039':[0.96681,0,-4.26],
  '040':[1.0035,0,-4.26],
  '041':[0.96531,0.19,-4.23],
  '042':[1.02755,0,21.79],
  '043':[0.96681,0.45,-4.26],
  '044':[0.96681,0.23,-4.21],
  '045':[0.96731,-0.05,-4.26],
  '046':[0.96581,0.49,-4.26]
};
async function build(){
  const frames={},pixels=Buffer.alloc(2048*2048*4),inputs=new Map();
  const names=[...keys.sort(),'backdrop'];
  if(names.length>49||!keys.length)throw Error('Unexpected atlas count');
  const compression=require('../Luban/quantize_atlas.cjs');
  const source=await sharp(compression.source(out+'.png')).ensureAlpha().raw().toBuffer();
  for(const [index,key] of names.entries()){
    const file=key==='backdrop'?(process.argv[2]||root+'/backdrop.png'):src+'/'+key+'.png';
    const input=Buffer.alloc(256*256*4);
    if(fs.existsSync(file)){
      const {data,info}=await sharp(file).ensureAlpha().raw().toBuffer({resolveWithObject:true});
      if(info.width!==256||info.height!==256)throw Error('Bad size: '+file);
      data.copy(input);
    }else{
      if(key==='backdrop'&&process.argv[2])throw Error('Missing backdrop: '+file);
      const {x,y,w,h}=old.frames[key].frame;
      if(w!==256||h!==256)throw Error('Bad frame: '+key);
      for(let row=0;row<256;row++){
        const start=4*((y+row)*old.meta.size.w+x);
        source.copy(input,row*1024,start,start+1024);
      }
    }
    inputs.set(key,input);
    const x=index%7*260+2,y=Math.floor(index/7)*260+2;
    frames[key]={frame:{x,y,w:256,h:256},rotated:false,trimmed:false,
      spriteSourceSize:{x:0,y:0,w:256,h:256},sourceSize:{w:256,h:256}};
    let left=256,right=0,top=256,bottom=0;
    for(let j=-2;j<258;j++)for(let i=-2;i<258;i++){
      const p=4*(256*Math.max(0,Math.min(255,j))+Math.max(0,Math.min(255,i)));
      pixels.writeUInt32LE(input.readUInt32LE(p),4*((y+j)*2048+x+i));
      if(input[p+3]){left=Math.min(left,i);right=Math.max(right,i);top=Math.min(top,j);bottom=Math.max(bottom,j)}
    }
    if(key==='backdrop')continue;
    if(left>right)throw Error('Empty portrait: '+key);
    const [scale,dx,dy]=placement[key]||[1,0,0],side=256/scale;
    const w=right-left+1,h=bottom-top+1;
    const ox=left+(side-256)/2+dx/scale,oy=top+(side-256)/2+dy/scale;
    if(ox<0||oy<0||ox+w>side||oy+h>side)throw Error('Portrait clipped: '+key);
    frames['portrait_'+key]={frame:{x:x+left,y:y+top,w,h},rotated:false,trimmed:true,
      spriteSourceSize:{x:ox,y:oy,w,h},sourceSize:{w:side,h:side}};
  }
  const png=await sharp(pixels,{raw:{width:2048,height:2048,channels:4}}).png().toBuffer();
  const verify=await sharp(png).ensureAlpha().raw().toBuffer();
  for(const [key,input] of inputs){
    const {x,y}=frames[key].frame;
    for(let row=0;row<256;row++){
      const p=4*((y+row)*2048+x);
      if(!verify.subarray(p,p+1024).equals(input.subarray(row*1024,row*1024+1024)))throw Error('Pixel mismatch: '+key);
    }
  }
  fs.writeFileSync(out+'.png',png);
  fs.writeFileSync(out+'.json',JSON.stringify({frames,meta:old.meta},null,2)+'\n');
  compression.quantize(out+'.png');
  console.log('monster_icon: '+keys.length+' icons, '+keys.length+' aliases, 1 backdrop. Pixel checks passed.');
}
build().catch(e=>{console.error(e);process.exitCode=1});
