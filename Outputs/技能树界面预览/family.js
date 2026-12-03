// 学习前置与技能等级为候选演示；品质效果读取现有数据快照，不修改游戏存档。
const $=s=>document.querySelector(s),asset='../../assets/image/';
const groups=[
 {name:'斩杀爆发',skills:['烈阳斩','断魂斩','凤鸣九天','神罚'],why:['无技能前置','两种斩杀技能具有双斩处决羁绊','斩杀收割引出击杀清群，属于建议路径','两种群体输出具有天焰神罚羁绊']},
 {name:'疾风连击',skills:['疾风心法','旋风刃','焚天诀','剑刃风暴'],why:['无技能前置','速度增益与旋风刃速度系数相配，具有疾风旋刃羁绊','速度与普攻累计触发方向相配，属于建议路径','均靠普攻累计触发，具有剑火连舞羁绊']},
 {name:'会心反制',skills:['会心诀','陨星坠','破军印','影返'],why:['无技能前置','暴击增益配合暴击追击，具有会心陨星羁绊','暴击增益配合累计暴击触发破防','两技能具有影破反制羁绊，影返本体仍由闪避触发']},
 {name:'玄甲生存',skills:['玄冰盾','荆棘护体','回春咒','巨力破'],why:['无技能前置','护盾与反伤相配，具有冰甲荆棘羁绊','护盾与低血治疗同属保生，属于建议路径','治疗与生命伤害具有生生巨力羁绊']},
 {name:'血魂续战',skills:['血爆','背水诀','噬魂','轮回'],why:['无技能前置','生命伤害与低血增伤相配，具有气血背水羁绊','伤害治疗与击杀回复同属续战，属于建议路径','均涉及击杀事件，具有噬魂轮回羁绊']}
];
// 数组下标定义本页四个独立技能，最后一个以第三个为前置。
const edges=[[0,1],[0,2],[2,3]],qualities=['凡品','灵品','玄品','地品','天品','神品','仙品','圣品'];
const eventNames={armor_break_applied:'施加破甲',control_success:'控制成功',damage_taken:'受到伤害',dodge_counter_hit:'闪避反击命中',execute_hit:'斩杀命中',execute_kill:'斩杀击杀',heal_after_kill:'击杀后治疗',heal_success:'治疗成功',normal_attack:'普通攻击',player_crit:'角色暴击',player_kill:'角色击杀',reflect_hit:'反伤命中',shield_break:'护盾破裂',shield_hit:'护盾受击',skill_cast:'技能释放',skill_crit:'技能暴击',skill_damage:'技能造成伤害',skill_hit:'技能命中',player_skill_hit:'任意已装备技能直接命中',speed_skill_trigger:'速度技能触发'};
const attrNames={acc:'命中',atk:'攻击',combo:'连击',controlResist:'控制抵抗',counter:'反击',crit:'暴击',def:'防御',effectHit:'效果命中',hp:'生命',lifesteal:'吸血',spd:'速度',evasion:'闪避'};
const effectNames={attr_add:'提高属性',crit_damage_amp:'暴击伤害提高',damage_amp:'伤害提高',damage_to_shield:'伤害转护盾',shield_power_amp:'护盾效果提高'};
let group=0,quality=5,selected=null,points=12,levels={};
function reset(){levels={};groups.forEach(g=>levels[g.skills[0]]=3);points=12;selected=null}
function lv(name){return levels[name]||0}
function parentOf(index){let e=edges.find(x=>x[1]===index);return e?groups[group].skills[e[0]]:null}
function eligible(index){let name=groups[group].skills[index],parent=parentOf(index);return lv(name)<5&&(!parent||lv(name)>0||lv(parent)>=3)&&points>0}
function buffSummary(name){let item=FAMILY_DATA[name],current=item.qualities[quality-1],lines=[];[0,1].forEach(i=>{if(quality<(i===0?3:5))return;let b=item.buffs[i],v=i===0?current.buff1:current.buff2;if(v==null)return;let event=(name==='背水诀'&&i===1)?'player_skill_hit':b.eventType,attr=b.attrId?`·${attrNames[b.attrId]||b.attrId}`:'',amount=b.unit===1?`${v/100}%`:String(v),extra=[];if((b.eventCount||0)>1)extra.push(`累计${b.eventCount}次`);if((b.minTargets||0)>0)extra.push(`命中至少${b.minTargets}个目标`);if((b.selfHpMaxRate||0)>0)extra.push(`自身生命≤${b.selfHpMaxRate/100}%`);if((b.investMinRate||0)>0)extra.push(`原配置有加点占比要求，即时制待核对`);if((b.targetStatusId||0)>0)extra.push('需要目标状态');lines.push(`${i===0?'玄品':'天品'}条件增益：${eventNames[event]||event}；${effectNames[b.effectType]||b.effectType}${attr}，配置值 ${amount}${extra.length?'；'+extra.join('、'):''}。`)});return lines.length?'<br><br>'+lines.join('<br>'):''}
function refreshTabs(){
 $('#tabs').innerHTML=groups.map((g,i)=>`<button class="tab ${group===i?'active':''}" data-i="${i}">${g.name}</button>`).join('');
 document.querySelectorAll('[data-i]').forEach(b=>b.onclick=()=>{group=+b.dataset.i;selected=null;$('#scroll').scrollTop=0;render()});
 $('#quality-select').innerHTML=qualities.map((q,i)=>`<option value="${i+1}" ${quality===i+1?'selected':''}>${q} · 示例</option>`).join('');$('#points').textContent=points;
}
function info(){
 let box=$('#info');box.classList.toggle('visible',selected!==null);if(selected===null)return;
 let index=selected,name=groups[group].skills[index],item=FAMILY_DATA[name],cur=item.qualities[quality-1],parent=parentOf(index),level=lv(name),locked=parent&&level===0&&lv(parent)<3;
 let status=locked?'前置未满足':level===5?'已满级':points<1?'技能点不足':level?'可升级':'可学习';
 let prereq=parent?`${parent} Lv3（当前 Lv${lv(parent)}）`:'无技能前置';
 let body=`<b>候选学习关系</b><br>前置：${prereq}<br>${groups[group].why[index]}<br><br><b>现有品质效果 · ${qualities[quality-1]}</b><br>${cur.desc}${buffSummary(name)}<br><br>凡品：${item.qualities[0].desc}<br>圣品：${item.qualities[7].desc}<br><br>完整效果以现有配置及战斗代码为准；品质效果与技能树等级是两套数据。原文回合需按即时制规则换算。`;
 box.innerHTML=`<div class="infohead"><span class="skillname">${name} Lv${level}/5</span><span class="status">${status}</span><button class="close" aria-label="关闭">×</button></div><div class="desc">${body}</div><div class="actionrow"><div class="requirements">等级、消耗均为演示；升级不改变战斗数值。</div><button class="upgrade" ${eligible(index)?'':'disabled'}>${level===5?'已满级':level?'升级 1 点':'学习 1 点'}</button></div>`;
 box.querySelector('.close').onclick=()=>{selected=null;info()};box.querySelector('.upgrade').onclick=()=>{if(!eligible(index))return;levels[name]=level+1;points--;render()};
}
function render(){
 refreshTabs();const board=$('#board'),svg=$('#lines'),width=board.clientWidth,scale=width/465,height=440*scale,positions=[[.50,65],[.27,205],[.73,205],[.73,345]],elements={};board.style.height=height+'px';svg.setAttribute('viewBox',`0 0 ${width} ${height}`);svg.innerHTML='';board.querySelectorAll('.node,.empty').forEach(e=>e.remove());
 groups[group].skills.forEach((name,index)=>{let data=FAMILY_DATA[name],p=positions[index],parent=parentOf(index),locked=lv(name)===0&&parent&&lv(parent)<3,n=document.createElement('button');n.className=`node ${locked?'locked':''} ${selected===index?'selected':''}`;n.style.left=width*p[0]+'px';n.style.top=p[1]*scale+'px';n.innerHTML=`<div class="icon"><img src="${asset+data.icon}" alt=""><span class="level">Lv${lv(name)}</span>${eligible(index)?'<span class="plus">+</span>':''}</div><div class="name tree-node-name">${name}</div>`;n.onclick=()=>{selected=index;render()};board.appendChild(n);elements[index]=n});
 let paths='',rect=board.getBoundingClientRect();edges.forEach(([from,to])=>{let a=elements[from],b=elements[to],ai=a.querySelector('.icon').getBoundingClientRect(),an=a.querySelector('.name').getBoundingClientRect(),bi=b.querySelector('.icon').getBoundingClientRect(),ax=ai.left+ai.width/2-rect.left,bx=bi.left+bi.width/2-rect.left,sy=an.bottom-rect.top+2,ey=bi.top-rect.top-2,mid=(sy+ey)/2,on=lv(groups[group].skills[from])>=3,d=`M ${ax} ${sy} V ${mid} H ${bx} V ${ey}`;paths+=`<path d="${d}" fill="none" stroke="#f4e5cf" stroke-width="5"/><path d="${d}" fill="none" stroke="${on?'#aa7024':'#8d8172'}" stroke-width="2"/>`});svg.innerHTML=paths;info();
}
$('#slots').innerHTML=['SkillIcons_FierySlash.png','SkillIcons_sk_wind.png','SkillIcons_shield_ice.png','SkillIcons_FlameDragonSlash.png',null,null,null].map(icon=>`<div class="slot">${icon?`<img src="${asset+icon}" alt="">`:'未开启'}</div>`).join('');
$('#quality-select').onchange=e=>{quality=+e.target.value;render()};$('#reset-tree').onclick=()=>{reset();$('#scroll').scrollTop=0;render()};
const scrollView=$('#scroll');let mouseDrag=null,suppressClick=false;
scrollView.addEventListener('pointerdown',e=>{if(e.pointerType!=='mouse'||e.button!==0)return;suppressClick=false;mouseDrag={id:e.pointerId,startY:e.clientY,startScroll:scrollView.scrollTop,moved:false}});
scrollView.addEventListener('pointermove',e=>{if(!mouseDrag||e.pointerId!==mouseDrag.id)return;let delta=e.clientY-mouseDrag.startY;if(!mouseDrag.moved&&Math.abs(delta)>5){mouseDrag.moved=true;suppressClick=true;scrollView.setPointerCapture(e.pointerId);scrollView.classList.add('dragging')}if(mouseDrag.moved){scrollView.scrollTop=mouseDrag.startScroll-delta;e.preventDefault()}});
function endDrag(e){if(!mouseDrag||e.pointerId!==mouseDrag.id)return;scrollView.classList.remove('dragging');if(scrollView.hasPointerCapture(e.pointerId))scrollView.releasePointerCapture(e.pointerId);mouseDrag=null}
scrollView.addEventListener('pointerup',endDrag);scrollView.addEventListener('pointercancel',endDrag);scrollView.addEventListener('click',e=>{if(suppressClick){e.preventDefault();e.stopPropagation();suppressClick=false}},true);
reset();render();window.addEventListener('resize',render);
