const $=id=>document.getElementById(id);
const categories=[
 {id:'ally',label:'我方',symbol:'✦',hint:'玩家角色与友方单位'},
 {id:'normal',label:'小怪',symbol:'◈',hint:'普通敌方单位'},
 {id:'elite',label:'精英',symbol:'✧',hint:'较强的特殊敌人'},
 {id:'boss',label:'Boss',symbol:'♛',hint:'关卡首领'},
 {id:'unclassified',label:'未分类',symbol:'○',hint:'暂时不确定'}
];
let records=[],items={},selected='',filter='all',player=null,saveChain=Promise.resolve(),revision=0;
let previewRequest=0;
const label=id=>categories.find(c=>c.id===id)?.label||'未分类';
const category=id=>items[id]||'unclassified';
function filtered(){const q=$('search').value.trim().toLowerCase();return records.filter(r=>(filter==='all'||category(r.id)===filter)&&(!q||`${r.id} ${r.stem} ${r.name}`.toLowerCase().includes(q)));}
function renderFilters(){
 $('filters').replaceChildren();
 for(const f of [{id:'all',label:'全部'},...categories]){
  const b=document.createElement('button');b.className='filter'+(filter===f.id?' active':'');
  const count=f.id==='all'?records.length:records.filter(r=>category(r.id)===f.id).length;
  b.textContent=`${f.label} ${count}`;b.onclick=()=>{filter=f.id;renderFilters();renderList();};$('filters').append(b);
 }
 const done=records.filter(r=>category(r.id)!=='unclassified').length;
 $('total').textContent=`${records.length} 个`; $('progress').textContent=`已分类 ${done}/${records.length}`;
}
function renderList(){
 const list=$('list');list.replaceChildren();const rows=filtered();
 if(!rows.length){const p=document.createElement('div');p.className='empty';p.textContent='没有符合条件的素材';list.append(p);return;}
 for(const r of rows){const b=document.createElement('button');b.className='list-item'+(selected===r.id?' active':'');b.setAttribute('aria-label',`${r.id} ${r.name||r.stem}，${label(category(r.id))}`);
  const num=document.createElement('span');num.className='number';num.textContent=r.id.split('_')[0];
  const title=document.createElement('span');title.className='item-name';title.textContent=r.name||r.stem;
  const sub=document.createElement('span');sub.className='item-sub';sub.textContent=r.stem;title.append(sub);
  const tag=document.createElement('span');tag.className='tag '+category(r.id);tag.textContent=label(category(r.id));b.append(num,title,tag);b.onclick=()=>select(r.id);list.append(b);
 }
}
function renderClasses(){const box=$('class-buttons');box.replaceChildren();for(const c of categories){const b=document.createElement('button');b.className='class-btn'+(category(selected)===c.id?' selected':'');b.setAttribute('aria-pressed',String(category(selected)===c.id));
 const symbol=document.createElement('span');symbol.className='symbol';symbol.textContent=c.symbol;const content=document.createElement('span');const strong=document.createElement('strong');strong.textContent=c.label;const small=document.createElement('small');small.textContent=c.hint;content.append(strong,small);b.append(symbol,content);if(category(selected)===c.id){const check=document.createElement('span');check.className='check';check.textContent='✓';b.append(check);}b.onclick=()=>classify(c.id);box.append(b);}}
async function select(id){const r=records.find(x=>x.id===id);if(!r)return;const request=++previewRequest;selected=id;renderList();renderClasses();$('model-id').textContent=`素材 ${r.id.split('_')[0]} / ${records.length}`;$('model-title').textContent=r.name||r.stem;$('model-file').textContent=`${r.id}  ·  ${r.stem}`;
 const sel=$('animation');sel.replaceChildren();for(const a of r.animations){const option=document.createElement('option');option.value=a;option.textContent=({Idle:'待机 · Idle',Move:'移动 · Move',Atk:'攻击 · Atk',Hurt:'受击 · Hurt',Die:'死亡 · Die',Skill:'技能 · Skill'})[a]||a;sel.append(option);}sel.value=r.animations.includes('Idle')?'Idle':r.animations[0];
 if(player){player.dispose();player=null;}$('player').replaceChildren();$('player-status').textContent='正在加载模型…';$('player-status').className='';
 $('skin-control').hidden=true;
 try{
  const response=await fetch(r.url+'.json');if(!response.ok)throw Error('无法读取骨架文件');
  const data=await response.json();if(request!==previewRequest)return;
  const skins=(Array.isArray(data.skins)?data.skins.map(s=>s.name):Object.keys(data.skins||{}));
  const available=skins.filter(s=>s!=='default');const skinSelect=$('skin');skinSelect.replaceChildren();
  for(const name of available){const option=document.createElement('option');option.value=name;option.textContent=`皮肤 ${name}`;skinSelect.append(option);}
  $('skin-control').hidden=available.length<2;
  const chosen=available[0];
  player=new spine.SpinePlayer('player',{jsonUrl:r.url+'.json',atlasUrl:r.url+'.atlas',animation:sel.value,...(chosen?{skin:chosen}:{}),showControls:false,backgroundColor:'#263b34',premultipliedAlpha:false,alpha:true,preserveDrawingBuffer:false,success:()=>{if(request===previewRequest)$('player-status').textContent='';},error:(_p,msg)=>{if(request===previewRequest){$('player-status').textContent='模型加载失败：'+msg;$('player-status').className='error';}}});
 }catch(e){if(request===previewRequest){$('player-status').textContent='模型加载失败：'+e.message;$('player-status').className='error';}}
 const i=records.findIndex(x=>x.id===id);$('previous').disabled=i===0;$('next').disabled=i===records.length-1;
}
function classify(value){if(!selected)return;if(value==='unclassified')delete items[selected];else items[selected]=value;renderFilters();renderList();renderClasses();const seq=++revision;const snapshot=JSON.stringify({items:{...items}});$('save-state').textContent='正在保存…';$('save-state').className='';
 saveChain=saveChain.catch(()=>{}).then(async()=>{const res=await fetch('/api/classifications',{method:'PUT',headers:{'Content-Type':'application/json'},body:snapshot});const result=await res.json();if(!res.ok)throw new Error(result.error||'保存失败');if(seq===revision)$('save-state').textContent='已保存到项目';}).catch(e=>{if(seq===revision){$('save-state').textContent='保存失败：'+e.message;$('save-state').className='error';}});
}
function navigate(delta){const index=records.findIndex(r=>r.id===selected);const r=records[index+delta];if(r)select(r.id);}
$('previous').onclick=()=>navigate(-1);$('next').onclick=()=>navigate(1);$('search').oninput=renderList;
$('animation').onchange=()=>{try{player?.setAnimation($('animation').value,true);}catch(e){$('player-status').textContent='动作播放失败：'+e.message;}};
$('skin').onchange=()=>{if(!player?.skeleton)return;try{player.skeleton.setSkinByName($('skin').value);player.skeleton.setSlotsToSetupPose();player.setAnimation($('animation').value,true);}catch(e){$('player-status').textContent='皮肤切换失败：'+e.message;$('player-status').className='error';}};
$('export').onclick=()=>{const out={version:1,items:{...items}};const blob=new Blob([JSON.stringify(out,null,2)+'\n'],{type:'application/json'});const url=URL.createObjectURL(blob);const a=document.createElement('a');a.href=url;a.download='spine-classifications.json';a.click();URL.revokeObjectURL(url);};
window.addEventListener('keydown',e=>{if(['INPUT','SELECT','TEXTAREA'].includes(e.target.tagName)||e.ctrlKey||e.metaKey||e.altKey)return;if(e.key==='ArrowLeft'){e.preventDefault();navigate(-1);}else if(e.key==='ArrowRight'){e.preventDefault();navigate(1);}else if(['1','2','3','4','0'].includes(e.key)){classify(({1:'ally',2:'normal',3:'elite',4:'boss',0:'unclassified'})[e.key]);}});
try{const res=await fetch('/api/catalog');if(!res.ok)throw Error('无法读取素材目录');const data=await res.json();records=data.records;items=data.items||{};renderFilters();renderList();if(records.length)select(records[0].id);$('save-state').textContent='分类自动保存';}catch(e){$('save-state').textContent='加载失败：'+e.message;$('save-state').className='error';$('player-status').textContent='请确认本地服务正在运行';}
