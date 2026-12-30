// 在项目根运行。依赖 @napi-rs/canvas、sharp，输入为包外母稿。图集内每格四边各外扩两像素。
const fs=require('node:fs'),assert=require('node:assert/strict')
const {createCanvas,loadImage}=require('@napi-rs/canvas')
const sharp=require('sharp')
const source='Outputs/GeneratedImages/封神绘卷/',target='assets/image/ui_atlases/'
const conf=fs.readFileSync('scripts/hero_scrolls_config.lua','utf8')
// 第五卷狩猎绘章使用独立图标，只收录前四卷所属的主题和人物。
const teams=new Map([...conf.matchAll(/\{id=(\d+),volume=([1-4]),name="[^"]+",frame=\d+,cover=/g)].map(([,id,v])=>[id,+v]))
const cards=[...conf.matchAll(/\{id=(\d+),team=(\d+),name="[^"]+",item=\d+,quality=\d+,frame=(\d+)/g)]
  .filter(([,,team])=>teams.has(team))
  .map(([,id,team,q])=>({id:+id,volume:teams.get(team),q:+q}))
const colors=['','','#256aa4','#8246b0','#cd8a12','#d6601a','#bb2936']
assert.equal(teams.size,36)
assert.equal(cards.length,324)
const sourceIds=JSON.parse(fs.readFileSync(__dirname+'/hero_scroll_sources.json','utf8'))
function frame(x,y,w,h){return {frame:{x,y,w,h},rotated:false,trimmed:false,spriteSourceSize:{x:0,y:0,w,h},sourceSize:{w,h}}}
function sheet(name,w,h,format){
 const c=createCanvas(w,h),ctx=c.getContext('2d'),frames={}
 return {c,ctx,put(k,im,x,y){
  const w=im.width,h=im.height
  assert(!frames[k]&&x>=2&&y>=2&&x+w+2<=c.width&&y+h+2<=c.height)
  frames[k]=frame(x,y,w,h)
  for(const [u,d,a,b] of [[0,1,-2,2],[0,w,0,w],[w-1,1,w,2]])
   for(const [v,e,t,z] of [[0,1,-2,2],[0,h,0,h],[h-1,1,h,2]])
    ctx.drawImage(im,u,v,d,e,x+a,y+t,b,z)
 },async save(){
  // 共用页的星标保留透明通道。人物卡均有不透明底色，使用 4:4:4 避免细线偏色。
  const file=name+'.'+format
  const raw=format==='png' ? c.toBuffer('image/png')
    : await sharp(c.data(),{raw:{width:w,height:h,channels:4}}).jpeg({quality:92,chromaSubsampling:'4:4:4'}).toBuffer()
  const check=await loadImage(raw)
  assert(check.width===w&&check.height===h)
  fs.writeFileSync(target+file,raw)
  fs.writeFileSync(target+name+'.json',JSON.stringify({frames,meta:{image:file,size:{w,h},scale:'1'}})+'\n')
  console.log(file,Object.keys(frames).length,raw.length)
 }}
}
function crop(g,r,x,y,w,h,focus=.4){
 const {im,l,t,sw,sh}=r,k=Math.max(w/sw,h/sh)
 g.imageSmoothingQuality='high'
 g.drawImage(im,l+(sw-w/k)*.5,t+(sh-h/k)*focus,w/k,h/k,x,y,w,h)
}
function grad(g,x,y,u,v,stops){
 const a=g.createLinearGradient(x,y,u,v)
 stops.forEach(([p,c])=>a.addColorStop(p,c));g.fillStyle=a
}
async function build(){
 const rects=new Map()
 for(let j=0;j<sourceIds.length;j++){
  const a=sourceIds[j],im=await loadImage(source+a.file)
  const xs=a.x||Array.from({length:a.cols+1},(_,i)=>Math.round(i*im.width/a.cols))
  const ys=a.y||Array.from({length:a.ids.length/a.cols+1},(_,i)=>Math.round(i*im.height*a.cols/a.ids.length))
  a.ids.forEach((id,i)=>{
   const x=i%a.cols,y=Math.floor(i/a.cols),pad=4
   assert(!rects.has(id))
   rects.set(id,{im,l:xs[x]+pad,t:ys[y]+pad,sw:xs[x+1]-xs[x]-2*pad,sh:ys[y+1]-ys[y]-2*pad})
  })
 }
 assert.equal(rects.size,324)
 for(let v=0;v<4;v++){
  const s=sheet('hero_scrolls_'+(v+1),2048,2048,'jpg')
  for(let i=0;i<81;i++){
   const card=cards[v*81+i],pic=createCanvas(182,252),g=pic.getContext('2d')
   assert.equal(card.volume,v+1)
   const color=colors[card.q]
   g.fillStyle=color;g.fillRect(0,0,182,252)
   crop(g,rects.get(card.id),0,0,182,213)
   grad(g,0,142,0,212,[[0,color+'00'],[.5,color+'57'],[1,color]])
   g.fillRect(0,142,182,72)
   s.put('card_'+card.id,pic,2+(i%11)*186,2+Math.floor(i/11)*256)
  }
  await s.save()
 }
 // 入口列表和标题单独存，避免进列表就请求四卷的大图。
 const h=sheet('hero_scroll_headers',1280,974,'png')
 const land=await loadImage('assets/image/ui_bg/mist_terrace.jpg')
 for(let i=0;i<4;i++){
  const tone=['#154977','#194e50','#673d23','#264363'][i]
  const row=createCanvas(632,227),g=row.getContext('2d')
  g.fillStyle=tone;g.fillRect(0,0,632,227)
  g.globalAlpha=.47;g.drawImage(land,0,land.height*.12,land.width,land.height*.41,0,0,354,227);g.globalAlpha=1
  crop(g,rects.get([81,162,243,324][i]),322,0,310,227,.14)
  grad(g,0,0,435,0,[[0,tone+'40'],[.55,tone+'d8'],[.74,tone],[1,tone+'00']])
  g.fillRect(0,0,436,227)
  h.put('volume_'+(i+1),row,2,2+231*i)
  const head=createCanvas(636,173),b=head.getContext('2d')
  b.drawImage(land,0,land.height*.1,land.width,land.height*.26,0,0,636,173)
  crop(b,rects.get([81,162,243,324][i]),437,0,199,173,.17)
  grad(b,0,0,516,0,[[0,'#153857f8'],[.6,'#28618dc9'],[.84,'#5895bb'],[1,'#579bc200']])
  b.fillRect(0,0,516,173)
  h.put('header_'+(i+1),head,640,2+177*i)
 }
 const star=createCanvas(32,32),g=star.getContext('2d')
 g.beginPath()
 for(let i=0;i<10;i++){const r=i%2?8.2:15,a=Math.PI*(i/5-.5);g.lineTo(16+r*Math.cos(a),16+r*Math.sin(a))}
 g.closePath();g.lineWidth=1.7;g.lineJoin='round';g.strokeStyle='#7c330d'
 grad(g,0,0,0,30,[[0,'#fff898'],[1,'#ffac18']]);g.fill();g.stroke()
 h.put('star',star,645,722)
 await h.save()
}
build().catch(e=>{console.error(e);process.exitCode=1})
