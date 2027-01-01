-- 主线装备宝石。孔位随装备栏保留，背包与掉落、任务共用资源账本。
local cfg=require("hero_gem_config")
local icons=require("equipment_icons")
local G={cfg=cfg,slots={},bySlot={},types={},attrs={}}
local holes={}
for kind,s in ipairs(cfg.series) do
    G.slots[s.order]=s
    G.bySlot[s.slot]=s
    G.types[s.slot]=kind
    if kind==s.source then G.attrs[#G.attrs+1]=s end
    for pos=1,3 do holes[tostring(kind*100+pos)]={spec=s,pos=pos} end
end

function G.open(st)
    return require("hero_main_task").claimed(st,cfg.task)
end
function G.hint(st)
    return require("hero_main_task").stageHint(st,cfg.task)
end
function G.unlocked(st,s,pos)
    return s.holes[pos] and tonumber(st.actor.level)>=s.holes[pos]
end
function G.count(st,id)
    return tonumber(st.items[tostring(id)]) or 0
end
function G.current(st,s,pos)
    local slots=st.gear.gems
    return slots and tonumber(slots[tostring(G.types[s.slot]*100+pos)]) or 0
end
function G.equipped(st)
    local n=0
    for _ in pairs(st.gear.gems or {}) do n=n+1 end
    return n
end
function G.validate(st)
    local g=st.gear
    if g.gemCycle then
        for k,n in pairs(g.gemCycle) do
            assert((k=="attack" or k=="life") and math.tointeger(n) and n>=0 and n<3,"宝石轮换进度无效")
        end
    end
    if not g.gems then return end
    for key,id in pairs(g.gems) do
        local h=holes[key]
        assert(h and h.spec==icons.GemInfo(id) and G.unlocked(st,h.spec,h.pos) and G.open(st),"宝石孔位存档无效")
    end
end

function G.totals(st)
    local totals={}
    for _,id in pairs(st.gear.gems or {}) do
        local s,l=icons.GemInfo(tonumber(id))
        totals[s.attr]=(totals[s.attr] or 0)+s.values[l]
    end
    return totals
end
function G.attributes(st)
    if not st.gear.gems then return end
    local rows,totals={},G.totals(st)
    for _,s in ipairs(G.attrs) do
        if totals[s.attr] then rows[#rows+1]={type=s.attr,up=totals[s.attr]} end
    end
    return rows
end
function G.format(s,value)
    if s.attr>6 then
        local tenths=(value+5)//10
        return string.format("%d",tenths//10)..(tenths%10>0 and "."..(tenths%10) or "").."%"
    end
    local n=tostring(value)
    return (n:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
function G.effect(id)
    local s,l=icons.GemInfo(id)
    return s.label.." +"..G.format(s,s.values[l])
end

-- 只分配秘境随机掉落，沿用原等级、次数和总量，不改变已有随机流或固定任务奖励。
local routes={[301]={"attack",1,9,11},[303]={"life",3,10,12}}
function G.distribute(st,row)
    local r=routes[row.itemId//1000]
    if not r or not icons.GemInfo(row.itemId) then return end
    local g=st.gear
    g.gemCycle=g.gemCycle or {}
    local index=g.gemCycle[r[1]] or 0
    row.itemId=300000+r[2+index]*1000+row.itemId%1000
    g.gemCycle[r[1]]=(index+1)%3
end

function G.bag(st,only)
    local list={}
    for l=20,1,-1 do
        for _,s in ipairs(cfg.series) do
            if not only or only==s then
                local id=icons.GemId(s.slot,l)
                local n=G.count(st,id)
                if n>0 then list[#list+1]={id=id,count=n,level=l,spec=s} end
            end
        end
    end
    return list
end
-- 同一颗库存可用于任一适合的孔，实际镶嵌后再刷新各孔提示。
function G.bestLevel(st,s)
    for level=20,1,-1 do
        if G.count(st,icons.GemId(s.slot,level))>0 then return level end
    end
    return 0
end
function G.suggest(st,s)
    local lowest,pos=G.bestLevel(st,s)
    for j=1,3 do
        if G.unlocked(st,s,j) then
            local level=G.current(st,s,j)%1000
            if level<lowest then lowest,pos=level,j end
        end
    end
    return pos
end
function G.red(st)
    if not G.open(st) then return false end
    for key,n in pairs(st.items) do
        local s,l=icons.GemInfo(tonumber(key))
        if s and tonumber(n)>0 then
            if l<20 and tonumber(n)>=cfg.cost then return true end
            for pos=1,3 do
                if G.unlocked(st,s,pos) and G.current(st,s,pos)%1000<l then return true end
            end
        end
    end
    return false
end

-- 低级到高级连续合成，只返回最终净增加的物品，不将中间产物二次发奖。
function G.plan(st)
    local result={grants={},costs={},times=0,spent=0}
    for _,s in ipairs(cfg.series) do
        local carry=0
        for l=1,20 do
            local id=icons.GemId(s.slot,l)
            local n=G.count(st,id)
            local made=l<20 and (n+carry)//cfg.cost or 0
            local delta=carry-made*cfg.cost
            if delta>0 then
                table.insert(result.grants,{itemId=id,count=delta})
            elseif delta<0 then
                table.insert(result.costs,{itemId=id,count=-delta})
                result.spent=result.spent-delta
            end
            carry=made
            result.times=result.times+made
        end
    end
    table.sort(result.grants,function(a,b)
        local x,y=a.itemId%1000,b.itemId%1000
        if x~=y then return x>y end
        return a.itemId<b.itemId
    end)
    result.gemMerge=true
    return result
end

function G.apply(st,req,change)
    assert(G.open(st),"请先完成宝石开放任务")
    local g=st.gear
    if req.op=="merge" then
        local plan=G.plan(st)
        assert(plan.times>0,"没有可合成的宝石")
        for _,r in ipairs(plan.costs) do change(st,r.itemId,-r.count) end
        for _,r in ipairs(plan.grants) do change(st,r.itemId,r.count) end
        require("hero_seven").record(st,"merge",plan.times)
        return plan
    end
    local s=assert(G.bySlot[req.slot],"部位不存在")
    local pos=assert(math.tointeger(req.pos),"孔位不存在")
    assert(G.unlocked(st,s,pos),"宝石孔尚未开启")
    local id=G.current(st,s,pos)
    assert(id==req.previous,"孔位已变化，请重新选择")
    local new
    if req.op=="remove" then
        assert(id>0,"此孔未镶嵌")
    else
        assert(req.op=="equip" and s==icons.GemInfo(req.id),"宝石部位不符")
        assert(id~=req.id,"已镶嵌相同宝石")
        assert(G.count(st,req.id)>0,"宝石数量不足")
        new=req.id
        change(st,new,-1)
    end
    if id>0 then change(st,id,1) end
    g.gems=g.gems or {}
    g.gems[tostring(G.types[s.slot]*100+pos)]=new
    return {removed=id,installed=new}
end
return G
