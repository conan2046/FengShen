-- 读取活动日期和主线领奖进度。库存由 hero_resources 的事务草稿持有。
local C=require("hero_relic_config")
local P=C.search[1]
local M={cfg=C,rule=P,quality={"灵品","地品","天品","神品"},sorted={},byGrade={{},{},{},{}}}
for _,v in pairs(C.items) do M.sorted[v.rank]=v end
for _,v in ipairs(M.sorted) do table.insert(M.byGrade[v.grade],v) end

-- 共用活动首次自然日和已领奖主线条数。兼容 HUD 字符串档、资源事务的数字草稿。
function M.lock(st)
    local a=st and st.activity
    local age=a and tonumber(a.last)-tonumber(a.start)+1 or 0
    local left=st and st.gear and require("hero_main_task").remaining(st,P.tasks) or P.tasks
    if age<P.openDay then
        return "第 "..P.openDay.." 天",left>0 and "主线领奖 "..P.tasks.." 条" or "开放",left
    end
    if left>0 then return "主线任务","再领奖 "..left.." 条",left end
end
function M.open(st) return M.lock(st)==nil end
function M.lockText(st)
    local a,b=M.lock(st)
    if a then return "封神灵宝 · "..a.." "..b end
end
local zero={level=0,star=0,pieces=0,hits=0}
local function empty()
    return {items={},stories={},essence={},sand=0,day=0,daily=0,freeUsed=0,adUsed=0,total=0,count=1,skip=0}
end
local function date(day)
    local d=assert(tonumber((day:gsub("-",""))),"日期错误")
    assert(d>=20000101 and d<=99991231,"日期错误")
    return d
end
function M.view(st,day)
    local x=st.relic or empty()
    local d=date(day)
    local same=d==x.day
    local used=same and (x.daily or 0) or 0
    local left=same and (x.freeUsed or 0) or 0
    local ads=same and (x.adUsed or 0) or 0
    local capacity=M.open(st) and d>=x.day and P.dailyLimit-used or 0
    local hammers=st.items and tonumber(st.items[tostring(P.hammer)]) or 0
    return x,math.min(capacity,P.daily-left),hammers,math.min(capacity,P.ad-ads),capacity
end
function M.info(x,id) return x.items[tostring(id)] or zero end
function M.story(x,s)
    local current=x.stories[tostring(s.id)] or 0
    local needed=s.stars[current+1]
    local minimum,owned=10,0
    for _,id in ipairs(s.members) do
        local a=M.info(x,id)
        minimum=math.min(minimum,a.star)
        if a.level>0 then owned=owned+1 end
    end
    return current,needed and owned==#s.members and minimum>=needed,owned,needed,minimum
end
function M.cost(x,v,st)
    local a=M.info(x,v.id)
    if a.level==0 then return a.pieces>=P.pieces and M.open(st) end
    local need=C.stars[v.grade].costs[a.star+1]
    local balance=a.star>=P.convertStar and ((x.essence[tostring(v.grade)] or 0)+tonumber((st.items or {})[tostring(P.essenceIds[v.grade])] or 0)) or a.pieces
    local price=a.level<v.maxLevel and C.levels[a.level].costs[v.grade] or nil
    return false,need and balance>=need,price and x.sand>=price,need,price,balance
end
function M.dots(x,st)
    local flags={}
    for id in pairs(x.items) do
        local c,s,l=M.cost(x,C.items[tonumber(id)],st)
        flags[2],flags[3],flags[4]=flags[2] or c,flags[3] or s,flags[4] or l
    end
    for _,s in ipairs(C.stories) do
        if select(2,M.story(x,s)) then flags.story=true;break end
    end
    flags.album=flags[2] or flags[3] or flags[4]
    return flags
end
function M.hint(st,day)
    if not M.open(st) then return false end
    local x,left,hammers,ads,capacity=M.view(st,day)
    if left>0 or ads>0 or capacity>0 and hammers>=P.single then return true end
    local f=M.dots(x,st)
    return f.album or f.story or false
end
-- HUD 收到的是字符串存档。仅解码灵宝段，避免每次刷新重算整份装备和背包。
local last,stamp,available
function M.hasDot(section)
    if not M.open(section) then return false end
    local day=require("hero_gear_battle").day()
    if last~=section or stamp~=day then
        local function decode(x)
            if type(x)~="table" then return tonumber(x) end
            local r={}
            for k,v in pairs(x) do r[k]=decode(v) end
            return r
        end
        available=M.hint({gear=section.gear,activity=section.activity,items=section.items,relic=decode(section.relic)},day)
        last,stamp=section,day
    end
    return available
end
local function valid(n,limit)
    assert(type(n)=="number" and math.tointeger(n) and n>=0 and n<=(limit or 9007199254740991),"灵宝存档数值异常")
end
function M.validate(st)
    local x=assert(st.relic,"灵宝段缺失")
    valid(st.sequence.relic)
    -- 首次操作灵宝前也可能收到材料，外部发奖不占用灵宝操作序号。
    assert(st.sequence.relic>0 or (x.day==0 and x.total==0),"灵宝初始记录异常")
    if x.daily~=nil then
        valid(x.daily,P.dailyLimit);valid(x.freeUsed,P.daily);valid(x.adUsed,P.ad)
        assert(x.freeUsed+x.adUsed<=x.daily and x.daily<=x.total,"灵宝每日计数异常")
    else
        -- 旧版只记录可累积次数。保留库存与总抽数，首次写事务时切到每日独立计数。
        valid(x.last);valid(x.left)
    end
    assert(x.count==1 or x.count==10 or x.count==100,"灵宝偏好异常")
    valid(x.skip,1);valid(x.day,99991231);valid(x.total);valid(x.sand)
    for k,n in pairs(x.essence) do
        assert(k=="1" or k=="2" or k=="3" or k=="4","灵宝精华档位异常")
        valid(n)
    end
    for k,a in pairs(x.items) do
        local v=assert(C.items[tonumber(k)],"灵宝编号异常")
        assert(tostring(v.id)==k,"灵宝键异常")
        valid(a.level,v.maxLevel);valid(a.star,v.maxStar);valid(a.pieces);valid(a.hits,v.passive[1]==0 and v.passive[3] or 0)
        assert((a.level>0 or a.star+a.hits==0) and (a.star<P.convertStar or a.pieces==0),"灵宝状态异常")
    end
    for k,n in pairs(x.stories) do
        local s=assert(C.stories[tonumber(k)],"典故编号异常")
        valid(n,#s.stars)
        assert(k==tostring(s.id) and n>0,"典故档位异常")
        local _,_,owned,_,minimum=M.story(x,s)
        assert(owned==#s.members and minimum>=s.stars[n],"典故未满足")
    end
end
local function polynomial(t,x,k)
    k=k or 1
    return (((t[k] or 0)*x+(t[k+1] or 0))*x+(t[k+2] or 0))*x+(t[k+3] or 0)
end
local function pair(t,a) return polynomial(t,a.level)+polynomial(t,a.star,5) end
function M.attr(row,point)
    return {type=row[1],up=polynomial(row[2],point),scale=polynomial(row[3],point),res=polynomial(row[4],point),arg=row[5]}
end
function M.passive(v,a)
    local p=v.passive
    if p[1]==5 then return nil,pair(p[2],a) end
    local idx=p[1]==0 and 4 or 2
    local n=p[1]==0 and a.hits or 1
    return {type=p[idx],up=pair(p[idx+1],a)*n,scale=pair(p[idx+2],a)*n,res=pair(p[idx+3],a)*n,arg=p[idx+4]}
end
function M.attributes(x)
    local fixed,growth={},{}
    for k,a in pairs(x.items) do
        if a.level>0 then
            local v=C.items[tonumber(k)]
            for _,r in ipairs(v.attrs) do fixed[#fixed+1]=M.attr(r,a.star) end
            growth[#growth+1]=M.passive(v,a)
        end
    end
    for k,n in pairs(x.stories) do
        for _,r in ipairs(C.stories[tonumber(k)].attrs) do fixed[#fixed+1]=M.attr(r,n) end
    end
    return fixed,growth
end
-- 同一结算只调用一次，按本次计入的场次数累加。未合成的不追溯，调用者必须传入事务草稿。
function M.credit(st,mode,count)
    if not st.relic then return end
    for k,a in pairs(st.relic.items) do
        local p=C.items[tonumber(k)].passive
        if a.level>0 and p[1]==0 and p[2]==mode then a.hits=math.min(a.hits+(count or 1),p[3]) end
    end
end
-- 使用正式掉落组的实际权重。普通组包含灵砂，保底组只发残片。
function M.rates(id)
    local weights,total={},0
    for _,r in ipairs(require("hero_drops").randomCandidates(id,require("hero_skill_config").job,0)) do
        local k=r.id==158 and 0 or C.items[r.id].grade
        local key=k==0 and "灵砂" or M.quality[k].."残片 ×"..r.count
        weights[key]=(weights[key] or 0)+r.weight
        total=total+r.weight
    end
    local rows={}
    for label,n in pairs(weights) do rows[#rows+1]={label=label,weight=n} end
    table.sort(rows,function(a,b)return a.weight>b.weight or a.weight==b.weight and a.label<b.label end)
    return rows,total
end
-- 寻宝与外部发奖共用同名残片规则。五星起只增加对应品质精华。
local function addPieces(x,v,n)
    local k=tostring(v.id)
    local a=x.items[k] or {level=0,star=0,pieces=0,hits=0}
    x.items[k]=a
    if a.star>=P.convertStar then
        local q=tostring(v.grade)
        x.essence[q]=(x.essence[q] or 0)+n
        valid(x.essence[q])
        return 0
    end
    a.pieces=a.pieces+n
    valid(a.pieces)
    return n
end

function M.changeMaterial(st,id,n)
    valid(math.abs(n))
    if n==0 then return end
    if not st.relic then
        st.relic=empty()
        st.sequence.relic=0
    end
    local x=st.relic
    if id==158 then
        x.sand=x.sand+n
        valid(x.sand)
    elseif n<0 then
        local a=assert(x.items[tostring(id)],"灵宝残片不足")
        valid(a.pieces+n)
        a.pieces=a.pieces+n
    else
        addPieces(x,assert(C.items[id],"灵宝不存在"),n)
    end
end

local function draw(st,x,n)
    local groups={}
    for i=1,n do groups[i]=(x.total+i)%P.guarantee==0 and P.high or P.normal end
    local drops,seed=require("hero_drops").randomized(groups,require("hero_skill_config").job,st.random.relic or st.random.gear or 1)
    assert(#drops==n,"灵宝掉落数量错误")
    local out={rows={},sand=0}
    for i,row in ipairs(drops) do
        local id,num=row.itemId,row.count
        assert(row.kind=="item" and (id==158 or C.items[id]),"灵宝掉落配置错误")
        if id==158 then
            M.changeMaterial(st,id,num)
            out.sand=out.sand+num
            out.rows[i]={id=id,sand=num}
        else
            local kept=addPieces(x,C.items[id],num)
            out.rows[i]={id=id,pieces=kept,essence=num-kept}
        end
    end
    x.total,x.daily=x.total+n,x.daily+n
    st.random.relic=seed
    return out
end
function M.apply(st,req,change)
    assert(M.open(st),M.lockText(st))
    local x,left,hammers,ads,capacity=M.view(st,req.day)
    local d=date(req.day)
    assert(d>=x.day and require("hero_weekly").dayIndex(req.day)==tonumber(st.activity.last),"请刷新活动日期")
    if x.day~=d or x.daily==nil then
        x.day,x.daily,x.freeUsed,x.adUsed=d,0,0,0
        x.last,x.left=nil,nil
    end
    st.relic=x
    local op=req.op
    if op=="draw" then
        local n=req.count
        local price=n==1 and P.single or n==10 and P.multi or n==100 and P.hundred
        assert(price and capacity>=n,"寻宝次数错误或已达上限")
        local used=0
        if req.ad then
            assert(n==1 and not req.free and ads>0 and req.videoCompleted==true and req.adDay==req.day,"激励寻宝已失效")
            x.adUsed=x.adUsed+1
        elseif n==1 and left>0 then
            assert(req.free~=false,"寻宝次数已变化，请重新选择")
            x.freeUsed=x.freeUsed+1
        else
            assert(req.free==false and hammers>=price,"免费次数已用完或开宝锤不足")
            change(st,P.hammer,-price)
            used=price
        end
        local result=draw(st,x,n)
        result.hammers=used
        return result
    end
    if op=="prefs" then
        assert(req.count==1 or req.count==10 or req.count==100,"寻宝档位错误")
        x.count,x.skip=req.count,req.skip and 1 or 0
        return {}
    end
    local k=tostring(req.id)
    if op=="story" then
        local s=assert(C.stories[req.id],"典故不存在")
        local n,ok=M.story(x,s)
        assert(ok,"典故条件不足")
        x.stories[k]=n+1
        return {name=s.nameCN,step=n+1}
    end
    local v=assert(C.items[req.id],"灵宝不存在")
    local a=assert(x.items[k],"尚未获得残片")
    local can,star,level,cost,price=M.cost(x,v,st)
    if op=="compose" then
        assert(can,"合成条件不足")
        a.pieces,a.level=a.pieces-P.pieces,1
    elseif op=="star" then
        assert(star,"升星材料不足")
        local q=tostring(v.grade)
        if a.star>=P.convertStar then
            local n=math.min(x.essence[q] or 0,cost)
            x.essence[q]=(x.essence[q] or 0)-n
            if n<cost then change(st,P.essenceIds[v.grade],n-cost) end
        else a.pieces=a.pieces-cost end
        a.star=a.star+1
        if a.star==P.convertStar then x.essence[q]=(x.essence[q] or 0)+a.pieces;a.pieces=0 end
    elseif op=="level" then
        assert(level,"灵砂不足或已满级")
        x.sand,a.level=x.sand-price,a.level+1
    else error("未知灵宝操作") end
    return {name=v.nameCN,level=a.level,star=a.star}
end
return M
