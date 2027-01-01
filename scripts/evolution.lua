-- 技能进化规则与纯逻辑。测试解锁仅驻留内存，不写层数或正式解锁记录。
local E = {}
local system = require("system_config_data")
E.config = system.evolution
E.config.unlockLayer = system.featureUnlock.evolution
E.testUnlocked = false
local function clone(t)
    if type(t)~="table" then return t end
    local r={};for k,v in pairs(t)do r[k]=clone(v)end;return r
end
function E.NewState(saved)
    saved=type(saved)=="table" and saved or {}
    local state={byFamily={},guideDone=saved.guideDone==true}
    for key,v in pairs(type(saved.byFamily)=="table" and saved.byFamily or {})do
        if type(v)=="table" then state.byFamily[tostring(key)]={
            level=math.max(1,math.min(E.config.maxLevel,math.floor(tonumber(v.level)or 1))),
            exp=math.max(0,math.floor(tonumber(v.exp)or 0))}end
    end
    return state
end
function E.Unlocked(run)
    return run and run.mode~="trial" and ((run.bestLayer or 0)>=E.config.unlockLayer or E.testUnlocked)or false
end
function E.Progress(state,skill,create)
    local key=tostring(skill.familyId or skill.id)
    local p=state and state.byFamily and state.byFamily[key]
    if not p and create then
        assert(state,'进化状态尚未初始化');state.byFamily=state.byFamily or{}
        p={level=1,exp=0};state.byFamily[key]=p
    end
    return p or {level=1,exp=0}
end
function E.Need(level)return E.config.expFactor*level*level end
function E.Effective(run,skill,state)
    if not skill or not E.Unlocked(run)then return skill end
    local p=E.Progress(state or run.skillEvolution,skill)
    if p.level<=1 then return skill end
    local result=clone(skill);local rate=1+E.config.perLevel*(p.level-1)
    for _,effect in ipairs(result.effects or{})do
        if effect.power then for attr,value in pairs(effect.power)do effect.power[attr]=value*rate end end
        if effect.critPower then for attr,value in pairs(effect.critPower)do effect.critPower[attr]=value*rate end end
        if effect.type=="missing_hp_amp"then effect.scale=(effect.scale or 0)*rate end
    end
    return result
end
function E.Materials(run,skills,selected)
    local list={}
    for _,entry in ipairs(run.bag or{})do
        local s=skills[entry.skillId]
        if s and not entry.locked and not(run.locked and run.locked[entry.skillId])then
            list[#list+1]={uid=entry.uid,skill=s,exp=E.config.bookExp[s.quality]or 0,selected=selected and selected[entry.uid]}
        end
    end
    table.sort(list,function(a,b)return a.exp==b.exp and a.uid<b.uid or a.exp<b.exp end)
    return list
end
function E.Consume(run,skill,selected,skills)
    if not E.Unlocked(run)then return false,"主线达到 "..require("hero_campaign").label(1).." 后解锁"end
    local p=E.Progress(run.skillEvolution,skill,true)
    if p.level>=E.config.maxLevel or p.exp>=E.Need(p.level)then return false,"请先完成进化"end
    local found,total,count={},0,0
    for _,item in ipairs(E.Materials(run,skills,selected))do
        if selected[item.uid]then found[item.uid]=true;total=total+item.exp;count=count+1 end
    end
    for uid,chosen in pairs(selected)do if chosen and not found[uid]then return false,"材料已变化，请重新选择"end end
    if count==0 then return false,"请先放入技能书"end
    local beforeBag,beforeExp={},p.exp
    for i,entry in ipairs(run.bag)do beforeBag[i]=entry end
    for i=#run.bag,1,-1 do if found[run.bag[i].uid]then table.remove(run.bag,i)end end
    p.exp=p.exp+total
    return true,total,function()
        for i=#run.bag,1,-1 do run.bag[i]=nil end
        for i,entry in ipairs(beforeBag)do run.bag[i]=entry end;p.exp=beforeExp
    end
end
function E.Advance(run,skill)
    if not E.Unlocked(run)then return false,"进化尚未解锁"end
    local p=E.Progress(run.skillEvolution,skill,true)
    if p.level>=E.config.maxLevel then return false,"技能已满级"end
    local need=E.Need(p.level)
    if p.exp<need then return false,"进化经验不足"end
    local level,exp=p.level,p.exp;p.exp=p.exp-need;p.level=p.level+1
    return true,p.level,function()p.level=level;p.exp=exp end
end
return E
