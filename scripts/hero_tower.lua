-- 玲珑塔仅存最高层、已领奖标记、主动槽与塔印分配。战斗凭据不进入存档。
local C=require("hero_tower_config")
local S=require("hero_skill")
local M={cfg=C,art="image/fengshen_ui/linglong_tower.png"}
local victories=setmetatable({},{__mode="k"})
local function state(st)
    return st.gear.tower or {cleared=0,claimed={},points={}}
end
function M.unlocked(st)
    return st~=nil and st.gear~=nil and st.actor~=nil and tonumber(st.actor.level)>=C.level
end
function M.hint() return "玩家达到 "..C.level.." 级开放玲珑塔" end
function M.pending(st)
    local p=state(st)
    for i,v in ipairs(C.chapters) do
        if tonumber(p.cleared)>=v.last and not p.claimed[tostring(i)] then return true end
    end
    return false
end
local function checkSlots(st,slots)
    for key,id in pairs(slots) do
        local s=S.byId[id]
        assert(s and s.slot and key==tostring(s.slot) and st.actor.level>=s.level,"神通尚未解锁")
    end
    assert(slots["1"],"请装备基础神通")
end
local function free(p)
    local left=p.cleared
    for k,n in pairs(p.points) do
        local talent=C.talents[tonumber(k)]
        assert(talent and k==tostring(tonumber(k)) and math.type(n)=="integer" and n>0 and n<=talent.cap,"塔印等级无效")
        left=left-n
    end
    assert(left>=0,"塔印不足")
    return left
end
function M.validate(st)
    local p=state(st)
    assert(math.type(p.cleared)=="integer" and p.cleared>=0 and p.cleared<=#C.floors,"玲珑塔层数无效")
    for k,flag in pairs(p.claimed) do
        local ch=C.chapters[tonumber(k)]
        assert(ch and k==tostring(ch.id) and flag==1 and p.cleared>=ch.last,"登塔奖励无效")
    end
    free(p)
    if p.slots then checkSlots(st,p.slots) end
end
function M.view(st,selected)
    local p=state(st)
    local top=#C.floors
    local current=C.floors[math.min(top,p.cleared+1)].chapter
    local ch=C.chapters[selected or current]
    local first=ch.id==1 and 1 or C.chapters[ch.id-1].last+1
    local f=C.floors[math.min(ch.last,math.max(first,p.cleared+1))]
    local slots={}
    for k,id in pairs(p.slots or st.skills and st.skills.active or {}) do slots[k]=id end
    slots["1"]=slots["1"] or 1010
    return {p=p,ch=ch,first=first,f=f,current=current,done=p.cleared==top,
        playable=f.id==p.cleared+1,slots=slots,free=free(p)}
end
function M.rows(items)
    local rows={}
    for i,v in ipairs(items) do rows[i]={itemId=v[1],count=v[2],kind="item"} end
    return rows
end
function M.request(v,op)
    return {action="tower",op=op,cleared=v.p.cleared}
end
function M.apply(st,req,change)
    assert(M.unlocked(st),M.hint())
    local p=state(st)
    assert(req.cleared==p.cleared,"登塔进度已变化")
    st.gear.tower=p
    local items
    if req.op=="fight" then
        local win=assert(victories[req.result],"未完成挑战")
        assert(win.floor==p.cleared+1 and win.seq==st.sequence.gear-1 and win.seed==st.random.gear,"挑战已过期")
        p.cleared=win.floor
        items=C.floors[win.floor].drops
    elseif req.op=="claim" then
        local ch=assert(C.chapters[req.chapter],"篇章无效")
        local k=tostring(ch.id)
        assert(p.cleared>=ch.last and not p.claimed[k],"未达成或已领取")
        p.claimed[k]=1
        items=ch.bonus
    elseif req.op=="reset" then
        assert(next(p.points),"尚未使用塔印")
        p.points={}
    elseif req.op=="upgrade" then
        local t=assert(C.talents[req.index],"塔印无效")
        local k=tostring(req.index)
        local level=p.points[k] or 0
        assert(free(p)>0 and level==req.level and level<t.cap,"塔印不足或已满级")
        p.points[k]=level+1
    elseif req.op=="slots" then
        checkSlots(st,req.slots)
        p.slots={}
        for k,id in pairs(req.slots) do p.slots[k]=id end
    elseif req.op=="follow" then p.slots=nil
    else error("无效的登塔操作") end
    M.validate(st)
    if not items then return {} end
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
    assert(M.unlocked(st) and v.playable,"当前层不可挑战")
    local actor=M.actor(st,v)
    local activity=require("hero_tower_battle")(actor,pets,v)
    local ok,_,_,r=require("hero_rift_rooms").run(actor,v.f,st.random.gear,nil,play,nil,nil,activity)
    if not ok or not r.bossKilled then return nil,r end
    local token={}
    victories[token]={floor=v.f.id,seq=st.sequence.gear,seed=st.random.gear}
    return token,r
end
return M
