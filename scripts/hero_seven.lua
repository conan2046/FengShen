-- 七日目标跟随首次开启的活动日历。日历可以跨周，领奖和累计次数不轮换。
local cfg=require("hero_seven_config")
local M={cfg=cfg,name="七日目标",prefix="seven"}
local days=7
local caps={arena=10,merge=50,invasion=5}
local function value(n) return tonumber(n) or 0 end

-- 日序和奖励编号固定，同一天六个任务和四个礼包共用十位，六档积分单列。
local function slot(row)
    if row.goal then return "score",1<<(row.id-8801) end
    return "day"..row.day,1<<((row.cond and 0 or 6)+row.id%100-1)
end
local function count(s,r)
    local k,flag=slot(r)
    return value(s[k])&flag~=0 and 1 or 0
end
function M.claimed(st,row)
    return count(st.activity.seven,row)>0
end
local function mark(s,r)
    local k,flag=slot(r)
    s[k]=value(s[k])|flag
end
local function unlocked(a)
    return math.min(days,value(a.last)-value(a.start)+1)
end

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
    if not a or not a.seven or not require("hero_main_task").introReached(st,cfg.gate) then return false end
    local s=a.seven
    if value(s.score)~=63 then return true end
    for d=1,days do if value(s["day"..d])~=1023 then return true end end
    return false
end

local function measure(v,r)
    local st,s=v.st,v.st.activity.seven
    local g,c=st.gear,r.cond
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
    return {st=st,s=st.activity.seven,pets=pets,days=unlocked(st.activity)}
end
return require("hero_goal_event")(M,context,measure,count,mark)
