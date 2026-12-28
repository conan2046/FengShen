-- 七日目标跟随首次开启的活动日历。日历可以跨周，领奖和累计次数不轮换。
local cfg=require("hero_seven_config")
local coupon=require("hero_coupon_config").id
local drops=require("hero_drops")
local M={cfg=cfg,coupon=coupon,byId={}}
local days=7
local caps={arena=10,merge=50,invasion=5}
local function value(n) return tonumber(n) or 0 end
local function balance(st,id) return value(st.items[tostring(id)]) end

-- 日序和奖励编号固定，同一天六个任务和四个礼包共用十位，六档积分单列。
local function slot(row)
    if row.goal then return "score",1<<(row.id-8801) end
    return "day"..row.day,1<<((row.cond and 0 or 6)+row.id%100-1)
end
local function claimed(s,r)
    local k,flag=slot(r)
    return value(s[k])&flag~=0
end
local function mark(s,r)
    local k,flag=slot(r)
    s[k]=value(s[k])|flag
end
local function unlocked(a)
    return math.min(days,value(a.last)-value(a.start)+1)
end
for _,r in ipairs(cfg.rows) do M.byId[r.id]=r end

function M.login(a,today)
    if not a.seven then
        -- 老档只认有明确登录证据的日期，seen 内可能含补签。
        a.seven={login=1+(a.start<a.last and 1 or 0)}
    end
    if today>a.last then a.seven.login=math.min(days,a.seven.login+1) end
end
function M.record(st,key,n)
    local a=st.activity
    if not a then return end
    if not a.seven then M.login(a,a.last) end
    local s=a.seven
    s[key]=math.min(caps[key],(s[key] or 0)+n)
end
function M.validate(a)
    local s=a.seven
    if not s then return end
    local function valid(n,limit)
        return type(n)=="number" and math.tointeger(n) and n>=0 and n<=limit
    end
    assert(valid(s.login,unlocked(a)) and s.login>0,"七日登录记录无效")
    for k,limit in pairs(caps) do assert(valid(s[k] or 0,limit),"七日累计记录无效") end
    assert(valid(s.score or 0,63),"七日积分记录无效")
    for d=1,days do
        assert(valid(s["day"..d] or 0,d<=unlocked(a) and 1023 or 0),"七日领取记录无效")
    end
end
function M.visible(st)
    local a=st.activity
    if not a or not a.seven or value(st.gear.taskIndex)<=cfg.gate then return false end
    local s=a.seven
    if value(s.score)~=63 then return true end
    for d=1,days do if value(s["day"..d])~=1023 then return true end end
    return false
end

local function measure(v,r)
    local st,s=v.st,v.st.activity.seven
    local g,c=st.gear,r.cond
    if r.goal then return v.points,r.goal end
    if not c then return v.coupons,r.cost end
    local t,n=c[1],c[2]
    if t==26 then return value(s.login),n end
    if t==4 then return value(st.actor.title)>=n and 1 or 0,1 end
    if t==5 then
        if not v.stage then v.stage=require("hero_gear").stage(value(g.cleared)) or {} end
        local stage=v.stage
        return stage.chapter and (stage.chapter>n or stage.chapter==n and stage.sort>c[3]) and 1 or 0,1
    end
    if t==10 then return value(g.rift and g.rift.normal),c[3] end
    if t==28 then return value(g.riftAttempts),n end
    if t==31 then return value(s.merge),n end
    if t==27 then return value(s.arena),n end
    if t==42 then return value(s.invasion),n end
    if t==16 then return value(st.skills and st.skills.summon and st.skills.summon.total),n end
    if t==45 then return value(st.relic and st.relic.total),n end
    assert(t==38,"未知七日任务")
    if not v.roster then
        local growth=st.companions and st.companions.growth or {}
        v.roster={}
        require("hero_pet_roster").eachOwned(v.pets,st,function(species,uid,_,level)
            local pet=growth[uid]
            v.roster[#v.roster+1]={q=species.q,star=value(pet and pet.star),level=value(pet and pet.level or level)}
        end)
    end
    local count=0
    for _,pet in ipairs(v.roster) do
        if pet.q>=c[3] and pet.star>=c[4] and pet.level>=c[5] then count=count+1 end
    end
    return count,c[6]
end
local function context(st,pets)
    return {st=st,pets=pets,days=unlocked(st.activity),points=balance(st,cfg.point),coupons=balance(st,coupon)}
end
local function tab(r) return r.goal and 2 or r.cond and 1 or 3 end
function M.red(st,pets)
    if not M.visible(st) then return false end
    local s=st.activity.seven
    local v=context(st,pets)
    -- 先查礼包和积分，避免频繁重建灵宠列表。
    for i=#cfg.rows,1,-1 do
        local r=cfg.rows[i]
        if (not r.day or r.day<=v.days) and not claimed(s,r) then
            local have,goal=measure(v,r)
            if have>=goal then return true end
        end
    end
    return false
end

function M.view(st,pets)
    local v=context(st,pets)
    v.claimed,v.rows,v.red,v.tabs=0,{},{{},{},{}},{}
    local s=st.activity.seven
    for _,r in ipairs(cfg.rows) do
        local got=claimed(s,r)
        local have,goal=measure(v,r)
        local ready=not got and have>=goal and (not r.day or r.day<=v.days)
        local k=tab(r)
        if got then v.claimed=v.claimed+1 end
        if ready then v.tabs[k]=true;v.red[k][r.day or 1]=true end
        v.rows[#v.rows+1]={r=r,tab=k,got=got,ready=ready,have=have,goal=goal}
    end
    return v
end
function M.grants(row)
    return drops.fixed({row.group},require("hero_skill_config").job,{season=0})
end

-- 由资源事务在独立草稿上执行。批领只检查选中日任务，兑换必须单独确认原价。
function M.apply(st,req,change,pets)
    assert(M.visible(st),"七日目标尚未开放或已领完")
    local v=context(st,pets)
    local s=st.activity.seven
    local selected={}
    if req.kind=="sevenAll" then
        assert(math.type(req.index)=="integer" and req.index>=1 and req.index<=v.days,"目标日期尚未开放")
        for _,r in ipairs(cfg.rows) do
            if r.cond and r.day==req.index and not claimed(s,r) then
                local have,goal=measure(v,r)
                if have>=goal then selected[#selected+1]=r end
            end
        end
        assert(#selected>0,"暂无可领取任务")
    else
        local r=assert(M.byId[req.id],"目标不存在")
        assert(not r.day or r.day<=v.days,"目标日期尚未开放")
        assert(not claimed(s,r),"已经领取")
        local have,goal=measure(v,r)
        if r.cost and r.cost>0 then
            assert(req.kind=="sevenExchange" and req.cost==r.cost,"请重新确认兑换")
            assert(have>=goal,"广告券不足")
            change(st,coupon,-r.cost)
        else
            assert(req.kind=="sevenClaim" and have>=goal,"尚未达成")
        end
        selected[1]=r
    end
    local grants,byId={},{}
    for _,r in ipairs(selected) do
        for _,g in ipairs(M.grants(r)) do
            local id=g.itemId
            if not byId[id] then byId[id]=g;grants[#grants+1]=g
            else byId[id].count=byId[id].count+g.count end
        end
        mark(s,r)
    end
    return grants
end
return M
