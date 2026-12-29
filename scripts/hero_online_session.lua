-- 仅由前台 Update 推进。内存里的零头不会直接发奖，达标先提交资源事务。
local GD=require("gamedata")
local Battle=require("hero_gear_battle")
local Activity=require("hero_activity")
local Progress=require("hero_progress")
local Online=require("hero_online")
local date=require("hero_weekly").dayIndex
local M={}
local owner,last,second,day,delta,old,retry,due
local function reset(main)
    owner,last,second,day,delta,old,retry,due=main,nil,nil,nil,0,0,nil,0
end

function M.pending()
    return GD.main==owner and delta or 0
end

function M.tick(flush)
    local main=GD.main
    local st=main and main.heroResources
    if not st or not Progress.activityUnlocked(st) then
        if owner then reset(nil) end
        return
    end
    if owner~=main then reset(main) end
    local now=Battle.now()
    local elapsed=last and math.max(0,now-last) or 0
    last=now
    if not flush and second==now//1000 and delta+elapsed<due then delta=delta+elapsed;return end
    second=now//1000
    local today=Battle.day()
    local a=st.activity
    local recorded=a and tonumber(a.last)
    if (recorded and date(today)<recorded) or (day and today<day) then
        last,second=nil,nil
        return
    end
    if day~=today then
        -- 在线跨零点分开累计。切后台已清除 last，离线间隔不会补入。
        local current=math.min(elapsed,(now+28800000)%86400000)
        if day and date(day)==recorded then old=delta+elapsed-current end
        day,delta=today,current
    else
        delta=delta+elapsed
    end
    if retry and now<retry and not flush then return end
    local login=Activity.needsSync(st,today)
    if not login and due==0 then
        local v=Online.view(a)
        due=v.nextMs and math.min(60000,v.nextMs-v.ms) or 60000
    end
    if not login and not flush and delta<due then return end
    if not login and delta==0 then return end
    local req={kind=login and "login" or "onlineTime",day=today,
        elapsed={from=recorded or date(today),old=old,now=delta}}
    local ok,result=GD.ChangeHeroResources("activity",tonumber(st.sequence.activity or 0)+1,req)
    if ok and not result.duplicate then
        delta,old,retry,due=0,0,nil,0
    else
        retry=now+2000
        print("[online] 计时保存失败，保留进度重试",result)
    end
end
function M.pause()
    M.tick(true)
    last,second=nil,nil
end
return M
