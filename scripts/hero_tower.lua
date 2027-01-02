-- 单局与三章进度使用同一资源事务。胜利凭据和视频成功凭据不写入存档。
local C=require("hero_tower_config")
local S=require("hero_skill")
local Signs=require("hero_tower_signs")
local M={cfg=C,art="image/ui_bg/linglong_tower.jpg"}
local victories=setmetatable({},{__mode="k"})
local ads=setmetatable({},{__mode="k"})
local function state(st)
    local old=st.gear.tower
    if old and old.floors then return old end
    local n=old and tonumber(old.cleared) or 0
    assert(n>=0 and n<=15,"旧版玲珑塔进度无效")
    local p={floors={n,0,0},cleared=n,legacy=n,claimed={},points={},main=1,aux=2,
        rev=0,date=0,used=0,videos=0,slots=old and old.slots}
    if old then
        for k in pairs(old.claimed) do
            local i=tonumber(k)
            assert(i and i>=1 and i<=3 and n>=i*5,"旧版登塔奖励无效")
            if i==2 then p.claimed["1"]=1 else p.claimed["old"..k]=1 end
        end
    end
    return p
end
local function budget(st,p)
    local n=tonumber(st.gear.cleared) or 0
    if n==0 then return p.legacy end
    local a=require("hero_campaign")
    local ch=a.get(n).chapter
    if n<a.last and a.get(n+1).chapter==ch then ch=ch-1 end
    return math.max(p.legacy,math.min(100,(ch-999)//C.step))
end
local function free(st,p)
    local left=budget(st,p)
    for k,n in pairs(p.points) do
        assert(C.schools[tonumber(k)] and k==tostring(tonumber(k)) and math.type(n)=="integer" and C.costs[n],"天赋无效")
        for i=1,n do left=left-C.costs[i] end
    end
    assert(left>=0,"天赋点不足")
    return left
end
local legacyAwards={old1={chapter=1,floor=5,bonus={{100,1},{103,10}}},
    old3={chapter=1,floor=15,bonus={{100,3},{103,30}}}}
local function award(p,k)
    local item=legacyAwards[k]
    if item then return p.legacy>=item.floor and item or nil end
    if k==tostring(tonumber(k)) then return C.awards[tonumber(k)] end
end
function M.available(p,ch)
    local list={}
    local function append(k)
        local a=award(p,k)
        if a and not p.claimed[k] and p.floors[ch]>=a.floor then list[#list+1]=k end
    end
    if ch==1 then append("old1");append("old3") end
    for i=1,p.floors[ch]//10 do append(tostring((ch-1)*35+i)) end
    return list
end
function M.pending(st)
    local p=state(st)
    for i,n in ipairs(p.floors) do
        if tonumber(n)>=10 and not p.claimed[tostring((i-1)*35+tonumber(n)//10)] then return true end
    end
    for k,a in pairs(legacyAwards) do if tonumber(p.legacy)>=a.floor and not p.claimed[k] then return true end end
    return false
end
function M.unlocked(st,day)
    if not (st and st.gear and st.actor) then return false end
    -- 已玩过的两版存档保留入口，包括还在第一层选签的挑战。
    local p=st.gear.tower
    if p and (p.run or (tonumber(p.cleared) or 0)>0 or (tonumber(p.rev) or 0)>0) then return true end
    return (require("hero_main_task").calendarGate(st,day,C.days,0))
end
function M.hint() return "注册第 "..C.days.." 天开放玲珑塔" end
local function checkSlots(st,slots)
    for key,id in pairs(slots) do
        local s=S.byId[id]
        assert(s and s.slot and key==tostring(s.slot) and st.actor.level>=s.level,"神通尚未解锁")
    end
    assert(slots["1"],"请装备基础神通")
end

local function floor(p,ch)
    return C.floors[(ch-1)*C.last+math.min(p.floors[ch]+1,C.last)]
end
local function open(p,i)
    return i==1 or p.floors[i-1]>=C.chapters[i].unlock
end
function M.validate(st)
    local p=state(st)
    local total=0
    assert(#p.floors==3 and p.legacy>=0 and p.legacy<=15 and p.legacy<=p.floors[1],"玲珑塔旧进度异常")
    for i,n in ipairs(p.floors) do
        assert(math.type(n)=="integer" and n>=0 and n<=C.last and (n==0 or open(p,i)),"玲珑塔层数无效")
        total=total+n
    end
    assert(p.cleared==total and p.videos>=0 and p.videos<=C.ads and p.used>=0 and p.used<=1+p.videos,"挑战次数异常")
    local today=p.todayCleared or 0
    assert(math.type(today)=="integer" and today>=0 and today<=total,"当日登塔进度异常")
    for k,flag in pairs(p.claimed) do
        local a=award(p,k)
        assert(a and flag==1 and p.floors[a.chapter]>=a.floor,"登塔奖励无效")
    end
    free(st,p)
    if p.slots then checkSlots(st,p.slots) end
    assert(C.schools[p.main] and C.schools[p.aux] and p.main~=p.aux,"主辅修无效")
    if p.wish then assert(Signs.rank(p,p.main)>=3 and C.cards[p.wish].school==p.main,"心愿无效") end
    local r=p.run
    if not r then return end
    assert(open(p,r.ch) and p.floors[r.ch]<C.last and r.start>=1 and r.seed>0,"挑战记录无效")
    checkSlots(st,r.slots)
    local round=p.floors[r.ch]+2-r.start
    local count,seen=0,{}
    for _,at in ipairs(C.cadence) do if round>=at then count=count+1 end end
    assert(round>0 and #r.hand+(r.offer and 1 or 0)==count and
        (not r.offer or #r.offer==3 and C.cadence[count]==round),"选签次数异常")
    for _,group in ipairs({r.hand,r.offer}) do
        for _,id in ipairs(group) do
            local card=C.cards[id]
            assert(card and not seen[id] and (card.node~=5 or Signs.rank(p,card.school)>=3),"灵签无效")
            seen[id]=true
        end
    end
end
local function date(day)
    return tonumber((day:gsub("%-","")))
end
-- 次数和首通使用同一自然日。跨日续局保留灵签，胜利按结算日计。
local function syncDay(p,day)
    local d=date(day)
    assert(d and d>=p.date,"请检查系统日期")
    if d>p.date then p.date,p.used,p.videos,p.todayCleared=d,0,0,0 end
end
function M.daily(p,day)
    local n=day and date(day)>p.date and 0 or (p.todayCleared or 0)
    local stacks=math.min(C.dailyMaxStacks,math.max(0,n+1-C.dailyBase))
    return n,math.floor(100*(1+C.dailyStepPct/100)^stacks+.5)
end
function M.quota(p,day)
    local fresh=date(day)>p.date
    local used,videos=fresh and 0 or p.used,fresh and 0 or p.videos
    return math.max(0,1-used),videos-math.max(0,used-1),C.ads-videos
end
function M.view(st,selected)
    local p=state(st)
    local i=p.run and p.run.ch or selected or 1
    if not selected and not p.run then
        while i<3 and p.floors[i]==C.last do i=i+1 end
    end
    local slots={}
    for k,id in pairs(p.run and p.run.slots or p.slots or st.skills and st.skills.active or {}) do slots[k]=id end
    slots["1"]=slots["1"] or 1010
    local day=time and require("hero_gear_battle").day() or st.manual and st.manual.day
    local today,guardPct=M.daily(p,day)
    return {p=p,ch=C.chapters[i],f=floor(p,i),done=p.cleared==#C.floors,today=today,guardPct=guardPct,
        playable=open(p,i) and p.floors[i]<C.last,slots=slots,free=free(st,p)}
end
function M.rows(items)
    local rows={}
    for i,v in ipairs(items) do rows[i]={itemId=v[1],count=v[2],kind="item"} end
    return rows
end
function M.request(v,op)
    return {action="tower",op=op,rev=v.p.rev,chapter=v.ch.id}
end
-- 仅由 gameShowAd 的成功回调创建。存盘失败时同一凭据可重试，成功后版本前进。
function M.video(v,day)
    local req=M.request(v,"video")
    req.token={}
    ads[req.token]={rev=v.p.rev,date=date(day)}
    return req
end
function M.apply(st,req,change)
    assert(M.unlocked(st),M.hint())
    local v=M.view(st,req.chapter)
    local p,op=v.p,req.op
    assert(req.rev==p.rev,"登塔进度已变化")
    st.gear.tower=p
    local r=p.run
    local items={}
    if op=="fight" then
        local win=assert(victories[req.result],"未完成挑战")
        assert(r and not r.offer and win.rev==p.rev and win.floor==v.f.id and
            win.seq==st.sequence.gear-1 and win.seed==st.random.gear,"挑战已过期")
        syncDay(p,req.day)
        p.todayCleared=(p.todayCleared or 0)+1
        p.floors[r.ch]=v.f.floor
        p.cleared=p.cleared+1
        items=v.f.drops
        if v.f.floor==C.last then p.run=nil else Signs.offer(p,floor(p,r.ch)) end
    elseif op=="pick" then
        local id=assert(r and r.offer and r.offer[req.index],"请从本轮候选选择")
        assert(id==req.id,"候选已变化")
        r.hand[#r.hand+1]=id
        r.offer=nil
    elseif op=="exit" then
        assert(r,"挑战已结束")
        p.run=nil
    elseif op=="claim" then
        local keys=M.available(p,v.ch.id)
        assert(#keys>0,"未达成或已领取")
        local sum={}
        for _,k in ipairs(keys) do
            for _,pair in ipairs(award(p,k).bonus) do sum[pair[1]]=(sum[pair[1]] or 0)+pair[2] end
            p.claimed[k]=1
        end
        for id=100,103 do if sum[id] then items[#items+1]={id,sum[id]} end end
    else
        assert(not r,"本次挑战中无法更改")
        if op=="begin" or op=="video" then
            assert(v.playable,"本章不可挑战")
            syncDay(p,req.day)
            local d=p.date
            if op=="video" then
                local receipt=ads[req.token]
                assert(receipt and receipt.rev==p.rev and receipt.date==d and p.videos<C.ads,"视频凭据失效或次数已满")
                p.videos=p.videos+1
            else
                assert(p.used<1+p.videos,"今日挑战次数不足")
                p.used=p.used+1
                p.run={ch=v.ch.id,start=v.f.floor,hand={},slots=v.slots,
                    seed=(st.random.gear+d*65537+p.rev*2654435761)%0xffffffff+1}
                Signs.offer(p,v.f)
            end
        elseif op=="upgrade" then
            local k=tostring(req.index)
            local nextRank=(p.points[k] or 0)+1
            assert(C.schools[req.index] and C.costs[nextRank] and v.free>=C.costs[nextRank],"天赋点不足或已满级")
            p.points[k]=nextRank
        elseif op=="main" or op=="aux" then
            local other=op=="main" and "aux" or "main"
            local old=p.main
            if req.index==p[other] then p[other]=p[op] end
            p[op]=req.index
            if old~=p.main then p.wish=nil end
        elseif op=="wish" then
            p.wish=req.id
        elseif op=="slots" then
            checkSlots(st,req.slots)
            p.slots={}
            for k,id in pairs(req.slots) do p.slots[k]=id end
        elseif op=="follow" then p.slots=nil
        else error("无效的登塔操作") end
    end
    p.rev=p.rev+1
    M.validate(st)
    if #items==0 then return {} end
    local grants=M.rows(items)
    for _,row in ipairs(grants) do
        change(st,row.itemId,row.count)
        if st.progress then require("hero_progress").event(st,{type=6,itemId=row.itemId,count=row.count}) end
    end
    return {grants=grants}
end

-- 塔内只改战斗快照，不改主线神通、灵宠和战力。
function M.actor(st,v)
    local copy=require("hero_resource_save").read(require("hero_resource_save").stage({},st))
    checkSlots(copy,v.slots)
    if not copy.skills then copy.skills={passive={},points={}};copy.sequence.skills=1 end
    copy.skills.active=v.slots
    S.validate(copy)
    return copy
end
function M.fight(st,pets,play)
    local v=M.view(st)
    assert(M.unlocked(st) and v.playable and v.p.run and not v.p.run.offer,"当前层不可挑战")
    local actor=M.actor(st,v)
    local activity=require("hero_tower_battle")(actor,pets,v)
    local ok,_,_,r=require("hero_rift_rooms").run(actor,v.f,st.random.gear,nil,play,nil,nil,activity)
    if not ok or not r.bossKilled then return nil,r end
    local token={}
    victories[token]={rev=v.p.rev,floor=v.f.id,seq=st.sequence.gear,seed=st.random.gear}
    return token,r
end
return M
