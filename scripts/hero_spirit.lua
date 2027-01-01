-- 与被动神通共享装配索引。所有操作针对已解码的资源草稿，实例不在两个容器间复制。
local base=require("hero_spirit_config")
local season=require("hero_rift_config")
local cfg=setmetatable({items={},sets={},passives={}}, {__index=base})
for _,key in ipairs({"sets","passives"}) do
    for id,row in pairs(base[key]) do cfg[key][id]=row end
    for id,row in pairs(season[key]) do cfg[key][id]=cfg[key][id] or row end
end
for id,row in pairs(base.items) do cfg.items[id]=row end
for id,row in pairs(season.spirits) do
    local source=assert(base.seasonArt[id],"缺少蚀梦器灵外观 "..id)
    assert(source.slot==row.slot,"蚀梦器灵外观部位不符 "..id)
    cfg.items[id]=setmetatable({art=source.art,season=1},{__index=row})
end
local special=require("hero_special")
local M={cfg=cfg,slots={"weapon","helmet","shoulder","chest","gloves","legs","boots","bracer","belt","amulet","charm","ring"}}

function M.suitText(k)
    local a={}
    for _,tier in ipairs(cfg.sets[k].tiers)do
        a[#a+1]=tier[1].."件  "..cfg.passives[tier[2]].definitionCN
    end
    return table.concat(a,"\n")
end

function M.description(row)
    local typeName=require("hero_gear_view_config").slots[M.slots[row.slot]].suffix
    if row.season then typeName=typeName.." · 秘境灵韵 +"..row.power end
    local t=cfg.sets[row.suit]
    if t then return typeName.." · "..t.nameCN.."套装\n"..M.suitText(row.suit) end
    return typeName.." · 器灵"..(row.effect>0 and "\n"..cfg.passives[row.effect].definitionCN or "")
end

function M.lockHint(st)
    local tasks=require("hero_main_task")
    if not tasks.claimed(st,1206) then
        local target=season.tasks[1206].target
        if tasks.claimed(st,1205) and (tonumber(st.gear.riftAttempts) or 0)>=target then
            return "请领取「参与"..target.."次器灵秘境」主线任务奖励"
        end
        return "参与 "..target.." 次器灵秘境并领取主线任务奖励"
    end
    local skill=require("hero_skill").cfg
    if tonumber(st.actor.profession)~=skill.job then return "当前门派暂未开放器灵" end
    if tonumber(st.actor.level)<skill.level then return "角色达到"..skill.level.."级解锁器灵" end
end
function M.open(st) return M.lockHint(st)==nil end

function M.level(st,slot)
    local levels=st.powers and st.powers.levels
    return levels and levels[tostring(slot)] or 0
end

function M.index(st)
    local worn,bag,all,owned={},{},{},{}
    local slots=st.skills and st.skills.powerSlots or {}
    for _,v in ipairs(st.powers and st.powers.list or {}) do
        all[v.uid]=v
        if cfg.items[v.id] then owned[v.id]=true end
        if slots[tostring(v.type)]==v.uid then worn[v.type]=v
        elseif cfg.items[v.id] then bag[#bag+1]=v end
    end
    table.sort(bag,function(a,b)return a.uid>b.uid end)
    return worn,bag,all,owned
end

M.bagCapacity=season.capacity[1].bag
function M.checkBag(st)
    local _,bag=M.index(st)
    assert(#bag<=M.bagCapacity,"器灵背包已满，请先分解")
end

function M.effects(worn)
    local counts,pass={},{}
    for i=1,12 do
        local row=worn[i] and cfg.items[worn[i].id]
        if row then
            if row.suit>0 then counts[row.suit]=(counts[row.suit] or 0)+1
            elseif row.effect>0 then pass[row.effect]=true end
        end
    end
    for k,n in pairs(counts) do
        for _,tier in ipairs(cfg.sets[k].tiers)do
            if n>=tier[1] then pass[tier[2]]=true end
        end
    end
    return counts,pass
end

function M.attributes(st,scoring)
    local worn={}
    local slots=st.skills and st.skills.powerSlots or {}
    for _,v in ipairs(st.powers and st.powers.list or {})do
        if slots[tostring(v.type)]==v.uid then worn[v.type]=v end
    end
    local rows,flags={},{}
    for i=1,12 do
        local v=worn[i]
        if v then
            local ordinary=cfg.items[v.id]
            if ordinary then
                flags.ordinary=true
                for _,a in ipairs(v.attributes)do rows[#rows+1]={type=a[1],scale=a[2]} end
            end
            local forge=require("hero_forge")
            forge.addForge(rows,v)
            for j=1,forge.available(v) do
                local e=forge.entry(v,j)
                if ordinary and M.level(st,i)>=cfg.rules[1].condition[j] or not ordinary and e.type==147 then
                    rows[#rows+1]=e
                    if e.type==145 then flags.mastery=true end
                end
            end
        end
    end
    if st.powers and st.powers.training then require("hero_forge").addTraining(rows,st.powers,worn) end
    if not scoring then
        local _,pass=M.effects(worn)
        for id in pairs(pass) do
            for _,key in ipairs(cfg.passives[id].buffs)do flags[key]=true end
            for _,e in ipairs(cfg.passives[id].attrs)do
                rows[#rows+1]={type=e[1],up=e[2],scale=e[3],arg=e[4]}
            end
        end
    end
    if flags[16110] or flags[1016310] then
        local n=0
        for _,v in pairs(worn)do
            local row=cfg.items[v.id]
            if row and row.suit==0 then n=n+1 end
        end
        if flags[16110] then
            for _,e in ipairs(cfg.events[16110].modifiers)do rows[#rows+1]={type=e[1],up=e[2]*n} end
        end
        if flags[1016310] then
            for _,e in ipairs(season.combat[1016310].mods) do rows[#rows+1]={type=e[1],up=e[2]*n} end
        end
    end
    -- 这几项复用相同的战斗触发器，常驻属性仍只按本件配置汇总一次。
    for key,shared in pairs({[1010210]=16140,[1010740]=16350,[1010750]=16530,[1010910]=16360,[1011120]=16400}) do
        if flags[key] then flags[shared]=true end
    end
    return rows,flags
end

-- 仅拷贝变化的三层。装入候选不会写回背包或改变实际装配。
function M.score(st,v,emptyPower)
    local gear,power=require("hero_gear"),require("hero_power")
    local function copy(t)
        local x={}
        for k,val in pairs(t or {}) do x[k]=val end
        return x
    end
    local view=copy(st)
    view.skills=st.skills and copy(st.skills) or {active={},passive={},points={}}
    local slots=copy(view.skills.powerSlots)
    view.skills.powerSlots=slots
    local function calc(uid)
        slots[tostring(v.type)]=uid
        return power.calculate(gear.panel(view,nil,nil,true))
    end
    -- 同一份角色状态下，同部位候选共用一次空槽战力。
    local base=emptyPower and emptyPower[v.type] or calc(nil)
    if emptyPower then emptyPower[v.type]=base end
    return math.max(0,calc(v.uid)-base)
end

function M.price(v)
    if v.forge then return end
    local rule=cfg.prices[v.quality]
    if not rule or cfg.items[v.id].limit==0 then return end
    return rule.prices[math.min(#rule.prices,(v.refreshNum or 0)+1)]
end

local function refinedCost(v)
    local prices=cfg.prices[v.quality].prices
    local n,total=v.refreshNum,0
    for i=1,math.min(#prices,n) do total=total+prices[i] end
    return total+math.max(0,n-#prices)*prices[#prices]
end
-- 旧版洗炼每次成功付费才会增加 refreshNum。只追溯仍在库、能还原花费的实例。
function M.restoreTraining(bag)
    if bag.proficiency~=nil then return end
    bag.proficiency=0
    for _,v in ipairs(bag.list) do
        if v.refreshNum then require("hero_forge").credit(bag,121,refinedCost(v)) end
    end
end

function M.displayName(v)
    return (v.mutation and "星辉·" or "")..cfg.items[v.id].nameCN
end
function M.returns(st,v)
    local row=cfg.items[v.id]
    local pending=st.powers.pending
    if not row or #row.materials==0 or v.locked or v.forge or pending and pending.uid==v.uid
        or (st.skills and st.skills.powerSlots or {})[tostring(v.type)]==v.uid then return end
    local sums={}
    local materials=v.mutation and require("hero_depths_config").mutations[v.id].materials or row.materials
    for _,m in ipairs(materials)do sums[m[1]]=(sums[m[1]] or 0)+m[2] end
    if v.refreshNum then
        local rule=cfg.prices[v.quality]
        sums[rule.item]=(sums[rule.item] or 0)+refinedCost(v)*cfg.rules[1].refund//10000
    end
    return sums
end

function M.materials(st,ids)
    assert(#ids>0,"请先选择器灵")
    local _,_,all=M.index(st)
    local selected,totals={},{}
    for _,uid in ipairs(ids)do
        assert(not selected[uid] and all[uid],"器灵已变化")
        assert(#ids==1 or all[uid].quality~=11,"永恒器灵请逐件分解")
        local rewards=assert(M.returns(st,all[uid]),"此器灵不可分解")
        selected[uid]=true
        for k,n in pairs(rewards)do totals[k]=(totals[k] or 0)+n end
    end
    return totals,selected
end

-- 每一步均按原单槽规则检查。快速强化优先最低级、同级按槽位排序。
function M.plan(st,slot)
    local worn=M.index(st)
    local levels,steps,total={},0,0
    for i=1,12 do levels[i]=M.level(st,i) end
    local funds=st.items["120"] or 0
    while true do
        local pick
        for i=1,12 do
            if (not slot or slot==i) and worn[i] and cfg.items[worn[i].id]
                and (not pick or levels[i]<levels[pick]) then pick=i end
        end
        if not pick then return levels,steps,total,"请先装配器灵" end
        local rule=cfg.levels[levels[pick]+1]
        if not rule then return levels,steps,total,"已达强化上限" end
        for i=1,12 do
            if i~=pick and levels[i]<rule.minimum then
                return levels,steps,total,"其余槽位需强化至"..rule.minimum.."级"
            end
        end
        if funds<total+rule.cost then return levels,steps,total,"强化材料不足",rule.cost end
        levels[pick]=levels[pick]+1
        total,steps=total+rule.cost,steps+1
        if slot then return levels,steps,total end
    end
end

function M.validate(bag)
    require("hero_forge").validate(bag)
    for k,l in pairs(bag.levels or {})do
        local slot=tonumber(k)
        assert(slot and math.tointeger(slot) and slot>=1 and slot<=12 and tostring(slot)==k and cfg.levels[l],"器灵强化等级无效")
    end
    local pending=bag.pending
    for _,v in ipairs(bag.list)do
        assert(not v.locked or v.locked==1,"锁定状态无效")
        local count=0
        for _,e in ipairs(v.randomAttributes)do
            if e.refreshable then assert(e.refreshable==1);count=count+1 end
        end
        if v.refreshNum or count>0 then
            assert(cfg.items[v.id] and cfg.prices[v.quality] and (count>0 or require("hero_forge").sealed(v.id)>0) and count<=cfg.items[v.id].limit
                and v.refreshNum and v.refreshNum>=count and v.refreshNum<=0xffffffff,"洗炼次数无效")
        end
        if pending and pending.uid==v.uid then
            local old=v.randomAttributes[pending.index]
            assert(old and old.refreshable and not pending.entry.refreshable,"待选词条无效")
            special.checkEntry(special.power(v.id).groups[pending.index],pending.entry)
            pending=nil
        end
    end
    assert(not pending,"待选器灵缺失")
end

function M.salvage(st,ids,change)
    local bag=assert(st.powers,"尚未获得器灵")
    M.restoreTraining(bag)
    if st.gear then require("hero_duobao").track(st) end
    local totals,selected=M.materials(st,ids)
    local keep={}
    for _,v in ipairs(bag.list)do if not selected[v.uid] then keep[#keep+1]=v end end
    bag.list=keep
    local rewards={}
    for id,n in pairs(totals)do
        change(st,id,n)
        rewards[#rewards+1]={itemId=id,count=n}
    end
    return rewards
end

-- 道品散件和元祖一星套装。列表与事务共用资格判定，最终以资源草稿为准。
M.fusionCount=cfg.rules[1].fusionCount
local fusionQualities={}
for _,quality in ipairs(cfg.rules[1].fusionQualities)do fusionQualities[quality]=true end
local function ancestor(row)
    return row and row.season==1 and row.hidden~=1 and fusionQualities[row.quality]
end
function M.canFuse(st,v)
    if not v or not ancestor(cfg.items[v.id]) or v.locked or v.refreshNum or v.forge then return false end
    local pending=st.powers.pending
    return (not pending or pending.uid~=v.uid)
        and (st.skills and st.skills.powerSlots or {})[tostring(v.type)]~=v.uid
end

function M.fusionOpen(st)
    return require("hero_rift").seasonOpen(st,require("hero_gear_battle").day())
end

function M.fusionTarget(st,all,ids)
    assert(#ids==M.fusionCount,"请放入五件器灵")
    local used,id,slot,level={}
    for i=1,M.fusionCount do
        local v=all[ids[i]]
        assert(M.canFuse(st,v) and not used[v.uid],"合成材料已变化")
        used[v.uid]=true
        if i==1 then id,slot,level=v.id,v.type,v.level end
        assert(v.level==level,"请放入相同等级的器灵")
        if v.id~=id then id=nil end
        if v.type~=slot then slot=nil end
    end
    return id,slot,level,used
end

local function fuse(st,all,ids)
    local open,hint=M.fusionOpen(st)
    assert(open,hint)
    local id,slot,level,used=M.fusionTarget(st,all,ids)
    local seed=st.random.spirit or st.random.gear
    if not id then
        local pool={}
        for key,row in pairs(cfg.items)do
            if ancestor(row) and (not slot or row.slot==slot) then pool[#pool+1]=key end
        end
        table.sort(pool)
        local rng=require("hero_random")(seed)
        id=pool[1+rng:nextInt(#pool)]
        seed=rng.state
    end
    local bag,keep=st.powers,{}
    local item,nextSeed=special.generate(id,level,M.level(st,cfg.items[id].slot),bag.nextId,
        require("hero_gear_battle").now(),seed)
    for _,v in ipairs(bag.list)do if not used[v.uid] then keep[#keep+1]=v end end
    keep[#keep+1]=item
    bag.list,bag.nextId,st.random.spirit=keep,bag.nextId+1,nextSeed
    require("hero_duobao").track(st)
    return item.uid
end

function M.apply(st,req,change)
    local reason=M.lockHint(st)
    if reason then error(reason,0) end
    local worn,_,all=M.index(st)
    local bag=assert(st.powers,"尚未获得器灵")
    local action=req.action
    local result={action=action}
    local forging=action=="forge" or action=="forgeUp" or action=="resetForge" or action=="train" or action=="expertise"
    if forging then
        require("hero_forge").apply(st,req,change,all,result)
    elseif action=="salvage" then
        result.rewards=M.salvage(st,req.ids,change)
    elseif action=="fuse" then
        result.uid=fuse(st,all,req.ids)
    elseif action=="upgrade" then
        local levels,steps,cost,reason=M.plan(st,req.slot)
        assert(steps>0,reason)
        assert(cost==req.cost and steps==req.steps,"强化方案已变化")
        change(st,120,-cost)
        bag.levels=bag.levels or {}
        for _,p in ipairs(bag.list)do
            if cfg.items[p.id] and levels[p.type]~=M.level(st,p.type) then
                for i,r in ipairs(special.power(p.id).base)do
                    p.attributes[i][2]=special.base(r[2],p.level,levels[p.type])
                end
            end
        end
        for i,l in ipairs(levels)do if l>0 then bag.levels[tostring(i)]=l end end
    else
        local v=assert(all[req.uid],"器灵已变化")
        local row=assert(cfg.items[v.id],"该器灵暂不支持操作")
        if action=="lock" then
            v.locked=not v.locked and 1 or nil
        elseif action=="equip" then
            local prev=worn[v.type]
            if v.quality==11 and not (prev and prev.quality==11) then
                local n=0
                for _,item in pairs(worn) do if item.quality==11 then n=n+1 end end
                assert(n<2,"永恒器灵最多装配两件")
            end
            assert((prev and prev.uid or 0)==req.previous and prev~=v,"装配已变化")
            st.skills=st.skills or {active={},passive={},points={}}
            local x=st.skills
            x.powerSlots=x.powerSlots or {}
            x.powerSlots[tostring(v.type)]=v.uid
        elseif action=="roll" then
            assert(not bag.pending,"请先处理待选词条")
            assert(not v.forge,"请先重置铸造")
            assert(req.index<=require("hero_forge").available(v),"该词条尚未解锁")
            local price=assert(M.price(v),"该品质不可洗炼")
            local e=assert(v.randomAttributes[req.index],"请选择词条")
            local n=0
            for _,r in ipairs(v.randomAttributes)do if r.refreshable then n=n+1 end end
            assert(e.refreshable or n<row.limit,"洗炼位置已达上限")
            assert(price==req.cost and (st.items["121"] or 0)>=price,"洗炼材料不足或价格已变化")
            change(st,121,-price)
            require("hero_forge").credit(bag,121,price)
            local item,seed=special.reroll(v.id,req.index,st.random.spirit or st.random.gear)
            st.random.spirit=seed
            v.refreshNum=(v.refreshNum or 0)+1
            e.refreshable=1
            bag.pending={uid=v.uid,index=req.index,entry=item}
        elseif action=="choose" then
            local p=assert(bag.pending,"没有待选词条")
            assert(p.uid==v.uid and type(req.replace)=="boolean","器灵已变化")
            if req.replace then
                p.entry.refreshable=1
                v.randomAttributes[p.index]=p.entry
            end
            bag.pending=nil
        else error("未知器灵操作") end
    end
    if st.skills and (forging or action=="equip" or action=="upgrade" or action=="choose") then
        st.sequence.skills=(st.sequence.skills or 0)+1
    end
    require("hero_resources").restore(st)
    return result
end
return M
