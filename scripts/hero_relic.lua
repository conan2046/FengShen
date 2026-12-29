-- 只读取已经结算的首通进度。库存由 hero_resources 的事务草稿持有。
local C=require("hero_relic_config")
local P=C.search[1]
local M={cfg=C,rule=P,quality={"灵品","地品","天品","神品"},sorted={},byGrade={{},{},{},{}}}
local threshold=math.huge
for _,v in pairs(C.items) do
    M.sorted[v.rank]=v
    threshold=math.min(threshold,v.gate)
end
for _,v in ipairs(M.sorted) do table.insert(M.byGrade[v.grade],v) end
M.threshold=threshold
local function progress(st) return tonumber(st and st.gear and st.gear.cleared) or 0 end
function M.open(st) return progress(st)>=threshold end
local zero={level=0,star=0,pieces=0,hits=0}
local function empty()
    return {items={},stories={},essence={},sand=0,day=0,last=threshold-1,left=0,total=0,count=1,skip=0}
end
local function date(day)
    local d=assert(tonumber((day:gsub("-",""))),"日期错误")
    assert(d>=20000101 and d<=99991231,"日期错误")
    return d
end
function M.view(st,day)
    local x=st.relic or empty()
    local d=date(day)
    local stage=progress(st)
    local left=x.left+math.max(0,stage-x.last)*P.perStage
    if d>x.day and stage>=threshold then left=left+P.daily end
    local hammers=st.items and tonumber(st.items["157"]) or 0
    return x,left,hammers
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
    if a.level==0 then return a.pieces>=P.pieces and progress(st)>=v.gate end
    local need=C.stars[v.grade].costs[a.star+1]
    local balance=a.star>=5 and (x.essence[tostring(v.grade)] or 0) or a.pieces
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
    local x,left,hammers=M.view(st,day)
    if left>0 or hammers>0 then return true end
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
        available=M.hint({gear=section.gear,items=section.items,relic=decode(section.relic)},day)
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
    assert(st.sequence.relic>0 or (x.day==0 and x.total==0 and x.last==threshold-1 and x.left==0),"灵宝初始记录异常")
    assert(x.count==1 or x.count==10 or x.count==100,"灵宝偏好异常")
    valid(x.skip,1);valid(x.day,99991231);valid(x.last);valid(x.left);valid(x.total);valid(x.sand)
    for k,n in pairs(x.essence) do
        assert(k=="1" or k=="2" or k=="3" or k=="4","灵宝精华档位异常")
        valid(n)
    end
    for k,a in pairs(x.items) do
        local v=assert(C.items[tonumber(k)],"灵宝编号异常")
        assert(tostring(v.id)==k,"灵宝键异常")
        valid(a.level,v.maxLevel);valid(a.star,v.maxStar);valid(a.pieces);valid(a.hits,v.passive[1]==0 and v.passive[3] or 0)
        assert((a.level>0 or a.star+a.hits==0) and (a.star<5 or a.pieces==0),"灵宝状态异常")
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
function M.pool(st)
    local lists={{},{},{},{}}
    local total,num=0,0
    for _,v in ipairs(M.sorted) do
        if v.gate<=progress(st) then
            local bucket=lists[v.grade]
            if #bucket==0 then total=total+P.weights[v.grade] end
            bucket[#bucket+1]=v
            num=num+1
        end
    end
    return lists,total,num
end
local function choose(rng,lists,total)
    local roll=rng:nextInt(total)
    for q,bucket in ipairs(lists) do
        if #bucket>0 then
            roll=roll-P.weights[q]
            if roll<0 then return bucket[rng:nextInt(#bucket)+1] end
        end
    end
    error("寻宝池为空")
end
local function bonus(x)
    local rate=0
    for k,a in pairs(x.items) do
        local v=C.items[tonumber(k)]
        if a.level>0 and v.passive[1]==5 then rate=rate+select(2,M.passive(v,a)) end
    end
    return rate
end
-- 寻宝与外部发奖共用同名残片规则。五星起只增加对应品质精华。
local function addPieces(x,v,n)
    local k=tostring(v.id)
    local a=x.items[k] or {level=0,star=0,pieces=0,hits=0}
    x.items[k]=a
    if a.star>=5 then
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
    local rng=require("hero_random")(st.random.relic or st.random.gear or 1)
    local lists,total,num=M.pool(st)
    local missing={}
    for _,v in ipairs(M.sorted) do
        local a=M.info(x,v.id)
        if v.gate<=progress(st) and a.level==0 and a.pieces<P.pieces then missing[#missing+1]=v end
    end
    local each=(P.sandBase+P.sandStep*((num-1)//20))*(10000+bonus(x))//10000
    local out={rows={},sand=n*each}
    for i=1,n do
        x.total=x.total+1
        local guarantee=x.total%P.guarantee==0
        local v
        if guarantee and #missing>0 then v=missing[1+rng:nextInt(#missing)] else v=choose(rng,lists,total) end
        local q=tostring(v.grade)
        local a=M.info(x,v.id)
        local pieces=guarantee and #missing>0 and P.pieces-a.pieces or
            (guarantee or rng:nextInt(10000)<P.fullChance) and P.pieces or P.fragment
        local kept=addPieces(x,v,pieces)
        if a.level==0 and M.info(x,v.id).pieces>=P.pieces then
            for j,u in ipairs(missing) do if u==v then table.remove(missing,j);break end end
        end
        x.essence[q]=(x.essence[q] or 0)+P.essence
        out.rows[i]={id=v.id,pieces=kept,essence=P.essence+pieces-kept}
    end
    x.sand=x.sand+out.sand
    st.random.relic=rng.state
    return out
end
function M.apply(st,req,change)
    assert(M.open(st),"通关第"..threshold.."关后开启封神灵宝")
    local x,left,hammers=M.view(st,req.day)
    st.relic=x
    x.left,x.day,x.last=left,math.max(date(req.day),x.day),math.max(progress(st),x.last)
    local op=req.op
    if op=="draw" then
        -- 整批只用同一种资源。跨日或重复点击时不得从免费切到扣锤。
        assert(req.count==1 or req.count==10 or req.count==100,"寻宝次数错误")
        local free=left>0
        assert(req.free==nil or req.free==free,"寻宝次数已变化，请重新选择")
        if free then
            assert(left>=req.count,"免费寻宝次数不足")
            x.left=left-req.count
        else
            assert(hammers>=req.count,"开宝锤不足")
            change(st,157,-req.count)
        end
        local result=draw(st,x,req.count)
        result.hammers=free and 0 or req.count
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
        if a.star>=5 then x.essence[q]=x.essence[q]-cost else a.pieces=a.pieces-cost end
        a.star=a.star+1
        if a.star==5 then x.essence[q]=(x.essence[q] or 0)+a.pieces;a.pieces=0 end
    elseif op=="level" then
        assert(level,"灵砂不足或已满级")
        x.sand,a.level=x.sand-price,a.level+1
    else error("未知灵宝操作") end
    return {name=v.nameCN,level=a.level,star=a.star}
end
return M
