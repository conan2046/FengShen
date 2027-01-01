-- 骑装物品按实例保存。用字符串键兼容资源段序列化，槽位只记录实例号。
local cfg=require("hero_trinket_config")
local rng=require("hero_random")
local T={cfg=cfg,limit=400}
local function choose(random,rows,allowed)
    local sum=0
    for _,v in ipairs(rows) do if not allowed or allowed(v[1]) then sum=sum+v[2] end end
    local p=random:nextInt(sum)
    for _,v in ipairs(rows) do
        if not allowed or allowed(v[1]) then
            p=p-v[2]
            if p<0 then return v[1] end
        end
    end
end
local function period(st,day)
    if day and st.gear.rift then
        local d=require("hero_rift").seasonAge(st,day)-1
        for i=#cfg.periods,1,-1 do if d>=cfg.periods[i].startDay then return i end end
    end
    return 1
end
local function roll(v,random)
    local def=cfg.items[v.id]
    local seen,num={},0
    local limit=def.limits[v.period]
    for _,skill in ipairs(v.skills) do
        seen[skill.id]=true
        if cfg.skills[skill.id].grade==limit[1] then num=num+1 end
    end
    local id=choose(random,cfg.pools[def.groups[v.period]].pool,function(k)
        return not seen[k] and (num<limit[2] or cfg.skills[k].grade~=limit[1])
    end)
    v.skills[#v.skills+1]={id=id,level=choose(random,cfg.skills[id].levels)}
end
local function identify(v,random)
    assert(v.identified==0,"骑装已鉴定")
    local weights={}
    for i,w in ipairs(cfg.items[v.id].weights[v.period]) do weights[i]={i,w} end
    for _=1,choose(random,weights) do roll(v,random) end
    v.identified=1
end
local function create(m,id,random,stage,known)
    m.serial=(m.serial or 0)+1
    m.trinkets=m.trinkets or {}
    local v={id=id,uid=m.serial,star=0,skills={},period=stage,identified=0}
    if known or cfg.items[id].identified==1 then identify(v,random) end
    m.trinkets[tostring(v.uid)]=v
    return v.uid
end
function T.grant(st,id,n,day)
    local m=st.gear.mount or {level=0,exp=0,riding=0,stars={}}
    st.gear.mount=m
    local random=rng(st.random.trinket or st.random.gear)
    local stage=period(st,day)
    for _=1,n do create(m,id,random,stage) end
    st.random.trinket=random.state
end
function T.migrate(st)
    local m=st.gear.mount
    if m and m.slots and not m.trinkets then
        local random=rng(st.random.trinket or st.random.gear)
        for i=1,4 do
            local k=tostring(i)
            if m.slots[k] then m.slots[k]=create(m,m.slots[k],random,1,true) end
        end
        st.random.trinket=random.state
    end
    local ids={}
    for k,n in pairs(st.items) do
        if n>0 and cfg.items[tonumber(k)] then ids[#ids+1]=tonumber(k) end
    end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local key=tostring(id)
        T.grant(st,id,st.items[key])
        st.items[key]=nil
    end
end
local function find(m,uid)
    return assert(m.trinkets and m.trinkets[tostring(uid)],"骑装已变化")
end
local function wearing(m,v)
    return (m.slots or {})[tostring(cfg.items[v.id].slot)]==v.uid
end
local eligible={}
local function inPool(group,id)
    if not eligible[group] then
        local index={}
        for _,r in ipairs(cfg.pools[group].pool) do index[r[1]]=true end
        eligible[group]=index
    end
    return eligible[group][id]
end
function T.validate(m,levels)
    assert(math.tointeger(m.serial) and m.serial>=0,"骑装序号无效")
    for k,v in pairs(m.trinkets) do
        local def=assert(cfg.items[v.id],"无效骑装")
        assert(k==tostring(v.uid) and v.uid>0 and v.uid<=m.serial and cfg.periods[v.period],"骑装编号无效")
        assert((not v.locked or v.locked==1) and v.star>=0 and v.star<=def.maxStar,"骑装状态无效")
        assert(v.identified==1 and #v.skills>v.star and #v.skills<=#def.weights[v.period]+v.star
            or v.identified==0 and def.identified==0 and #v.skills==0 and v.star==0,"鉴定状态无效")
        local seen,num,limit={},0,def.limits[v.period]
        for _,s in ipairs(v.skills) do
            local skill=cfg.skills[s.id]
            assert(not seen[s.id] and inPool(def.groups[v.period],s.id) and skill.levels[1][1]==s.level,"骑装技能无效")
            if skill.grade==limit[1] then num=num+1 end
            seen[s.id]=true
        end
        assert(num<=limit[2],"骑装技能超限")
    end
    for key,uid in pairs(m.slots or {}) do
        local v=find(m,uid)
        local i=cfg.items[v.id].slot
        assert(v.identified==1 and key==tostring(i) and m.level>=levels[i],"骑装槽位无效")
    end
end
function T.row(v)
    local id=tonumber(v.id)
    local def=cfg.items[id]
    return {id=id,uid=tonumber(v.uid),part=def.slot,count=1,quality=def.grade,star=tonumber(v.star),skills=v.skills,
        name=require("hero_resources").item(id).nameCN,locked=tonumber(v.locked),identified=tonumber(v.identified)}
end
function T.bag(st,part)
    local m=st.gear.mount or {}
    local rows,total={},0
    for _,v in pairs(m.trinkets or {}) do
        total=total+1
        if not wearing(m,v) and (not part or cfg.items[v.id].slot==part) then rows[#rows+1]=T.row(v) end
    end
    table.sort(rows,function(a,b)
        if a.quality~=b.quality then return a.quality>b.quality end
        if a.id~=b.id then return a.id<b.id end
        return a.uid<b.uid
    end)
    return rows,total
end
function T.refund(v)
    local r=cfg.returns[cfg.items[v.id].grade]
    local spent=0
    for i=1,v.star do spent=spent+cfg.stars[i].cost end
    return r.food,r.count,r.star+spent*r.refund//10000
end
function T.apply(st,m,req,change,result,levels)
    local random=rng(st.random.trinket or st.random.gear)
    if req.op=="openBox" then
        local box=assert(cfg.boxes[req.item],"骑装箱无效")
        local _,n=T.bag(st)
        assert(n<T.limit,"骑装背包已满，请先分解")
        assert((st.items[tostring(req.item)] or 0)>0,"骑装箱不足")
        change(st,req.item,-1)
        local id=choose(random,box.pool)
        result.uid=create(m,id,random,period(st,req.day))
        result.grants={{itemId=id,count=1}}
    elseif req.op=="salvage" then
        local sum,seen={},{}
        assert(#req.uids>0,"请选择骑装")
        for _,uid in ipairs(req.uids) do
            local v=find(m,uid)
            assert(not seen[uid] and not wearing(m,v) and not v.locked and v.identified==1,"骑装无法分解")
            assert(cfg.items[v.id].grade<6 or #req.uids==1 and req.star==v.star,"神品骑装须单件确认")
            local item,n,stars=T.refund(v)
            sum[item]=(sum[item] or 0)+n
            sum[1606]=(sum[1606] or 0)+stars
            seen[uid]=true
        end
        result.grants={}
        for _,id in ipairs({1601,1602,1603,1606}) do
            if (sum[id] or 0)>0 then
                change(st,id,sum[id])
                table.insert(result.grants,{itemId=id,count=sum[id]})
            end
        end
        for uid in pairs(seen) do m.trinkets[tostring(uid)]=nil end
    else
        local v=find(m,req.uid)
        local def=cfg.items[v.id]
        local k=tostring(def.slot)
        m.slots=m.slots or {}
        if req.op=="identify" then identify(v,random)
        elseif req.op=="lockGear" then
            assert((v.locked or 0)==req.previous,"锁定已变化")
            if v.locked then v.locked=nil else v.locked=1 end
        elseif req.op=="raise" then
            assert(v.identified==1 and v.star==req.star and v.star<def.maxStar,"星级已变化")
            local n=cfg.stars[v.star+1].cost
            assert((st.items["1606"] or 0)>=n,"神品骑装星不足")
            change(st,1606,-n)
            v.star=v.star+1
            roll(v,random)
        elseif req.op=="wear" then
            assert(m.level>=levels[def.slot] and v.identified==1,"未解锁或未鉴定")
            assert((m.slots[k] or 0)==req.previous and not wearing(m,v),"骑装已变化")
            m.slots[k]=v.uid
        elseif req.op=="takeOff" then
            assert(wearing(m,v),"骑装已变化")
            m.slots[k]=nil
        else error("未知骑装操作") end
    end
    st.random.trinket=random.state
end

local function value(a,n)
    return a and a[4] and a[4]+n*a[3] or 0
end
-- 详情按原始技能属性分栏，战斗才展开被动作用域。
local function eachAttr(def,n,base,extra)
    for _,v in ipairs(def.attrs) do
        base(v[1],value(v[3],n),value(v[4],n))
    end
    for _,v in ipairs(def.extra or {}) do
        if n>=v[1] then extra(v[2],v[3],v[4]) end
    end
end
function T.skillAttributes(slots)
    local function group()
        local rows,byType={},{}
        local function add(k,up,scale)
            local def=require("hero_attributes").definition(k)
            if def.isView~=1 then return end
            local row=byType[k]
            if not row then
                row={def=def,up=0,scale=0}
                rows[#rows+1],byType[k]=row,row
            end
            row.up,row.scale=row.up+up,row.scale+scale
        end
        return rows,add
    end
    local base,addBase=group()
    local extra,addExtra=group()
    for i=1,4 do
        for _,s in ipairs(slots[i] and slots[i].skills or {}) do
            eachAttr(cfg.skills[s.id],s.level,addBase,addExtra)
        end
    end
    return base,extra
end
-- 先解析作用域被动，再参与角色属性合并，防止重复应用同一条加成。
local function resolve(def,n,arena,emit)
    eachAttr(def,n,function(key,up,scale)
        if key==145 then
            local p=def.passive
            local dest=cfg.passives[p][arena and "arena" or "pve"]
            if dest< -1 then scale,up,dest=up,0,-dest end
            emit(dest,up,scale,p)
        elseif key~=147 then emit(key,up,scale,0) end
    end,function(k,up,scale) emit(k,up,scale,0) end)
end
function T.attributes(m,arena,attrs)
    local combat={riding=m.riding,entry={},assist={},protect={}}
    local function emit(k,up,scale,p)
        -- 161001 仅作用于下马技能的强化乘区。当前两只的入场均为真实伤害，原版不读取该乘区。
        if p>=161100 then
            local group=p>=161200 and combat.assist or combat.entry
            group[#group+1]={type=k,up=up,scale=scale,id=p}
        elseif k==-1 then combat.protect[p]=(combat.protect[p] or 0)+up
        elseif k==132 or k==133 then combat[tostring(k)]=(combat[tostring(k)] or 0)+up
        elseif k>0 then attrs[#attrs+1]={type=k,up=up,scale=scale} end
    end
    for i=1,4 do
        local uid=m.slots[tostring(i)]
        if uid then
            local v=find(m,uid)
            resolve(cfg.items[v.id],v.star,arena,emit)
            for _,s in ipairs(v.skills) do resolve(cfg.skills[s.id],s.level,arena,emit) end
        end
    end
    return combat
end
local names={[-1]="护主",[89]="灵宠增伤",[90]="灵宠减伤",[132]="伤害强化",[133]="伤害减免",[177]="坐骑增伤",[178]="坐骑减伤",[181]="坐骑暴伤",[182]="坐骑暴抗",[183]="坐骑守御"}
function T.extra(row)
    local up,down=0,0
    for _,s in ipairs(row.skills) do
        for _,v in ipairs(cfg.skills[s.id].extra or {}) do
            if s.level>=v[1] then
                if v[2]==179 then up=up+v[3] end
                if v[2]==180 then down=down+v[3] end
            end
        end
    end
    if up+down>0 then return ("额外骑装增伤 +%g%%    减伤 +%g%%"):format(up/100,down/100) end
end
function T.describe(def,n)
    local function label(arena)
        local word
        resolve(def,n,arena,function(k,up,scale,p)
            if k==174 or k==179 or k==180 or word then return end
            local name=names[k] or def.name or ""
            if p==161001 then word=("下马强化 +%g%%（真伤不受益）"):format(up/100);return end
            if k==0 and p<161100 then return end
            local prefix=p>=161200 and "助战后 " or p>=161100 and "下马后 " or ""
            local percent=scale~=0 or not (k==4 or k==5 or k==6)
            word=prefix..name.." +"..(percent and ("%g%%"):format((scale~=0 and scale or up)/100) or tostring(up))
        end)
        return word
    end
    local normal,arena=label(false),label(true)
    if normal==arena then return normal or def.name end
    return (normal and "冒险 "..normal or "")..(normal and arena and "  ·  " or "")..(arena and "擂台 "..arena or "")
end
return T
