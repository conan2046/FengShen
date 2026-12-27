-- 神通主线分组。存档只记录选择，开放、等级与可用点数以当前角色为准。
local C=require("hero_skill_config")
local M={cfg=C,byId={}}
for _,list in ipairs({C.active,C.passive}) do
    for _,s in ipairs(list) do M.byId[s.id]=s end
end

function M.total(level)
    return level<C.peak and 0 or C.initial+(level-C.peak)*C.step
end

function M.value(row,count)
    local n=row.amount*count
    if row.percent==1 then return string.format("%g%%",n/100) end
    return tostring(n)
end

local enhanced,unlock,boost={},{},{}
for id,e in pairs(C.effects) do if e.original~=id then enhanced[e.original]=id end end
for level,row in ipairs(C.artifact) do
    if row.unlock>0 then unlock[4]=level end
    if row.enhance>0 then boost[row.enhance]=level end
end
function M.artifact(st)
    local level=tonumber(st.skills and st.skills.artifact) or 0
    local remaining=require("hero_main_task").remaining(st,C.artifactTask)
    return level,C.artifact[level+1],remaining==0,remaining
end
function M.slot(st,i)
    local lv=M.artifact(st)
    local gate=i==4 and C.fourthLevel or C.gates[i]
    local need=unlock[i] and lv<unlock[i] and unlock[i] or nil
    return gate and tonumber(st.actor.level)>=gate and not need,boost[i] and lv>=boost[i],need,gate
end
function M.passiveValue(s,st,slot,panel)
    local up=false
    if st then up=select(2,M.slot(st,slot)) end
    local e=C.effects[up and enhanced[s.id] or s.id]
    local level=1+(panel and require("hero_attributes").get(panel,147,s.id) or 0)
    return require("hero_math").pow(e.params,level),e,level
end
function M.passiveText(s,st,slot,panel)
    local value,e,level=M.passiveValue(s,st,slot,panel)
    local text=s.desc:gsub("{0}",function() return string.format("%g%%",value/100) end)
    if s.id==1004 or s.id==1008 then
        text=text:gsub("低于%d+%%",function()return string.format("不高于%g%%",e.threshold/100)end)
    elseif s.id==1003 then text=text:gsub("持续%d+秒",string.format("持续%g秒",e.duration/1000)) end
    return text,level
end
function M.artifactAttributes(st)
    local level=M.artifact(st)
    local rows,byType={},{}
    for i=1,level do
        for _,a in ipairs(C.artifact[i].attrs) do
            local r=byType[a[1]]
            if not r then
                r={type=a[1],up=0,scale=0}
                byType[a[1]]=r
                rows[#rows+1]=r
            end
            r.up,r.scale=r.up+a[2],r.scale+a[3]
        end
    end
    return rows
end

-- 普通与被动共享实例和槽位，147 只汇入一次。
function M.powerAttributes(st,scoring)
    return require("hero_spirit").attributes(st,scoring)
end
function M.powers(st)
    local list={}
    for _,p in ipairs(st.powers and st.powers.list or {}) do
        for i=1,require("hero_forge").available(p) do
            local v=require("hero_forge").entry(p,i)
            local s=M.byId[tonumber(v.arg)]
            if tonumber(v.type)==147 and s and not s.slot then
                local slot=tostring(p.type)
                list[#list+1]={slot=slot,id=tonumber(p.uid),name=s.name,bonus=tonumber(v.up),
                    on=tonumber(st.skills and st.skills.powerSlots and st.skills.powerSlots[slot])==tonumber(p.uid)}
            end
        end
    end
    return list
end

local function countPoints(level,points)
    local spent=0
    for key,n in pairs(points) do
        local r=C.points[tonumber(key)]
        assert(r and tostring(r.id)==key and type(n)=="number" and math.tointeger(n)
            and n>=0 and (r.limit==0 or n<=r.limit),"悟道分配无效")
        assert(n<=M.total(level)-spent,"悟道点不足")
        spent=spent+n
    end
    return spent
end

function M.validate(st)
    local a,x=st.actor,st.skills
    if not x then assert(not st.sequence.skills,"缺少神通记录");return end
    assert(a and a.profession==C.job and a.level>=C.level and st.sequence.skills>0,"神通未开放")
    local used={}
    if x.artifact then
        assert(math.tointeger(x.artifact) and C.artifact[x.artifact] and select(3,M.artifact(st)),"神器等级无效")
    end
    if x.powerSlots then
        local valid={}
        for _,p in ipairs(M.powers(st)) do if p.on then valid[p.slot]=true end end
        for _,p in ipairs(st.powers and st.powers.list or {}) do
            local slot=tostring(p.type)
            if x.powerSlots[slot]==p.uid and require("hero_spirit").cfg.items[p.id] then valid[slot]=true end
        end
        for k in pairs(x.powerSlots) do assert(valid[k],"器灵槽位无效") end
    end
    for key,id in pairs(x.active) do
        local s=M.byId[id]
        assert(s and s.slot and tostring(s.slot)==key and s.level<=a.level,"主动神通无效")
    end
    for key,id in pairs(x.passive) do
        local slot=tonumber(key)
        local s=M.byId[id]
        assert(slot and key==tostring(slot) and M.slot(st,slot)
            and s and not s.slot and a.level>=s.level and not used[id],"被动神通无效")
        used[id]=true
    end
    countPoints(a.level,x.points)
    if x.plans then require("hero_skill_plans").validate(x.plans) end
    require("hero_rune").validate(st)
end

-- 读取时兼容保存层的十进制字符串。未选择的组不自动占位。
function M.read(st)
    local level=tonumber(st.actor.level)
    local x=st.skills or {}
    local remaining=require("hero_rune").tasksRemaining(st)
    local view={level=level,active={},passive={},points={},total=M.total(level),
        runeOpen=remaining==0,runeTasksRemaining=remaining}
    for _,k in ipairs({"active","passive","points"}) do
        for key,n in pairs(x[k] or {}) do view[k][key]=tonumber(n) end
    end
    view.left=view.total-countPoints(level,view.points)
    return view
end

function M.apply(st,request,change)
    local a=st.actor
    assert(a.profession==C.job and a.level>=C.level,"神通未开放")
    local x=st.skills or {active={},passive={},points={}}
    local key=tostring(request.slot)
    if request.action=="plan" then
        st.skills=x
        require("hero_skill_plans").change(st,request)
    elseif request.action=="active" then
        local s=assert(M.byId[request.id],"未知神通")
        assert(s.slot and s.slot==request.slot and a.level>=s.level,"神通尚未解锁")
        x.active[key]=s.id
    elseif request.action=="passiveLoadout" then
        -- 只校验最终整组，允许在同一次确认里交换两个槽位。资源事务失败时丢弃草稿。
        assert(request.previous==st.sequence.skills-1,"神通状态已变化，请重新打开")
        x.passive={}
        for k,id in pairs(request.slots) do
            assert(type(k)=="string" and k:match("^[1-4]$") and type(id)=="number","被动槽无效")
            x.passive[k]=id
        end
        -- 神通界面只允许操作带被动加级的器灵，不能借草稿重排普通槽。
        local allowed={}
        for _,p in ipairs(M.powers(st)) do allowed[p.id]=p.slot end
        for k,id in pairs(request.powers) do
            assert((x.powerSlots or {})[k]==id or allowed[id]==k,"请在洞府装配器灵")
        end
        for k,id in pairs(x.powerSlots or {}) do
            assert(allowed[id] or request.powers[k],"普通器灵不能在此卸下")
        end
        x.powerSlots=nil
        for k,id in pairs(request.powers) do
            assert(type(id)=="number","被动器灵无效")
            x.powerSlots=x.powerSlots or {}
            x.powerSlots[k]=id
        end
        for k in pairs(request.read) do
            local s=M.byId[tonumber(k)]
            assert(s and not s.slot and s.level<=a.level,"被动尚未解锁")
            x.read=x.read or {}
            x.read[k]=1
        end
    elseif request.action=="passive" then
        assert(M.slot(st,request.slot),"被动槽尚未解锁")
        if request.id==0 then x.passive[key]=nil
        else
            local s=assert(M.byId[request.id],"未知神通")
            assert(not s.slot and a.level>=s.level,"被动尚未解锁")
            x.passive[key]=s.id
            x.read=x.read or {}
            x.read[tostring(s.id)]=1
        end
    elseif request.action=="artifact" then
        local lv,row,open=M.artifact(st)
        assert(open and row and lv==request.level,"神器未开放、已满级或等级已变化")
        assert((st.items[tostring(row.item)] or 0)>=row.count,"悟道晶不足")
        change(st,row.item,-row.count)
        x.artifact=lv+1
    elseif request.action=="artifactExchange" then
        local lv,row,open=M.artifact(st)
        local deal,n=C.artifactExchange,request.count
        assert(open and row and lv==request.level and deal.item==row.item,"神器状态已变化")
        assert(type(n)=="number" and math.tointeger(n) and n>0,"兑换数量无效")
        assert(n<=(st.items[tostring(deal.cost)] or 0)//deal.price,"天工神心不足")
        change(st,deal.cost,-n*deal.price)
        change(st,deal.item,n)
    elseif request.action=="passivePower" then
        local match
        for _,p in ipairs(M.powers(st)) do if p.id==request.uid then match=p;break end end
        assert(match and request.remove==match.on,"器灵状态已变化")
        x.powerSlots=x.powerSlots or {}
        if match.on then x.powerSlots[match.slot]=nil else x.powerSlots[match.slot]=match.id end
        if not next(x.powerSlots) then x.powerSlots=nil end
    elseif request.action=="points" then
        assert(a.level>=C.peak,"悟道未开放")
        countPoints(a.level,request.points)
        x.points={}
        for id,n in pairs(request.points) do if n>0 then x.points[id]=n end end
    else
        st.skills=x
        local result=require("hero_rune").apply(st,request,change)
        M.validate(st)
        return result
    end
    st.skills=x
    M.validate(st)
    return {action=request.action}
end

function M.attributes(st)
    local rows={}
    for _,r in ipairs(C.points) do
        local n=st.skills and st.skills.points[tostring(r.id)] or 0
        if n>0 then rows[#rows+1]={type=r.attr,up=r.amount*n} end
    end
    return rows
end

return M
