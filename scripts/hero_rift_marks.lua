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
    return m.uid
end
function M.grant(st,g,stream)
    local r=st.gear.rift
    r.marks=r.marks or {}
    assert(#r.marks+g.count<=cap.marks,"铭印背包已满，请先分解")
    local rng=random(st.random[stream])
    g.markIds={}
    for i=1,g.count do g.markIds[i]=add(r,g.itemId,rng) end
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
    local seen={}
    for _,m in ipairs(r.marks) do
        assert(m.uid>0 and m.uid<=r.serial and not seen[m.uid] and cfg.marks[m.id],"铭印实例无效")
        M.level(m)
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
function M.effects(r)
    local attrs,skills,count,energy={},{},{},0
    for _,m in ipairs(r.marks or {}) do
        if M.equipped(r,m) then
            local def=cfg.marks[m.id]
            if def.skill>0 and cfg.markSkills[def.skill].applicable==1 then skills[def.skill]=true end
            for _,id in ipairs(m.elements) do count[id]=(count[id] or 0)+1 end
            for _,a in ipairs(M.level(m).attrs) do
                if a[1]==129 then energy=energy+a[2]
                else attrs[#attrs+1]={type=a[1],up=a[2],scale=a[3],arg=a[5]} end
            end
            for _,v in ipairs(m.entries) do
                for _,a in ipairs(cfg.entries[v.id].values) do
                    local function value(range)
                        if #range==0 then return 0 end
                        return range[1]+((range[2]-range[1])*v.ratio+5000)//10000
                    end
                    attrs[#attrs+1]={type=a[1],up=value(a[2]),scale=value(a[3]),arg=a[5]}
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
    return energy,attrs,skills
end
function M.apply(st,req,change)
    local r=st.gear.rift
    local m,i=M.find(r,req.uid)
    assert(m and m.level==req.previous,"铭印已变化")
    local def=cfg.marks[m.id]
    local slot=tostring(def.slot)
    if req.op=="wearMark" then
        assert(r.cleared>=cap.unlock[def.slot+1],"槽位尚未开放")
        r.markSlots=r.markSlots or {}
        assert((r.markSlots[slot] or 0)==req.worn,"已装备铭印发生变化")
        if r.markSlots[slot]==m.uid then r.markSlots[slot]=nil else r.markSlots[slot]=m.uid end
    elseif req.op=="upgradeMark" then
        assert(levels[def.levelGroup][m.level+1],"铭印已满级")
        local cost=M.level(m).cost
        change(st,cost[1],-cost[2])
        local rng=random(st.random.mark or st.random.riftSeason or st.random.gear)
        m.level=m.level+1
        roll(m,rng)
        st.random.mark=rng.state
    elseif req.op=="recycleMark" then
        assert(not M.equipped(r,m),"请先卸下铭印")
        local cost=def.recycle
        table.remove(r.marks,i)
        change(st,cost[1],cost[2])
        return st,{grants={{itemId=cost[1],count=cost[2]}}}
    else error("铭印操作无效") end
    return st,{}
end
return M
