-- 宿主提供服务器当地日期、当天秒数和掉落赛季。周一换榜，不使用客户端时区。
local cfg=require("hero_arena_config")
local Bots=require("hero_arena_bots")
local R=require("hero_resources")
local Drops=require("hero_drops")
local M={}
local function dayIndex(day)
    local y,m,d=day:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    y,m,d=tonumber(y),tonumber(m),tonumber(d)
    local leap=y%4==0 and (y%100~=0 or y%400==0)
    local days={31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31}
    assert(days[m] and d>=1 and d<=days[m],"无效擂台日期")
    if m<3 then y,m=y-1,m+12 end
    return 365*y+y//4-y//100+y//400+(153*(m-3)+2)//5+d-719469
end
function M.clock(cal)
    local day=dayIndex(cal.day)
    local s=cal.seconds
    if s then assert(math.tointeger(s) and s>=0 and s<86400,"无效擂台时间") end
    return {day=day,week=(day+3)//7,season=cal.season or 0,date=cal.day,
        stamp=s and day*86400+s,seconds=s}
end
local function period(key)
    return {key=key,previous=0,rank=0}
end
-- 历练入口只读判断，和进入擂台后换榜使用同一份上期名次规则。
local function previousRank(p,key)
    if key==p.key then return p.previous end
    return key==p.key+1 and p.rank or 0
end
-- 跳过整期时丢弃过期名次。领奖沿用取得名次时的赛季，不能被当前赛季覆盖。
function M.advance(record,clock)
    if not record.periods then
        record.periods={daily=period(clock.day),weekly=period(clock.week)}
        return
    end
    local function advance(p,key)
        assert(p.key<=key,"服务器日期回退")
        if p.key==key then return false end
        p.previous=previousRank(p,key)
        p.previousSeason=p.season
        p.key,p.rank,p.claimed=key,0,false
        return true
    end
    advance(record.periods.daily,clock.day)
    if advance(record.periods.weekly,clock.week) then
        record.score,record.losses,record.rivalSeed=cfg.rule.baseScore,0,nil
        record.list=Bots.nearest(record.score)
    end
end
function M.finish(record,rank,clock)
    for _,p in pairs(record.periods) do
        p.rank,p.season=rank,clock.season
    end
end
local function available(p,key)
    key=key or p.key
    local rank=previousRank(p,key)
    return (key~=p.key or not p.claimed) and rank>0 and rank<cfg.ranks[#cfg.ranks].rank
end
function M.hasReward(record,clock)
    if not record or not record.periods then return false end
    return available(record.periods.daily,clock and clock.day) or available(record.periods.weekly,clock and clock.week)
end
function M.preview(st,record,clock,weekly)
    local key=weekly and "weekly" or "daily"
    local p=record.periods[key]
    local rows={}
    for i=1,#cfg.ranks-1 do
        local r=cfg.ranks[i]
        rows[i]={first=r.rank,last=cfg.ranks[i+1].rank-1,
            grants=Drops.fixed({r[key]},st.actor.profession,{season=clock.season})}
    end
    return rows,p.previous
end
function M.countdown(clock,weekly)
    if not clock.seconds then return "时间未同步" end
    local seconds=(weekly and (clock.week+1)*7-3-clock.day or 1)*86400-clock.seconds
    if seconds>=86400 and weekly then
        return ("%d天%d小时"):format(seconds//86400,seconds//3600%24)
    end
    return ("%02d:%02d:%02d"):format(seconds//3600,seconds//60%60,seconds%60)
end
function M.claim(st,draft,clock)
    local receipts={}
    for _,key in ipairs({"daily","weekly"}) do
        local p=draft.periods[key]
        if available(p) then
            local id=Bots.band(p.previous)[key]
            local receipt
            st,receipt=R.reward(st,st.sequence.reward+1,{mode="fixed",ids={id},day=clock.date,
                season=p.previousSeason or 0,accepts=function(_,item) return item.type~=5 and item.type~=9 end})
            assert(not receipt.duplicate and #receipt.grants>0,"擂台奖励组无效")
            p.claimed=true
            receipts[#receipts+1]=receipt
        end
    end
    if #receipts==0 then return nil,"暂无可领取的奖励" end
    return st,{pages=receipts}
end
return M
