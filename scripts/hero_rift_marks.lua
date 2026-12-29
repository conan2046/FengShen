-- 赛季铭印：同 ID 也按独立实例保存，使用数字 uid 与十进制槽位键。
local cfg=require("hero_rift_config")
local random=require("hero_random")
local cap=cfg.capacity[1]
local levels={}
for _,row in pairs(cfg.markLevels) do
    levels[row.levelGroup]=levels[row.levelGroup] or {}
    levels[row.levelGroup][row.level]=row
end
local M={capacity=cap.marks}
local extra=require("hero_marks_config")
local rule=extra.rule[1]
local rebuild=extra.rebuild[1]
local mythic={}
for _,id in ipairs(rebuild.mythicEntries) do mythic[id]=true end
local buffs={}
for _,row in pairs(extra.buffs) do
    buffs[row.group]=buffs[row.group] or {}
    buffs[row.group][row.level]=row
end
function M.limit(r)
    return extra.capacity[r.markBagTier or 1].capacity
end
local function record(r,m)
    r.markBook=r.markBook or {}
    local key=tostring(m.id)
    r.markBook[key]=r.markBook[key] or 1
end
function M.level(m)
    return assert(levels[cfg.marks[m.id].levelGroup][m.level],"铭印等级无效")
end
local function pick(pool,excluded,rng)
    local sum=0
    for _,v in ipairs(pool) do if not excluded[v[1]] then sum=sum+v[2] end end
    if sum==0 then return end
    local n=rng:nextInt(sum)
    for _,v in ipairs(pool) do
        if not excluded[v[1]] then
            n=n-v[2]
            if n<0 then return v[1] end
        end
    end
end
local function roll(m,rng)
    local row=M.level(m)
    if #row.elements>0 then m.elements[#m.elements+1]=pick(row.elements,{},rng) end
    local seen={}
    for _,v in ipairs(m.entries) do seen[v.id]=true end
    for i=1,row.rolls do
        local id=pick(i%2==0 and #row.secondary>0 and row.secondary or row.primary,seen,rng)
        if id then
            seen[id]=true
            local ratio=rng:nextInt(10001)
            local lo,hi=table.unpack(cfg.entries[id].score)
            m.entries[#m.entries+1]={id=id,ratio=ratio,score=lo+((hi-lo)*ratio+5000)//10000}
        end
    end
end
local function add(r,id,rng)
    r.serial=(r.serial or 0)+1
    local m={uid=r.serial,id=id,level=0,elements={},entries={}}
    roll(m,rng)
    r.marks[#r.marks+1]=m
    record(r,m)
    return m.uid
end
function M.grant(st,g,stream)
    local r=st.gear.rift
    r.marks=r.marks or {}
    assert(#r.marks+g.count<=M.limit(r),"铭印背包已满，请先分解")
    local rng=random(st.random[stream])
    g.markIds={}
    for i=1,g.count do
        g.markIds[i]=add(r,g.itemId,rng)
        r.marks[#r.marks].unread=1
    end
    st.random[stream]=rng.state
end
function M.restore(st)
    local r=st.gear and st.gear.rift
    if not r then return end
    -- 旧版只有总数，固定顺序迁移，超容也保留原有资产。
    if not r.marks then
        r.marks={}
        local ids={}
        for id in pairs(st.items) do if cfg.marks[tonumber(id)] then ids[#ids+1]=tonumber(id) end end
        table.sort(ids)
        if #ids>0 then
            local rng=random(st.random.riftSeason or st.random.gear)
            for _,id in ipairs(ids) do
                local key=tostring(id)
                for _=1,st.items[key] do add(r,id,rng) end
                st.items[key]=nil
            end
            st.random.mark=rng.state
        end
    end
    assert(extra.capacity[r.markBagTier or 1],"铭印容量档位无效")
    for _,k in ipairs({"markSand","fusionStones","fusionExp"}) do
        local n=r[k] or 0
        assert(math.type(n)=="integer" and n>=0 and n<=9007199254740991,"铭印重构计数无效")
    end
    for key,v in pairs(r.markBook or {}) do
        assert(extra.book[tonumber(key)] and (v==1 or v==2),"铭印图鉴无效")
    end
    for key,v in pairs(r.markBuffs or {}) do
        local group=buffs[tonumber(key)]
        assert(group and group[v] and group[v].limit<=(r.masterySteps or 0)//5,"铭印技能无效")
    end
    local seen={}
    for _,m in ipairs(r.marks) do
        assert(m.uid>0 and m.uid<=r.serial and not seen[m.uid] and cfg.marks[m.id],"铭印实例无效")
        M.level(m)
        record(r,m)
        assert(not m.locked or m.locked==1,"铭印锁定状态无效")
        seen[m.uid]=cfg.marks[m.id].slot
        local attrs={}
        for _,v in ipairs(m.entries) do
            assert(cfg.entries[v.id] and not attrs[v.id] and v.ratio>=0 and v.ratio<=10000,"铭印词条无效")
            local a,b=table.unpack(cfg.entries[v.id].score)
            assert(v.score==a+((b-a)*v.ratio+5000)//10000,"铭印评分无效")
            attrs[v.id]=true
        end
    end
    for k,uid in pairs(r.markSlots or {}) do
        assert(seen[uid] and tostring(seen[uid])==k and r.cleared>=cap.unlock[seen[uid]+1],"铭印槽位无效")
    end
end
function M.equipped(r,m)
    return (r.markSlots or {})[tostring(cfg.marks[m.id].slot)]==m.uid
end
function M.find(r,uid)
    for i,m in ipairs(r.marks or {}) do if m.uid==uid then return m,i end end
end
function M.buff(r,group,nextLevel)
    local lv=(r.markBuffs or {})[tostring(group)] or 0
    return buffs[group][lv+(nextLevel and 1 or 0)]
end
function M.masteryOpen(st)
    return require("hero_main_task").claimed(st,rule.task)
end
function M.masteryPlan(r,balance)
    local start=r.masterySteps or 0
    local steps,total=start,0
    repeat
        local row=extra.mastery[steps%5+1]
        local level=steps//5+1
        local cost=(row.quadratic*level*level+999)//1000+row.linear*level+row.base
        if total+cost>balance and steps>start then break end
        total=total+cost
        steps=steps+1
    until r.quickMastery~=1 or total>=balance
    return steps,total
end
function M.masteryAttrs(r)
    local steps,attrs=r.masterySteps or 0,{}
    for i,row in ipairs(extra.mastery) do
        local level=steps//5+(i<=steps%5 and 1 or 0)
        if level>0 then attrs[#attrs+1]={type=row.stat,up=0,scale=row.scale*level} end
        local buff=M.buff(r,i)
        if buff then
            for _,a in ipairs(buff.attrs) do
                attrs[#attrs+1]={type=a[1],up=a[2],scale=a[3],res=a[4],arg=a[5]}
            end
        end
    end
    return attrs
end
function M.full(m)
    return not levels[cfg.marks[m.id].levelGroup][m.level+1]
end
function M.upgradePlan(m,quick)
    local list=levels[cfg.marks[m.id].levelGroup]
    local lv,total=m.level,0
    while list[lv+1] do
        total=total+list[lv].cost[2]
        lv=lv+1
        if not quick or #list[lv].elements>0 then break end
    end
    return lv,total
end
function M.entry(v,a)
    local function value(range)
        if #range==0 then return 0 end
        return range[1]+((range[2]-range[1])*v.ratio+5000)//10000
    end
    return {type=a[1],up=value(a[2]),scale=value(a[3]),arg=a[5]}
end
-- 基金红点也读取发布后的十进制字符串快照，只统计已装配的铭印。
function M.energy(r)
    local n=0
    for _,m in ipairs(r.marks or {}) do
        local def=cfg.marks[tonumber(m.id)]
        if (r.markSlots or {})[tostring(def.slot)]==m.uid then
            for _,a in ipairs(levels[def.levelGroup][tonumber(m.level)].attrs) do
                if a[1]==129 then n=n+a[2] end
            end
        end
    end
    return n
end
function M.effects(r)
    local attrs,skills,count={},{},{}
    for _,m in ipairs(r.marks or {}) do
        if M.equipped(r,m) then
            local def=cfg.marks[m.id]
            if def.skill>0 and cfg.markSkills[def.skill].applicable==1 then skills[def.skill]=true end
            for _,id in ipairs(m.elements) do count[id]=(count[id] or 0)+1 end
            for _,a in ipairs(M.level(m).attrs) do
                if a[1]~=129 then attrs[#attrs+1]={type=a[1],up=a[2],scale=a[3],arg=a[5]} end
            end
            for _,v in ipairs(m.entries) do
                for _,a in ipairs(cfg.entries[v.id].values) do
                    attrs[#attrs+1]=M.entry(v,a)
                end
            end
        end
    end
    for _,row in ipairs(cfg.resonance) do
        if row.skill>0 and (count[row.element] or 0)>=row.threshold then skills[row.skill]=true end
    end
    for k in pairs(skills)do
        for _,v in ipairs(cfg.markSkills[k].attrs)do
            attrs[#attrs+1]={type=v[1],up=v[2],scale=v[3],arg=v[4]}
        end
    end
    for _,a in ipairs(M.masteryAttrs(r)) do attrs[#attrs+1]=a end
    return M.energy(r),attrs,skills,count
end
local ops={wearMark=1,upgradeMark=1,recycleMark=0,lockMark=0,batchMark=0,expandMark=0,readMark=0,
    claimMark=0,quickMark=0,quickMastery=0,upgradeMastery=1,learnMastery=1,swapMark=0,fuseMark=0}
function M.isOp(op) return ops[op]~=nil end
function M.changesStats(op) return ops[op]==1 end
function M.recycle(r,selected)
    local ids,total,count={},0,0
    for _,row in ipairs(selected) do
        assert(not ids[row.uid],"重复选择铭印")
        ids[row.uid]=row.previous
    end
    for _,m in ipairs(r.marks) do
        if ids[m.uid] then
            assert(ids[m.uid]==m.level,"铭印已变化")
            assert(not m.locked and not M.equipped(r,m),"锁定或装配中的铭印不可分解")
            local cost=cfg.marks[m.id].recycle
            assert(cost[1]==rule.material,"分解道具不一致")
            total,count=total+cost[2],count+1
        end
    end
    assert(count>0 and count==#selected,"请重新选择铭印")
    return total,ids
end
function M.materials(dew)
    return dew*rebuild.sandPerDew,dew*rebuild.stonesPerDew
end
function M.rank(r)
    local xp=r.fusionExp or 0
    for i,row in ipairs(extra.fusion) do
        if row.need==0 then return i,0,0 end
        if xp<row.need then return i,xp,row.need end
        xp=xp-row.need
    end
end
function M.eligible(r,m)
    return m and not m.locked and not M.equipped(r,m) and cfg.marks[m.id].quality==4 and M.full(m)
end
function M.quote(r,first,entry)
    local rank=extra.fusion[M.rank(r)]
    local high=entry and mythic[entry.id]
    local cost=first and cfg.marks[first.id].slot==0 and rebuild.coreCost or rebuild.fusionCost
    local chance=high and rebuild.mythicBase+rank.mythic or rebuild.normalBase+rank.normal
    return cost,chance,high
end
local function reconstruct(st,req,change)
    local r=st.gear.rift
    local a=M.find(r,req.first)
    local b,index=M.find(r,req.second)
    assert(req.previous==st.sequence.gear-1,"铭印已变化，请重新确认")
    assert(a and b and a~=b and M.eligible(r,a) and M.eligible(r,b),"请选择两枚未锁定、未装配的满级神话铭印")
    local out={}
    local dew
    if req.op=="swapMark" then
        assert((r.markSand or 0)>=rebuild.swapCost,"置换砂不足")
        r.markSand=r.markSand-rebuild.swapCost
        a.entries,b.entries=b.entries,a.entries
        dew=rebuild.swapCost//rebuild.sandPerDew
        out.swapped=true
    else
        local entry=b.entries[req.affix]
        assert(entry and #a.entries>0,"请选择转移词条")
        local cost,chance=M.quote(r,a,entry)
        assert((r.fusionStones or 0)>=cost,"融合石不足")
        local rng=random(st.random.mark or st.random.riftSeason or st.random.gear)
        out.fused=rng:nextInt(10000)<chance
        if out.fused then
            local target
            for i,v in ipairs(a.entries) do if v.id==entry.id then target=i;break end end
            target=target or rng:nextInt(#a.entries)+1
            out.replaced=a.entries[target]
            a.entries[target]=entry
            out.transferred=entry
        end
        st.random.mark=rng.state
        r.fusionStones=r.fusionStones-cost
        r.fusionExp=(r.fusionExp or 0)+cost
        dew=cost//rebuild.stonesPerDew
        table.remove(r.marks,index)
    end
    out.mastery=dew//rule.unit*rule.gain
    change(st,rule.exp,out.mastery)
    return st,out
end
function M.apply(st,req,change)
    local r=st.gear.rift
    local op=req.op
    if op=="swapMark" or op=="fuseMark" then
        return reconstruct(st,req,change)
    elseif op=="quickMark" or op=="quickMastery" then
        assert((r[op] or 0)==req.previous,"设置已变化")
        r[op]=1-req.previous
        return st,{}
    elseif op=="expandMark" then
        local tier=r.markBagTier or 1
        local row=extra.capacity[tier+1]
        assert(row and tier==req.previous,"容量已变化")
        assert((st.items[tostring(row.item)] or 0)>=row.cost,"金锭不足")
        change(st,row.item,-row.cost)
        r.markBagTier=tier+1
        return st,{}
    elseif op=="claimMark" then
        local key=tostring(req.id)
        assert(r.markBook and r.markBook[key]==1,"暂无可领图鉴奖励")
        local id,n=table.unpack(extra.book[req.id].reward)
        change(st,id,n)
        r.markBook[key]=2
        return st,{grants={{itemId=id,count=n}}}
    elseif op=="upgradeMastery" or op=="learnMastery" then
        assert(M.masteryOpen(st),"请先完成主线任务开启铭印专精")
        local steps=r.masterySteps or 0
        if op=="upgradeMastery" then
            local balance=st.items[tostring(rule.exp)] or 0
            local target,cost=M.masteryPlan(r,balance)
            assert(req.previous==steps and req.target==target,"专精进度已变化")
            assert(balance>=cost,"熟练度不足")
            change(st,rule.exp,-cost)
            r.masterySteps=target
        else
            local row=M.buff(r,req.group,true)
            assert(row and req.id==row.id and steps//5>=row.limit,"铭印专精等级不足")
            r.markBuffs=r.markBuffs or {}
            r.markBuffs[tostring(req.group)]=row.level
        end
        return st,{}
    elseif op=="batchMark" or op=="recycleMark" then
        local total,ids=M.recycle(r,op=="batchMark" and req.selected or {req})
        assert(not req.total or total==req.total,"返还数量已变化")
        local keep={}
        for _,m in ipairs(r.marks) do if not ids[m.uid] then keep[#keep+1]=m end end
        r.marks=keep
        change(st,rule.material,total)
        local sand,stones=M.materials(total)
        r.markSand=(r.markSand or 0)+sand
        r.fusionStones=(r.fusionStones or 0)+stones
        return st,{grants={{itemId=rule.material,count=total}},sand=sand,stones=stones}
    end
    local m=M.find(r,req.uid)
    assert(m and m.level==req.previous,"铭印已变化")
    local def=cfg.marks[m.id]
    local slot=tostring(def.slot)
    if op=="readMark" then
        m.unread=nil
    elseif op=="lockMark" then
        assert((m.locked or 0)==req.lock,"锁定状态已变化")
        m.locked=not m.locked and 1 or nil
    elseif req.op=="wearMark" then
        assert(r.cleared>=cap.unlock[def.slot+1],"槽位尚未开放")
        r.markSlots=r.markSlots or {}
        assert((r.markSlots[slot] or 0)==req.worn,"已装备铭印发生变化")
        if r.markSlots[slot]==m.uid then r.markSlots[slot]=nil else r.markSlots[slot]=m.uid end
    elseif req.op=="upgradeMark" then
        assert(levels[def.levelGroup][m.level+1],"铭印已满级")
        local target,total=M.upgradePlan(m,req.target and r.quickMark==1)
        assert(not req.target or req.target==target,"强化目标已变化")
        local id=M.level(m).cost[1]
        assert((st.items[tostring(id)] or 0)>=total,"甘露不足")
        change(st,id,-total)
        if def.quality>=rule.quality and id==rule.material then
            change(st,rule.exp,total//rule.unit*rule.gain)
        end
        local rng=random(st.random.mark or st.random.riftSeason or st.random.gear)
        while m.level<target do
            m.level=m.level+1
            roll(m,rng)
        end
        st.random.mark=rng.state
    else error("铭印操作无效") end
    return st,{}
end
return M
