// 烈阳斩技能树演示；所有等级、点数仅存在页面内存，不接游戏配置和存档。
const $ = s => document.querySelector(s);
const asset = '../../assets/image/';
const categories = [
  {name:'斩杀爆发',skills:['烈阳斩','断魂斩','凤鸣九天','神罚']},
  {name:'疾风连击',skills:['疾风心法','旋风刃','焚天诀','剑刃风暴']},
  {name:'会心反制',skills:['会心诀','陨星坠','破军印','影返']},
  {name:'玄甲生存',skills:['玄冰盾','荆棘护体','回春咒','巨力破']},
  {name:'血魂续战',skills:['血爆','背水诀','噬魂','轮回']}
];
const qualities = ['凡品','灵品','玄品','地品','天品','神品','仙品','圣品'];
const baseValues = [
  [1.20,35,1.80],[1.30,35,1.95],[1.40,40,2.10],[1.50,40,2.25],
  [1.60,40,2.40],[1.70,40,2.55],[1.90,40,2.85],[2.10,40,3.15]
];
const skillIcon='SkillIcons_FierySlash.png';
const configs = [
 {id:'root',name:'烈阳斩',max:1,quality:1,parent:null,desc:'技能本体：学习后可装备，基础效果取当前品质。本预览根节点已学会。'},
 {id:'edge',name:'锋芒',max:3,quality:1,parent:'root',values:['未投入','本体攻击系数提高 3%','本体攻击系数提高 6%','本体攻击系数提高 9%'],desc:'仅修正本技能当前品质的攻击系数 A，不额外触发伤害。'},
 {id:'line',name:'斩线',max:3,quality:1,parent:'root',values:['未投入','斩杀生命阈值 +2 个百分点','斩杀生命阈值 +4 个百分点','斩杀生命阈值 +6 个百分点'],desc:'只调整烈阳斩进入斩杀条件的生命比例，最终上限 50%。'},
 {id:'intent',name:'烈意',max:3,quality:3,parent:'root',values:['未投入','现有 401 攻击增益提高原值的 10%','现有 401 攻击增益提高原值的 20%','现有 401 攻击增益提高原值的 30%'],desc:'玄品解锁。只增强现有斩杀命中攻击增益，不新增一份 buff；触发条件与内部冷却不变。'},
 {id:'bond',name:'双斩',max:3,quality:5,parent:'root',values:['未投入','现有羁绊强度提高原值的 10%','现有羁绊强度提高原值的 20%','现有羁绊强度提高原值的 30%'],desc:'天品解锁。实际触发仍需断魂斩也达天品、双方装备及对方标记等条件；不新增羁绊触发。'},
 {id:'boss',name:'破势',max:2,quality:1,parent:'edge',values:['未投入','对首领本体直击伤害提高 2%','对首领本体直击伤害提高 4%'],desc:'仅作用于烈阳斩命中首领的本体直击，不增加溅射、其他技能或触发次数。'},
 {id:'execute',name:'终斩',max:2,quality:1,parent:'line',values:['未投入','斩杀乘数 B +0.05','斩杀乘数 B +0.10'],desc:'只在满足斩杀条件时生效；加在当前品质的斩杀乘数上。'},
 {id:'duration',name:'余势',max:2,quality:3,parent:'intent',values:['未投入','401 增益持续 +1 逻辑回合','401 增益持续 +2 逻辑回合'],desc:'在现有 2 逻辑回合基础上延长，不改变 3 逻辑回合内部冷却。'},
 {id:'mark',name:'留印',max:2,quality:5,parent:'bond',values:['未投入','烈阳斩现有标记持续 +1 逻辑回合','烈阳斩现有标记持续 +2 逻辑回合'],desc:'仅延长烈阳斩新施加的已有标记，不额外施加；会影响相关标记效果，需重点测试。'}
];
const byId=Object.fromEntries(configs.map(x=>[x.id,x]));
let category=0,skill='烈阳斩',quality=5,points=12,selected=null;
let levels={root:1};
const level=id=>levels[id]||0;
function parentRequired(node){return node.parent==='root'?1:3}
function qualityAvailable(node){return quality>=node.quality}
function available(node){return node.id!=='root' && level(node.id)<node.max && level(node.parent)>=parentRequired(node) && qualityAvailable(node) && points>0}
function status(node){if(node.id==='root')return '已学习';if(!qualityAvailable(node))return `需要${qualities[node.quality-1]}`;if(level(node.parent)<parentRequired(node))return `需要${byId[node.parent].name} Lv${parentRequired(node)}`;if(level(node.id)>=node.max)return '已满级';if(points<1)return '技能点不足';return level(node.id)?'可升级':'可学习'}
function refreshTabs(){
  $('#tabs').innerHTML=categories.map((c,i)=>`<button class="tab ${category===i?'active':''}" data-i="${i}">${c.name}</button>`).join('');
  document.querySelectorAll('[data-i]').forEach(btn=>btn.onclick=()=>{category=+btn.dataset.i;skill=categories[category].skills[0];selected=null;$('#scroll').scrollTop=0;render()});
  $('#skill-select').innerHTML=categories[category].skills.map(s=>`<option ${s===skill?'selected':''}>${s}</option>`).join('');
  $('#quality-select').innerHTML=qualities.map((q,i)=>`<option value="${i+1}" ${quality===i+1?'selected':''}>${q} · 演示</option>`).join('');
  $('#quality-select').disabled=skill!=='烈阳斩';$('#reset-tree').disabled=skill!=='烈阳斩';$('#points').textContent=points;
}
function rootText(){let [a,t,b]=baseValues[quality-1];let text=`${qualities[quality-1]}本体：攻击 ×${a.toFixed(2)}；目标生命 ≤${t}% 时，本击再乘 ${b.toFixed(2)}。即时制冷却 5 秒。`;
 if(quality>=3)text+=' 玄品起有斩杀命中攻击增益。';if(quality>=5)text+=' 天品起有标记与条件增益，可满足双斩处决的品质门槛。';return text}
function renderInfo(){let box=$('#info');box.classList.toggle('visible',!!selected);if(!selected)return;let node=byId[selected],lv=level(node.id),state=status(node);
 let actual=node.id==='root'?rootText():`${node.desc}<br>当前：${node.values[lv]}${lv<node.max?'<br>下一级：'+node.values[lv+1]:''}`;
 let qualityTip=node.quality>1?`<br><span class="quality-note">品质要求：烈阳斩达到${qualities[node.quality-1]}；品质降低时保留等级但暂停效果。</span>`:'';
 let parentTip=node.parent?`<br>前置：${byId[node.parent].name} Lv${parentRequired(node)}　·　下一级消耗 1 点`:'';
 box.innerHTML=`<div class="infohead"><span class="skillname">${node.name}　Lv${lv}/${node.max}</span><span class="status">${state}</span><button class="close" aria-label="关闭">×</button></div><div class="desc">${actual}${qualityTip}${parentTip}</div><div class="actionrow"><div class="requirements">候选方案 · 数值待平衡</div>${node.id==='root'?'':`<button class="upgrade" ${available(node)?'':'disabled'}>${lv?'升级':'学习'}</button>`}</div>`;
 box.querySelector('.close').onclick=()=>{selected=null;render()};let up=box.querySelector('.upgrade');if(up)up.onclick=()=>{if(!available(node))return;levels[node.id]=lv+1;points--;render()};
}
function render(){
 refreshTabs();const board=$('#board'),svg=$('#lines'),width=board.clientWidth,scale=width/465,height=430*scale;
 board.style.height=height+'px';svg.setAttribute('viewBox',`0 0 ${width} ${height}`);svg.innerHTML='';board.querySelectorAll('.node,.empty').forEach(e=>e.remove());
 if(skill!=='烈阳斩'){board.insertAdjacentHTML('beforeend',`<div class="empty">${skill}<br>技能树尚未规划<br>当前先展示烈阳斩样板</div>`);selected=null;renderInfo();return}
 const columns=[.13,.375,.625,.87],positions={root:[.5,65],edge:[columns[0],190],line:[columns[1],190],intent:[columns[2],190],bond:[columns[3],190],boss:[columns[0],320],execute:[columns[1],320],duration:[columns[2],320],mark:[columns[3],320]},elements={};
 configs.forEach(node=>{const lv=level(node.id),el=document.createElement('button'),p=positions[node.id];let locked=node.id!=='root'&&(!qualityAvailable(node)||level(node.parent)<parentRequired(node));el.className=`node ${locked?'locked':''} ${selected===node.id?'selected':''}`;el.style.left=width*p[0]+'px';el.style.top=p[1]*scale+'px';el.innerHTML=`<div class="icon"><img src="${asset+skillIcon}" alt=""><span class="level">Lv${lv}</span>${available(node)?'<span class="plus">+</span>':''}</div><div class="name tree-node-name">${node.name}</div>`;el.onclick=()=>{selected=node.id;render()};board.appendChild(el);elements[node.id]=el});
 const rect=board.getBoundingClientRect();let paths='';configs.filter(n=>n.parent).forEach(n=>{let a=elements[n.parent],b=elements[n.id],ai=a.querySelector('.icon').getBoundingClientRect(),an=a.querySelector('.name').getBoundingClientRect(),bi=b.querySelector('.icon').getBoundingClientRect();let ax=ai.left+ai.width/2-rect.left,bx=bi.left+bi.width/2-rect.left,sy=an.bottom-rect.top+2,ey=bi.top-rect.top-2,mid=(sy+ey)/2,d=`M ${ax} ${sy} V ${mid} H ${bx} V ${ey}`;let on=level(n.parent)>=parentRequired(n)&&qualityAvailable(n);paths+=`<path d="${d}" fill="none" stroke="#f4e5cf" stroke-width="5"/><path d="${d}" fill="none" stroke="${on?'#aa7024':'#8d8172'}" stroke-width="2"/>`});svg.innerHTML=paths;renderInfo();
}
$('#slots').innerHTML=['SkillIcons_FierySlash.png','SkillIcons_sk_wind.png','SkillIcons_shield_ice.png','SkillIcons_FlameDragonSlash.png',null,null,null].map(icon=>`<div class="slot">${icon?`<img src="${asset+icon}" alt="">`:'未开启'}</div>`).join('');
$('#skill-select').onchange=e=>{skill=e.target.value;selected=null;$('#scroll').scrollTop=0;render()};
$('#quality-select').onchange=e=>{quality=+e.target.value;render()};
$('#reset-tree').onclick=()=>{levels={root:1};points=12;selected=null;render()};
const scrollView=$('#scroll');let mouseDrag=null,suppressClick=false;
scrollView.addEventListener('pointerdown',e=>{if(e.pointerType!=='mouse'||e.button!==0)return;suppressClick=false;mouseDrag={id:e.pointerId,startY:e.clientY,startScroll:scrollView.scrollTop,moved:false}});
scrollView.addEventListener('pointermove',e=>{if(!mouseDrag||e.pointerId!==mouseDrag.id)return;let delta=e.clientY-mouseDrag.startY;if(!mouseDrag.moved&&Math.abs(delta)>5){mouseDrag.moved=true;suppressClick=true;scrollView.setPointerCapture(e.pointerId);scrollView.classList.add('dragging')}if(mouseDrag.moved){scrollView.scrollTop=mouseDrag.startScroll-delta;e.preventDefault()}});
function endDrag(e){if(!mouseDrag||e.pointerId!==mouseDrag.id)return;scrollView.classList.remove('dragging');if(scrollView.hasPointerCapture(e.pointerId))scrollView.releasePointerCapture(e.pointerId);mouseDrag=null}
scrollView.addEventListener('pointerup',endDrag);scrollView.addEventListener('pointercancel',endDrag);scrollView.addEventListener('click',e=>{if(suppressClick){e.preventDefault();e.stopPropagation();suppressClick=false}},true);
render();window.addEventListener('resize',render);
