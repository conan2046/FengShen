import {limits,defaults,waterScene} from './shadow.mjs';
const $=id=>document.getElementById(id);
const view=$('view'), ctx=view.getContext('2d'), thumbs=[];
const footGap=8; // 金吒待机鞋底距角色框底的设计像素，保存时仍用 SyncFlyingMount 的框底。
let rides, items, revision, index=0, current, point, history=[];
let elapsed=0, running=true, frame=0, drawHero, origin, drag;
let dirty=false, saving=false, timer;
let water,editingShadow=true;
const shadowInputs={x:$('sx'),y:$('sy'),width:$('width'),height:$('height'),opacity:$('opacity')};
const original=()=>editingShadow && $('original').checked;
const locked=()=>original()||point.shadow.mode==='none';

function status(message,error=false){
  $('status').textContent=message;
  $('status').classList.toggle('error',error);
}
async function read(url){
  const r=await fetch(url);
  if(!r.ok) throw Error((await r.json()).error);
  return r;
}
async function image(url){
  const img=new Image();
  img.src=url;
  await img.decode();
  return img;
}
function queueSave(){
  dirty=true;
  status('保存中…');
  clearTimeout(timer);
  timer=setTimeout(save,150);
}
async function save(){
  if(saving||!dirty) return;
  dirty=false;
  saving=true;
  try{
    const r=await fetch('/draft',{method:'PUT',headers:{'Content-Type':'application/json'},
      body:JSON.stringify({version:1,revision,items}),keepalive:true});
    const data=await r.json();
    if(!r.ok) throw Error(data.error);
    revision=data.revision;
    if(!dirty) status('已保存到本机');
  }catch(e){
    dirty=true;
    status('未保存 · '+e.message,true);
    return;
  }finally{saving=false;}
  if(dirty) save();
}
window.addEventListener('beforeunload',e=>{
  if(dirty||saving){save();e.preventDefault();e.returnValue=true;}
});
document.addEventListener('visibilitychange',()=>{if(document.hidden) save()});

// 沿用 gameui_actors 的角色包围盒、身体中心和脚底。单独渲染骨架，坐骑在底层。
async function initHero(){
  const canvas=document.createElement('canvas');
  const gl=canvas.getContext('webgl',{alpha:true,antialias:true,premultipliedAlpha:true,preserveDrawingBuffer:true});
  if(!gl) throw Error('请在浏览器中启用 WebGL');
  const renderer=new spine.SceneRenderer(canvas,gl,true);
  const atlas=new spine.TextureAtlas(await (await read('/hero.atlas')).text());
  atlas.pages[0].setTexture(new spine.GLTexture(gl,await image('/hero.png')));
  const data=new spine.SkeletonJson(new spine.AtlasAttachmentLoader(atlas))
    .readSkeletonData(await (await read('/hero.json')).json());
  const sk=new spine.Skeleton(data);
  const footShadow=sk.findSlot('yingying');
  const bounds={x:-177.9805,y:-19.6212,w:242.0213,h:277.6344};
  const h=115,w=Math.floor(h*bounds.w/bounds.h),s=Math.min(w/bounds.w,h/bounds.h);
  let clip;
  return (t,x,y,k)=>{
    if(!clip||clip.name!==$('motion').value){
      clip=data.findAnimation($('motion').value);
      sk.setToSetupPose();
    }
    if(canvas.width!==view.width||canvas.height!==view.height){
      canvas.width=view.width;canvas.height=view.height;
    }
    gl.viewport(0,0,canvas.width,canvas.height);
    gl.clearColor(0,0,0,0);gl.clear(gl.COLOR_BUFFER_BIT);
    renderer.camera.position.set(canvas.width/2,canvas.height/2,0);
    renderer.camera.viewportWidth=canvas.width;renderer.camera.viewportHeight=canvas.height;
    sk.scaleX=sk.scaleY=s*k;
    sk.x=x+k*(w*(.5-.735392)-(bounds.x+bounds.w/2)*s);
    sk.y=canvas.height-y+k*(h/2-(bounds.y+bounds.h/2)*s);
    clip.apply(sk,0,t,true,[],1,spine.MixBlend.setup,spine.MixDirection.mixIn);
    const alpha=footShadow.color.a;
    if(!original()) footShadow.color.a=0;
    sk.updateWorldTransform(spine.Physics.update);
    renderer.begin();renderer.drawSkeleton(sk,false);renderer.end();
    footShadow.color.a=alpha;
    ctx.drawImage(canvas,0,0);
  };
}
function blit(context,ride,n,x,y,w,h){
  const f=ride.frames[n].frame;
  context.drawImage(ride.image,f.x,f.y,f.w,f.h,x,y,w,h);
}
function draw(){
  const W=view.width,H=view.height,{width:w,height:h}=current;
  // 自动比例在拖动时固定，避免站点移动引起画面跳动。
  const floating=editingShadow && $('hover').checked;
  const time=elapsed/1000;
  const swing=floating?Math.sin(.8*time):0;
  const gap=floating?146:58;
  const extraY=editingShadow?gap+55+(floating?95:0):0;
  const auto=Math.max(.1,Math.min(3,(W-44)/(w+(floating?226:74)),(H-86)/(h+122+extraY)));
  const zoom=Number($('zoom').value)*2/3 || auto;
  const k=editingShadow?Math.min(zoom,(H-54)/(h+extraY+50)):zoom;
  const baseX=W/2+(floating?80*Math.sin(.53*time)*k:0);
  const baseY=H/2+(h+gap+(floating?95:0)+36)*k/2;
  const x=baseX-w*k/2,y=editingShadow?baseY-(h+gap-swing*95)*k:(H-h*k)/2+50*k;
  const px=x+point.x*k,py=y+(point.y-footGap)*k;
  origin={x,y,k,px,py,baseX,baseY};
  ctx.clearRect(0,0,W,H);
  if(editingShadow){
    water({ride:current,frame,k,baseX,baseY,time,lift:floating?(1-swing)/2:.2,
      shadow:point.shadow,original:original()});
  }else if($('guides').checked){
    ctx.strokeStyle=$('light').checked?'#604c3e22':'#deffff12';
    ctx.beginPath();
    for(let a=x%(20*k);a<W;a+=20*k){ctx.moveTo(a,0);ctx.lineTo(a,H);}
    for(let b=y%(20*k);b<H;b+=20*k){ctx.moveTo(0,b);ctx.lineTo(W,b);}
    ctx.stroke();
  }
  blit(ctx,current,frame,x,y,w*k,h*k);
  if($('hero').checked) drawHero(elapsed/1000,px,py+footGap*k,k);
  if(editingShadow && $('guides').checked && !locked()){
    const s=point.shadow;
    ctx.save();
    ctx.translate(baseX+s.x*k,baseY+s.y*k);
    ctx.strokeStyle='#174966aa';ctx.setLineDash([4,5]);
    ctx.strokeRect(-s.width*k/2,-s.height*k/2,s.width*k,s.height*k);
    ctx.restore();
  }else if(!editingShadow && $('guides').checked){
    ctx.save();
    ctx.setLineDash([5,5]);
    ctx.strokeStyle=$('light').checked?'#34675699':'#9ee0d888';
    ctx.strokeRect(x,y,w*k,h*k);
    ctx.setLineDash([]);
    ctx.beginPath();
    ctx.moveTo(px-24,py);ctx.lineTo(px+24,py);
    ctx.moveTo(px,py-18);ctx.lineTo(px,py+18);
    ctx.moveTo(px+6,py);ctx.arc(px,py,6,0,2*Math.PI);
    ctx.lineWidth=4;ctx.strokeStyle='#38220fc9';ctx.stroke();
    ctx.lineWidth=2;ctx.strokeStyle='#ffce61';ctx.stroke();
    ctx.restore();
  }
  $('ratio').textContent='720 预览 × '+(k*1.5).toFixed(2);
  $('frame').textContent=(frame+1)+' / 8';
  $('scrub').value=frame+1;
}
function setTab(shadow){
  editingShadow=shadow;
  drag=null;history=[];
  $('shadowTab').classList.toggle('selected',shadow);
  $('pointTab').classList.toggle('selected',!shadow);
  $('shadowPanel').hidden=!shadow;
  $('pointPanel').hidden=$('pointCheck').hidden=$('light').parentNode.hidden=shadow;
  view.parentNode.classList.toggle('water',shadow);
  $('guides').checked=!shadow;
  $('original').checked=false;
  update();
}
function updateShadow(){
  const s=point.shadow;
  $('mode').value=s.mode;
  $('mode').disabled=original();
  $('adjust').disabled=locked();
  $('reset').disabled=original();
  view.classList.toggle('locked',editingShadow&&locked());
  $('hint').textContent=!editingShadow?'拖动金吒或点击放置站点':original()?'原脚影对照 · 未更改设置':
    locked()?'已隐藏投影':'拖动投影 · 角色站点已锁定';
  for(const [key,input] of Object.entries(shadowInputs)){
    input.value=s[key];
    if(input.type==='range') $(key+'Value').value=s[key]+(key==='opacity'?'%':' px');
  }
}
function changeShadow(values,push=true){
  const next={...point.shadow,...values};
  for(const [key,[lo,hi]] of Object.entries(limits)){
    next[key]=Math.max(lo,Math.min(hi,Math.round(next[key])));
  }
  if(Object.keys(next).some(key=>next[key]!==point.shadow[key])){
    if(push) history.push({...point});
    point.shadow=next;
    queueSave();
  }
  update();
}
function update(){
  updateShadow();
  $('x').value=point.x;$('y').value=point.y;
  $('flag').textContent=editingShadow?'站点锁定':point.checked?'已核对':'待核对';
  $('flag').classList.toggle('ok',point.checked);
  $('undo').disabled=original()||!history.length;
  $('uncheck').hidden=!point.checked;
  $('confirm').textContent=point.checked?'查看下一个待核对':'确认并看下一只';
  const count=items.filter(v=>v.checked).length;
  $('confirm').disabled=count===20;
  if(count===20) $('confirm').textContent='全部已核对';
  $('progress').textContent=count+' / 20';
  document.querySelector('progress').value=count;
  thumbs.forEach((b,i)=>{
    b.classList.toggle('active',i===index);
    b.querySelector('i').hidden=!items[i].checked;
  });
  draw();
}
function select(i){
  index=(i+rides.length)%rides.length;
  current=rides[index];point=items[index];
  history=[];elapsed=0;frame=0;drag=null;
  $('name').textContent=current.name;
  $('fps').textContent=+(1000/current.frames[0].duration).toFixed(1)+' 帧/秒';
  thumbs[index].scrollIntoView({block:'nearest'});
  update();
}
function change(x,y,push=true){
  const round=v=>Math.min(500,Math.max(-500,Math.round(v*10)/10));
  x=round(x);y=round(y);
  if(x===point.x&&y===point.y){update();return;}
  if(push) history.push({...point});
  Object.assign(point,{x,y,checked:false});
  update();queueSave();
}
function toggle(play){
  running=play;$('play').textContent=play?'暂停':'播放';
}
function seek(n){
  toggle(false);
  frame=(n+8)%8;
  elapsed=frame*current.frames[0].duration;
  draw();
}
function bind(){
  $('pointTab').onclick=()=>setTab(false);
  $('shadowTab').onclick=()=>setTab(true);
  $('mode').onchange=e=>changeShadow({mode:e.target.value});
  $('original').onchange=$('hover').onchange=update;
  for(const [key,input] of Object.entries(shadowInputs)){
    [input.min,input.max]=limits[key];
    if(input.type==='range'){
      let adjusting=false;
      input.oninput=()=>{
        changeShadow({[key]:input.valueAsNumber},!adjusting);
        adjusting=true;
      };
      input.onchange=input.onblur=()=>{adjusting=false};
    }else input.onchange=()=>{
      if(Number.isFinite(input.valueAsNumber)) changeShadow({[key]:input.valueAsNumber});
      else update();
    };
  }
  $('prev').onclick=()=>select(index-1);
  $('next').onclick=()=>select(index+1);
  $('play').onclick=()=>toggle(!running);
  $('step').onclick=()=>seek(frame+1);
  $('back').onclick=()=>seek(frame-1);
  $('scrub').oninput=e=>seek(+e.target.value-1);
  for(const id of ['guides','hero','light','zoom','motion']) $(id).onchange=()=>{
    view.parentElement.classList.toggle('light',$('light').checked);draw();
  };
  for(const id of ['x','y']) $(id).onchange=()=>{
    const x=$('x').valueAsNumber,y=$('y').valueAsNumber;
    if(Number.isFinite(x)&&Number.isFinite(y)) change(x,y);else update();
  };
  $('reset').onclick=()=>editingShadow?changeShadow(defaults(current)):change(current.x,current.y);
  $('undo').onclick=()=>{Object.assign(point,history.pop());update();queueSave()};
  $('confirm').onclick=()=>{
    point.checked=true;
    update();queueSave();save();
    for(let i=1;i<20;i++) if(!items[(index+i)%20].checked) return select(index+i);
  };
  $('uncheck').onclick=()=>{point.checked=false;update();queueSave()};
  $('export').onclick=()=>{
    const data={version:1,designWidth:1080,items:items.map(({x,y,checked,shadow},i)=>{
      const {id,src,width,height}=rides[i];
      return {id,src,width,height,x,y,checked,shadow};
    })};
    const a=document.createElement('a');
    a.href=URL.createObjectURL(new Blob([JSON.stringify(data,null,2)],{type:'application/json'}));
    a.download='封神坐骑站点.json';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000);
  };
  view.onpointerdown=e=>{
    if(e.button!==0||drag||(editingShadow&&locked())) return;
    view.setPointerCapture(e.pointerId);
    const {px,py,k}=origin;
    drag={id:e.pointerId,x:e.offsetX,y:e.offsetY,before:{...point},
      onHero:Math.hypot(e.offsetX-px,e.offsetY-py)<15 ||
        ($('hero').checked && Math.abs(e.offsetX-px)<40*k && e.offsetY<py && e.offsetY>py-115*k)};
  };
  view.onpointermove=e=>{
    if(drag?.id!==e.pointerId) return;
    const dx=e.offsetX-drag.x,dy=e.offsetY-drag.y;
    if(!drag.moved&&Math.hypot(dx,dy)<2) return;
    if(!drag.moved) history.push(drag.before);
    drag.moved=true;
    const {x,y,k}=origin;
    if(editingShadow){
      const s=drag.before.shadow;
      changeShadow({x:s.x+dx/k,y:s.y+dy/k},false);
      return;
    }
    if(drag.onHero) change(drag.before.x+dx/k,drag.before.y+dy/k,false);
    else change((e.offsetX-x)/k,(e.offsetY-y)/k+footGap,false);
  };
  view.onpointerup=e=>{
    if(drag?.id!==e.pointerId) return;
    const {x,y,k}=origin;
    if(!drag.moved&&!editingShadow) change((e.offsetX-x)/k,(e.offsetY-y)/k+footGap);
    drag=null;
  };
  view.onlostpointercapture=()=>{drag=null};
  window.onkeydown=e=>{
    if(e.altKey||e.ctrlKey||e.metaKey||e.target.matches('input[type=number],select')) return;
    const dir={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]}[e.key];
    if(dir){
      if(e.target.matches('input[type=range]')) return;
      e.preventDefault();
      const n=e.shiftKey?5:1;
      if(editingShadow){
        if(!locked()) changeShadow({x:point.shadow.x+n*dir[0],y:point.shadow.y+n*dir[1]});
      }else change(point.x+n*dir[0],point.y+n*dir[1]);
    }else if(e.code==='Space'){e.preventDefault();if(!e.repeat) toggle(!running);}
  };
}
async function init(){
  ({rides,items,revision}=await (await read('/catalog')).json());
  items.forEach((item,i)=>item.shadow??=defaults(rides[i]));
  water=waterScene(ctx,await image('/landscape.png'),(await (await read('/landscape.json')).json()).frames);
  drawHero=await initHero();
  await Promise.all(rides.map(async r=>{r.image=await image(r.url)}));
  for(const [i,r] of rides.entries()){
    const b=document.createElement('button');
    b.title=r.name;b.onclick=()=>select(i);
    b.innerHTML='<canvas width="160" height="92"></canvas><span>'+String(r.id).padStart(2,'0')+'</span><i>✓</i>';
    const k=Math.min(154/r.width,88/r.height);
    blit(b.querySelector('canvas').getContext('2d'),r,0,(160-r.width*k)/2,(92-r.height*k)/2,r.width*k,r.height*k);
    $('list').append(b);thumbs.push(b);
  }
  document.querySelector('main').hidden=false;
  bind();
  new ResizeObserver(()=>{
    view.width=view.clientWidth;view.height=view.clientHeight;draw();
  }).observe(view);
  select(Math.max(0,items.findIndex(v=>!v.checked)));
  setTab(true);
  status(revision?'已读取本机进度':'本机自动保存');
  let last=0;
  function tick(t){
    if(running&&t-last>=32){
      elapsed+=Math.min(100,t-last);
      frame=Math.floor(elapsed/current.frames[0].duration)%8;
      draw();
    }
    if(!running||t-last>=32) last=t;
    requestAnimationFrame(tick);
  }
  requestAnimationFrame(tick);
}
init().catch(e=>{status('加载失败 · '+e.message,true);console.error(e)});
