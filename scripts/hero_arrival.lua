-- 神器降临从满足两个条件的首次登录或主线领奖日开始。七日仅控制开放，不清零。
local cfg=require("hero_arrival_config")
local skill=require("hero_skill_config")
local M={cfg=cfg,name="神器降临",prefix="arrival"}
local caps={}
for _,r in ipairs(cfg.rows) do
    if r.key then caps[r.key]=math.max(caps[r.key] or 0,r.target) end
end
local function value(n) return tonumber(n) or 0 end
local function remaining(st)
    return st.gear and require("hero_main_task").remaining(st,skill.artifactTask) or skill.artifactTask
end
local function reached(a)
    return a and value(a.last)-value(a.start)+1>=skill.artifactDays
end

-- 已开放的历史档继续使用多宝殿。新活动仍要满足第八天，老号不补算历史任务。
local function oldHall(st)
    local a=st.activity
    if a and a.arrival then return value(a.arrival.legacy)==1 end
    return (a and a.seven) or (st.skills and st.skills.artifact) or (st.gear and st.gear.duobao)
end
function M.gate(st)
    local left=remaining(st)
    local wait=not reached(st.activity) and not (left==0 and oldHall(st))
    return left==0 and not wait,left,wait
end
function M.hint(st)
    local open,left,wait=M.gate(st)
    if open then return end
    if wait then
        return "活动第"..skill.artifactDays.."天"..(left>0 and "且主线领奖"..skill.artifactTask.."条" or "").."开放多宝殿"
    end
    return "再领"..left.."条主线奖励开放多宝殿"
end
function M.needsSync(st)
    local a=st.activity
    return not a.arrival or (not a.arrival.start and reached(a) and remaining(st)==0)
end
function M.sync(st)
    local a=st.activity
    if not a then return end
    if not a.arrival then a.arrival={legacy=remaining(st)==0 and oldHall(st) and 1 or 0} end
    if not a.arrival.start and reached(a) and remaining(st)==0 then a.arrival.start=a.last end
end
function M.record(st,key,n)
    local s=st.activity and st.activity.arrival
    if not s or not s.start or n<=0 then return end
    s[key]=math.min(caps[key],(s[key] or 0)+n)
end
local function days(a)
    local s=a and a.arrival
    return s and s.start and math.min(7,value(a.last)-value(s.start)+1) or 0
end

-- 每日七个任务位、七个礼包位。末档二次兑换单独占一位，首日只有 01 与 05。
local function giftMask(d) return d==1 and 17 or 255 end
local function slot(r)
    if r.goal then return "score",1<<(r.id-39001) end
    if r.key then return "tasks"..r.day,1<<((r.id-38001)//7) end
    return "gifts"..r.day,1<<(r.id%100-1)
end
local function count(s,r)
    local k,mask=slot(r)
    local bits=value(s[k])
    if bits&mask==0 then return 0 end
    return r.limit==2 and bits&128~=0 and 2 or 1
end
local function mark(s,r)
    local k,mask=slot(r)
    if r.limit==2 and count(s,r)==1 then mask=128 end
    s[k]=(s[k] or 0)|mask
end
function M.validate(st)
    local a=st.activity
    local s=a.arrival
    if not s then return end
    local function valid(n,cap)
        return math.type(n)=="integer" and n>=0 and n<=cap
    end
    assert(valid(s.legacy,1) and (s.legacy==0 or remaining(st)==0),"旧档神器标记无效")
    if s.start then
        assert(valid(s.start,a.last) and s.start>=a.start+skill.artifactDays-1 and remaining(st)==0,"神器降临日期无效")
    end
    local open=days(a)
    for k,limit in pairs(caps) do assert(valid(s[k] or 0,open>0 and limit or 0),"神器任务进度无效") end
    assert(valid(s.score or 0,open>0 and 63 or 0),"神器积分记录无效")
    for d=1,7 do
        local gifts=s["gifts"..d] or 0
        assert(valid(s["tasks"..d] or 0,d<=open and 127 or 0),"神器任务记录无效")
        assert(valid(gifts,d<=open and 255 or 0) and gifts&giftMask(d)==gifts
            and (gifts&128==0 or gifts&64~=0),"神器礼包记录无效")
    end
end
function M.visible(st)
    local a=st.activity
    if days(a)==0 or not reached(a) or remaining(st)>0 then return false end
    local s=a.arrival
    if value(s.score)~=63 then return true end
    for d=1,7 do
        if value(s["tasks"..d])~=127 or value(s["gifts"..d])~=giftMask(d) then return true end
    end
    return false
end
local function context(st)
    return {s=st.activity.arrival,days=days(st.activity)}
end
local function measure(v,r) return value(v.s[r.key]),r.target end
return require("hero_goal_event")(M,context,measure,count,mark)
