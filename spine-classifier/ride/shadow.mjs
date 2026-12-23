// 每个坐骑仅保存投影参数。相对水面基准点偏移，尺寸单位为 1080 设计像素。
export const limits={x:[-180,180],y:[-120,120],width:[20,360],height:[4,120],opacity:[0,100]};
export function defaults(ride){
  return {mode:'outline',x:0,y:0,width:Math.round(ride.width*.94),
    height:Math.round(Math.min(46,Math.max(24,ride.height*.38))),opacity:40};
}
export function validShadow(s){
  return ['outline','oval','none'].includes(s?.mode) &&
    Object.entries(limits).every(([key,[lo,hi]])=>Number.isFinite(s[key])&&s[key]>=lo&&s[key]<=hi);
}

// 按原图集透明通道着色。单个坐骑只需一张投影图集，无需逐帧读取像素。
function silhouette(ride){
  if(ride.mask) return ride.mask;
  const c=document.createElement('canvas');
  c.width=ride.image.width;c.height=ride.image.height;
  const g=c.getContext('2d');
  g.drawImage(ride.image,0,0);
  g.globalCompositeOperation='source-in';
  g.fillStyle='#123757';g.fillRect(0,0,c.width,c.height);
  return ride.mask=c;
}

export function waterScene(ctx,landscape,frames){
  const {canvas}=ctx;
  // 预览背景的山、水、云分开绘制，云雾在投影上层。
  const clouds=document.createElement('canvas'),cg=clouds.getContext('2d');
  const cloud=frames.cloud.frame;
  clouds.width=cloud.w;clouds.height=cloud.h;
  cg.drawImage(landscape,cloud.x,cloud.y,cloud.w,cloud.h,0,0,cloud.w,cloud.h);
  cg.globalCompositeOperation='destination-in';
  const fade=cg.createLinearGradient(0,0,0,cloud.h);
  for(let i=0;i<=64;i++){
    const t=Math.min(1,i/24,(64-i)/24);
    fade.addColorStop(i/64,'rgba(255,255,255,'+t*t*(3-2*t)+')');
  }
  cg.fillStyle=fade;cg.fillRect(0,0,cloud.w,cloud.h);
  function tile(key,y,h,width,offset){
    const f=frames[key].frame;
    for(let x=-offset%width;x<canvas.width;x+=width){
      if(key==='cloud') ctx.drawImage(clouds,x,y,width,h);
      else ctx.drawImage(landscape,f.x,f.y,f.w,f.h,x,y,width,h);
    }
  }
  return ({ride,frame,k,baseX,baseY,time,lift,shadow,original})=>{
    const {width:W,height:H}=canvas;
    const horizon=H*.24,farHeight=Math.min(560*k,H*.82);
    ctx.fillStyle='#8bd7f4';ctx.fillRect(0,0,W,H);
    const scroll=72*time*k;
    tile('ocean',horizon-2,H*1.18,1620*k,scroll);
    tile('mountain',horizon-.68*farHeight,farHeight,4.51*farHeight,scroll);
    if(!original && shadow.mode!=='none' && shadow.opacity>0){
      const w=shadow.width*k,h=shadow.height*k;
      ctx.save();
      ctx.translate(baseX+shadow.x*k,baseY+shadow.y*k);
      ctx.globalAlpha=shadow.opacity/100*(1-.55*lift);
      const softness=shadow.mode==='outline' ? .8 : 2.4;
      ctx.filter='blur('+Math.max(.5,(softness+2.2*lift)*k)+'px)';
      if(shadow.mode==='outline'){
        const f=ride.frames[frame].frame;
        ctx.drawImage(silhouette(ride),f.x,f.y,f.w,f.h,-w/2,-h/2,w,h);
      }else{
        ctx.fillStyle='#123757';
        ctx.beginPath();ctx.ellipse(0,0,w/2,h/2,0,0,Math.PI*2);ctx.fill();
      }
      ctx.restore();
    }
    tile('cloud',baseY-22*k,245*k,1080*k,scroll);
  };
}
