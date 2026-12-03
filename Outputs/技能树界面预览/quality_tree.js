// 五系列节点、等级和连线为候选演示；品质效果来自现有配置快照。
const $=s=>document.querySelector(s),asset='../../assets/image/';
const qualities=['凡品','灵品','玄品','地品','天品','神品','仙品','圣品'];
// 各系列独立配置布局、同品质前置、跨品质桥接技能和多前置规则。
const groups=[
 {name:'斩杀爆发',skills:['烈阳斩','断魂斩','凤鸣九天','神罚'],pos:[[.50,65],[.27,205],[.73,205],[.73,345]],edges:[[0,1],[0,2],[2,3]],bridge:1,mode:{}},
 {name:'疾风连击',skills:['疾风心法','旋风刃','焚天诀','剑刃风暴'],pos:[[.50,65],[.25,205],[.75,205],[.50,345]],edges:[[0,1],[0,2],[1,3],[2,3]],bridge:3,mode:{3:'any'}},
 {name:'会心反制',skills:['会心诀','陨星坠','破军印','影返'],pos:[[.30,65],[.30,190],[.68,315],[.68,440]],edges:[[0,1],[1,2],[2,3]],bridge:3,mode:{}},
 {name:'玄甲生存',skills:['玄冰盾','荆棘护体','回春咒','巨力破'],pos:[[.28,65],[.28,205],[.72,205],[.50,345]],edges:[[0,1],[0,2],[1,3],[2,3]],bridge:3,mode:{3:'all'}},
 {name:'血魂续战',skills:['血爆','背水诀','噬魂','轮回'],pos:[[.50,65],[.50,190],[.25,315],[.75,315]],edges:[[0,1],[1,2],[1,3]],bridge:2,mode:{}}
];
const maxLevel=5;
// 根据每个系列的最后一行安排下一品质，避免品质之间固定大段空白。
function gradeHeightFor(g){return Math.max(...groups[g].pos.map(p=>p[1]))+85}
let group=0,quality=1,selected=null,points=100,levels={},updated={},sequence=0;
const key=(g,q,i)=>`${g}:${q}:${i}`;
const level=k=>levels[k]||0;
function reset(){levels={};updated={};sequence=0;groups.forEach((g,i)=>{let k=key(i,1,0);levels[k]=3;updated[k]=++sequence});let k=key(0,1,1);levels[k]=4;updated[k]=++sequence;points=100;selected=null}
function nodesFor(g){let list=[],plan=groups[g];for(let grade=1;grade<=8;grade++)for(let i=0;i<4;i++){
 let parents=plan.edges.filter(e=>e[1]===i).map(e=>({key:key(g,grade,e[0]),required:3,full:false}));
 if(i===0&&grade>1)parents.push({key:key(g,grade-1,plan.bridge),required:maxLevel,full:true});
 list.push({key:key(g,grade,i),g,q:grade,i,name:plan.skills[i],parents,mode:plan.mode[i]||'all'});
 }return list}
function meets(n){if(!n.parents.length)return true;let checks=n.parents.map(p=>level(p.key)>=p.required);return n.mode==='any'?checks.some(Boolean):checks.every(Boolean)}
function available(n){return level(n.key)<maxLevel&&(!n.parents.length||level(n.key)>0||meets(n))&&points>0}
function latestFor(g){let ns=nodesFor(g).filter(n=>level(n.key)>0);ns.sort((a,b)=>b.q-a.q||(updated[b.key]||0)-(updated[a.key]||0)||level(b.key)-level(a.key)||a.i-b.i);return ns[0]||nodesFor(g)[0]}
// 同排仅一个节点且形成多前置汇合或多后续分叉时居中。
function nodePosition(n){let plan=groups[n.g],p=plan.pos[n.i],rowCount=plan.pos.filter(x=>x[1]===p[1]).length,outgoing=plan.edges.filter(e=>e[0]===n.i).length;return[rowCount===1&&(n.parents.length>=2||outgoing>=2)?.5:p[0],p[1]]}
function focusLatest(){let n=latestFor(group),target=[...$('#board').querySelectorAll('.node')].find(e=>e.dataset.key===n.key);if(!target)return;quality=n.q;$('#quality-select').value=String(quality);$('#scroll').scrollTop=Math.max(0,target.offsetTop-$('#scroll').clientHeight/2)}
function refreshTabs(){
 $('#tabs').innerHTML=groups.map((g,i)=>`<button class="tab ${group===i?'active':''}" data-i="${i}">${g.name}</button>`).join('');
 document.querySelectorAll('[data-i]').forEach(b=>b.onclick=()=>{group=+b.dataset.i;selected=null;render();focusLatest()});
 $('#quality-select').innerHTML=qualities.map((q,i)=>`<option value="${i+1}" ${quality===i+1?'selected':''}>${q}</option>`).join('');
 $('#tree-caption').textContent='品质定位 · 关系与等级为演示';$('#points').textContent=points;
}
function info(nodes){
 const box=$('#info');box.classList.toggle('visible',selected!==null);if(selected===null)return;
 const n=nodes.find(x=>x.key===selected);if(!n){selected=null;box.classList.remove('visible');return}
 const rank=level(n.key),locked=rank===0&&!meets(n),status=locked?'前置未满足':rank===maxLevel?'已满级':points<=0?'技能点不足':rank?'可升级':'可学习';
 const parents=n.parents.map(p=>{let x=nodes.find(z=>z.key===p.key);return `${qualities[x.q-1]}${x.name} ${p.full?'满级':`Lv${p.required}`}（当前 Lv${level(p.key)}）`});
 const parentText=parents.length?`${parents.length>1?(n.mode==='any'?'满足任意一项：':'全部满足：'):''}${parents.join('；')}`:'无技能前置';
 const desc=FAMILY_DATA[n.name].qualities[n.q-1].desc;
 box.innerHTML=`<div class="infohead"><span class="skillname">${qualities[n.q-1]}${n.name} Lv${rank}/${maxLevel}</span><span class="status">${status}</span><button class="close" aria-label="关闭">×</button></div><div class="desc"><b>前置</b>：${parentText}<br><br><b>现有${qualities[n.q-1]}效果</b><br>${desc}<br><br>原文回合为配置口径；节点等级、学习条件和数值仍待设计。</div><div class="actionrow"><div class="requirements">预览假设技能书齐全；升级不改变战斗数值。</div><button class="upgrade" ${available(n)?'':'disabled'}>${rank===maxLevel?'已满级':rank?'升级 1 点':'学习 1 点'}</button></div>`;
 box.querySelector('.close').onclick=()=>{selected=null;info(nodes)};box.querySelector('.upgrade').onclick=()=>{if(!available(n))return;levels[n.key]=rank+1;updated[n.key]=++sequence;points--;render()};
}
function render(){
 refreshTabs();const board=$('#board'),svg=$('#lines'),width=board.clientWidth,scale=width/465,gradeHeight=gradeHeightFor(group),height=(8*gradeHeight+80)*scale,nodes=nodesFor(group),elements={};
 board.style.height=height+'px';svg.setAttribute('viewBox',`0 0 ${width} ${height}`);svg.innerHTML='';board.querySelectorAll('.node,.tierlabel').forEach(e=>e.remove());
 for(let i=0;i<8;i++){let t=document.createElement('div');t.className='tierlabel';t.style.top=(i*gradeHeight+15)*scale+'px';t.innerHTML=`<span>${qualities[i]}</span>`;board.appendChild(t)}
 nodes.forEach(n=>{let rank=level(n.key),p=nodePosition(n),offset=(n.q-1)*gradeHeight,locked=rank===0&&!meets(n),el=document.createElement('button');el.dataset.key=n.key;el.className=`node ${locked?'locked':''} ${selected===n.key?'selected':''}`;el.style.left=width*p[0]+'px';el.style.top=(offset+p[1])*scale+'px';el.innerHTML=`<div class="icon"><img src="${asset+FAMILY_DATA[n.name].icon}" alt=""><span class="level">Lv${rank}</span>${available(n)?'<span class="plus">+</span>':''}</div><div class="name tree-node-name">${qualities[n.q-1].slice(0,1)}·${n.name}</div>`;el.onclick=()=>{selected=n.key;render()};board.appendChild(el);elements[n.key]=el});
 let paths='',rect=board.getBoundingClientRect();function line(d,on){return `<path d="${d}" fill="none" stroke="#f4e5cf" stroke-width="5"/><path d="${d}" fill="none" stroke="${on?'#aa7024':'#8d8172'}" stroke-width="2"/>`}
 nodes.forEach(n=>{let b=elements[n.key];if(!b||!n.parents.length)return;let bi=b.querySelector('.icon').getBoundingClientRect(),bx=bi.left+bi.width/2-rect.left,ey=bi.top-rect.top-2;
  let sources=n.parents.map(p=>{let a=elements[p.key];if(!a)return null;let ai=a.querySelector('.icon').getBoundingClientRect(),an=a.querySelector('.name').getBoundingClientRect();return {p,ax:ai.left+ai.width/2-rect.left,sy:an.bottom-rect.top+2}}).filter(Boolean);if(!sources.length)return;
  let mid=(Math.max(...sources.map(s=>s.sy))+ey)/2;
  sources.forEach(s=>{paths+=line(`M ${s.ax} ${s.sy} V ${mid} H ${bx}`,level(s.p.key)>=s.p.required)});
  // 多前置共用目标图标中心线；汇合段按目标 any/all 判定着色。
  paths+=line(`M ${bx} ${mid} V ${ey}`,meets(n));
 });svg.innerHTML=paths;info(nodes);
}
$('#slots').innerHTML=['SkillIcons_FierySlash.png','SkillIcons_sk_wind.png','SkillIcons_shield_ice.png','SkillIcons_FlameDragonSlash.png',null,null,null].map(icon=>`<div class="slot">${icon?`<img src="${asset+icon}" alt="">`:'未开启'}</div>`).join('');
$('#quality-select').onchange=e=>{quality=+e.target.value;selected=null;info(nodesFor(group));let scale=$('#board').clientWidth/465;$('#scroll').scrollTop=(quality-1)*gradeHeightFor(group)*scale};
$('#reset-tree').onclick=()=>{quality=1;reset();render();focusLatest()};
const scrollView=$('#scroll');let mouseDrag=null,suppressClick=false;
scrollView.addEventListener('pointerdown',e=>{if(e.pointerType!=='mouse'||e.button!==0)return;suppressClick=false;mouseDrag={id:e.pointerId,startY:e.clientY,startScroll:scrollView.scrollTop,moved:false}});
scrollView.addEventListener('pointermove',e=>{if(!mouseDrag||e.pointerId!==mouseDrag.id)return;let delta=e.clientY-mouseDrag.startY;if(!mouseDrag.moved&&Math.abs(delta)>5){mouseDrag.moved=true;suppressClick=true;scrollView.setPointerCapture(e.pointerId);scrollView.classList.add('dragging')}if(mouseDrag.moved){scrollView.scrollTop=mouseDrag.startScroll-delta;e.preventDefault()}});
function endDrag(e){if(!mouseDrag||e.pointerId!==mouseDrag.id)return;scrollView.classList.remove('dragging');if(scrollView.hasPointerCapture(e.pointerId))scrollView.releasePointerCapture(e.pointerId);mouseDrag=null}
scrollView.addEventListener('pointerup',endDrag);scrollView.addEventListener('pointercancel',endDrag);scrollView.addEventListener('click',e=>{if(suppressClick){e.preventDefault();e.stopPropagation();suppressClick=false}},true);
reset();render();window.addEventListener('resize',render);
