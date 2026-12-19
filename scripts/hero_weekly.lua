-- 每周赏赐只统计领取功课所得的玉牌。每日余额、累计周分、已领档位互相独立。
local rows=require("hero_weekly_config")
local cfg=require("hero_progress_config")
local drops=require("hero_drops")
local M={rows=rows}
local offsets={0,31,59,90,120,151,181,212,243,273,304,334}

-- 输入为账本已校验的北京时间日期。公历 0001-01-01 是周一，不经过设备时区。
function M.dayIndex(day)
    local y,m,d=tonumber(day:sub(1,4)),tonumber(day:sub(6,7)),tonumber(day:sub(9))
    local past=y-1
    local days=past*365+past//4-past//100+past//400+offsets[m]+d-1
    if m>2 and y%4==0 and (y%100~=0 or y%400==0) then days=days+1 end
    return days
end

local function calendar(day)
    local days=M.dayIndex(day)
    return days//7,days%7
end

function M.remaining(nowMs)
    local now=nowMs//1000+28800
    local _,weekday=calendar(os.date("!%Y-%m-%d",now))
    return (7-weekday)*86400-now%86400
end

function M.validate(p,check)
    local w=p.weekly
    if not w then return end
    assert(p.daily and w.period==calendar(p.daily.day),"周赏期次与功课日期不符")
    check(w.score,0)
    check(w.claimed,0,#rows)
    assert(w.claimed==0 or rows[w.claimed].score<=w.score,"周赏领取凭证无效")
end

-- 在清理昨日凭证之前执行。旧档仅补录当周有凭证的实领分数，不补发物品。
function M.refresh(p,day)
    local w=p.weekly
    local d=p.daily
    if w and day<=d.day then return end
    local period=calendar(day<d.day and d.day or day)
    if w and period==w.period then return end
    local score=0
    if not w and calendar(d.day)==period then
        for key in pairs(d.claimed) do
            local task=cfg.goals[tonumber(key)]
            if task.kind==2 then
                local grant=drops.fixed(task.rewards)[1]
                assert(grant.itemId==cfg.daily.pointItem,"功课玉牌奖励不符")
                score=score+grant.count
            end
        end
    end
    p.weekly={period=period,score=score,claimed=0}
end

local function highest(w)
    local last=tonumber(w.claimed)
    local score=tonumber(w.score)
    while rows[last+1] and score>=rows[last+1].score do last=last+1 end
    return last
end
function M.ready(st)
    local w=st.progress and st.progress.weekly
    return w and highest(w)>tonumber(w.claimed)
end

-- 本期采用默认赛季，不将不同赛季的钥匙叠加。
local function fixed(st,ids)
    return drops.fixed(ids,tonumber(st.actor.profession),{season=0})
end
function M.preview(st,tier)
    return fixed(st,{tier.free}),fixed(st,{tier.advanced})
end

-- 只按当前存档和配置选择免费档，界面不传奖励组或道具。
function M.claim(st,change)
    local w=st.progress.weekly
    local last=highest(w)
    assert(last>w.claimed,"尚无可领取的每周赏赐")
    local ids={}
    for i=w.claimed+1,last do ids[#ids+1]=rows[i].free end
    local grants=fixed(st,ids)
    for _,g in ipairs(grants) do change(st,g.itemId,g.count) end
    w.claimed=last
    return {grants=grants,weeklyThrough=last}
end
return M
