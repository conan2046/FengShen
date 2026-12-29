-- 灵宠账本只存数字。每轮三个独立位置，允许同名候选，购买按轮次和位置核销。
local C=require("hero_pet_config")
local random=require("hero_random")
local M={cfg=C,items={},groups={},traits={},wishes={},eligible={}}
for _,s in ipairs(C.species) do
    M.items[s.item]=s
    s.icon=s.duty==1 and 23 or 25
    s.bonus=s.growth[1][3]+s.growth[1][4]
end
for _,g in ipairs(C.books) do M.groups[g.id]=g end
for _,t in ipairs(C.talents) do M.traits[t.id]=t end
for _,row in ipairs(C.pool.normal) do
    local s=M.items[row[1]]
    M.eligible[s.item]=true
    if s.q==5 then M.wishes[#M.wishes+1]=s end
end
local function wish(id)
    return id==0 or M.eligible[id] and M.items[id].q==5
end
local function pick(rng,rows,used)
    local total=0
    for _,r in ipairs(rows) do
        if not used or not used[r.id] then total=total+(r.weight or r[2]) end
    end
    local n=rng:nextInt(total)
    for _,r in ipairs(rows) do
        if not used or not used[r.id] then
            n=n-(r.weight or r[2])
            if n<0 then return r.id or r[1] end
        end
    end
end
function M.pickTalent(rng,used)
    return pick(rng,C.talents,used)
end
function M.refreshInfo(st,now)
    local p,c=st.companions or {},C.pool
    now=now or os.time()
    local day=tonumber(os.date("!%Y%m%d",now+28800))
    local active=false
    for _,card in ipairs(st.privilegeCards or {}) do
        local def=require("hero_rift_config").cards[tonumber(card.id)]
        local expires=tonumber(card.expireTime)
        if def and expires and (expires==0 or expires>now) then
            for _,k in ipairs(def.perks) do if k==c.perk then active=true end end
        end
    end
    local used=day==tonumber(p.adDay) and tonumber(p.adUsed) or 0
    return {day=day,left=c.ads-used,privileged=active,remaining=c.pity-(tonumber(p.pity) or 0),
        wishLeft=c.limit-(tonumber(p.misses) or 0)}
end
local function roll(st,p,rng)
    local high=false
    local info=M.refreshInfo(st)
    local groups={C.pool.normal,C.pool.normal,C.pool.normal}
    if info.privileged then
        p.pity=(p.pity or 0)+1
        if p.pity>=C.pool.pity then
            groups={C.pool.high,C.pool.low,C.pool.low}
            for i=3,2,-1 do
                local j=1+rng:nextInt(i)
                groups[i],groups[j]=groups[j],groups[i]
            end
        end
    end
    p.round=p.round+1
    p.offers={}
    for i=1,3 do
        local id=pick(rng,high and C.pool.low or groups[i])
        if M.items[id].q==5 then
            p.pity=0
            high=true
            if p.wish>0 then
                p.misses=p.misses+1
                if p.misses>=C.pool.limit then id=p.wish end
                if id==p.wish then p.misses=0 end
            end
        end
        p.offers[i]={item=id,bought=0}
    end
end

function M.talents(s,rng)
    local result,used={},{}
    for _,chance in ipairs(s.chances) do
        if rng:nextInt(100)<chance then
            local id=pick(rng,C.talents,used)
            used[id]=true
            result[#result+1]=id
        end
    end
    return result
end

function M.validate(st)
    local p=st.companions
    if p then
        assert((p.pity or 0)>=0 and (p.pity or 0)<C.pool.pity,"灵宠保底记录无效")
        assert(not p.adUsed or (p.adDay and p.adUsed>=0 and p.adUsed<=C.pool.ads),"灵宠视频次数无效")
        for k,lv in pairs(p.bookLevels or {}) do
            assert(p.claimed[k] and M.groups[tonumber(k)].levels[lv],"图鉴升级记录无效")
        end
    end
    assert(st.sequence.companions and st.sequence.companions>0 and st.random.companions and p and
        p.round>=1 and p.round<=st.sequence.companions and wish(p.wish) and
        p.misses>=0 and p.misses<C.pool.limit and #p.offers==3,"灵宠招募记录无效")
    local high=0
    for _,r in ipairs(p.offers) do
        assert(M.eligible[r.item] and (r.bought==0 or r.bought==1),"灵宠候选无效")
        if M.items[r.item].q==5 then high=high+1 end
    end
    assert(high<=1,"灵宠招募池无效")
    for k,v in pairs(p.claimed) do assert(M.groups[tonumber(k)] and v==1,"图鉴记录无效") end
    for uid,ids in pairs(p.talents) do
        local item,n=uid:match("^(%d+)_(%d+)$")
        local s=M.items[tonumber(item)]
        local growth=require("hero_pet_growth")
        assert(s and tonumber(n)>0 and tonumber(n)<=growth.serial(p,item,st.items[item] or 0) and #ids<=#s.chances,"灵宠记录无效")
        local seen={}
        for _,id in ipairs(ids) do
            assert(M.traits[id] and not seen[id],"灵宠天赋无效")
            seen[id]=true
        end
    end
    require("hero_pet_growth").validate(st)
end

function M.owns(st,old,s)
    local pet=old and old.pets and old.pets[s.id]
    local gone=st.companions and st.companions.retired
    return (tonumber(st.items[tostring(s.item)]) or 0)>0 or pet and pet.owned and not (gone and gone[s.id])
end

function M.canClaim(st,old)
    local claimed=st.companions and st.companions.claimed
    for _,g in ipairs(C.books) do
        if not claimed or not claimed[tostring(g.id)] then
            local complete=true
            for _,id in ipairs(g.members) do
                if not M.owns(st,old,M.items[id]) then complete=false;break end
            end
            if complete then return true end
        end
    end
    return false
end

local function addPet(st,s,grant,rng)
    local p,size=st.companions,0
    for _,def in ipairs(C.species) do size=size+(st.items[tostring(def.item)] or 0) end
    assert(size<200,"灵宠已满")
    grant(s.item,1)
    local uid=s.item.."_"..require("hero_pet_growth").serial(p,s.item,st.items[tostring(s.item)])
    p.talents[uid]=M.talents(s,rng)
    return uid
end

function M.gift(st,id,n,change)
    local s=assert(M.items[id],"该灵宠尚未开放")
    if not st.companions then
        st.sequence.companions=(st.sequence.companions or 0)+1
        M.apply(st,{action="open"},change)
    end
    local rng=random(st.random.companions or st.random.gear)
    for _=1,n do addPet(st,s,function(item,num) change(st,item,num) end,rng) end
    st.random.companions=rng.state
end

function M.apply(st,req,change,old)
    local p=st.companions
    local rng=random(st.random.companions or assert(st.random.gear,"请先进入主线"))
    local function spend(cost)
        assert((st.items[tostring(cost[1])] or 0)>=cost[2],"引魂玉不足")
        change(st,cost[1],-cost[2])
    end
    local out={action=req.action}
    local function grant(id,count)
        change(st,id,count)
        if st.progress then require("hero_progress").event(st,{type=6,itemId=id,count=count}) end
    end
    if not p then
        p={round=0,wish=0,misses=0,claimed={},talents={}}
        st.companions=p
        roll(st,p,rng)
    elseif req.action=="open" then error("招募已开启") end
    if req.action=="claim" then
        local g=assert(M.groups[req.id],"图鉴组合无效")
        local k=tostring(g.id)
        assert(not p.claimed[k],"奖励已领取")
        for _,id in ipairs(g.members) do assert(M.owns(st,old,M.items[id]),"灵宠尚未集齐") end
        p.claimed[k]=1
        out.grants={}
        for _,r in ipairs(g.rewards) do
            grant(r[1],r[2])
            out.grants[#out.grants+1]={itemId=r[1],count=r[2]}
        end
    elseif req.action=="book" then
        require("hero_pet_roster").upgradeBook(old,st,req,change)
    elseif req.action=="wish" then
        assert(wish(req.id),"不可选择此灵宠")
        p.wish=req.id
    elseif req.action=="refresh" or req.action=="video" or req.action=="buy" then
        assert(req.round==p.round,"候选已更新")
        if req.action~="buy" then
            if req.action=="video" then
                local v=M.refreshInfo(st)
                assert(req.videoCompleted==true and req.day==v.day and v.left>0,"视频未完成或今日次数已用完")
                p.adDay,p.adUsed=v.day,C.pool.ads-v.left+1
            else spend(C.pool.refresh) end
            roll(st,p,rng)
        else
            local r=assert(p.offers[req.slot],"候选无效")
            assert(r.item==req.id and r.bought==0,"该灵宠已被招募")
            local s=M.items[r.item]
            spend(s.price)
            out.uid=addPet(st,s,grant,rng)
            r.bought=1
            out.item=s.item
        end
    elseif req.action~="open" then
        require("hero_pet_growth").apply(st,req,old,change,rng,out)
    end
    st.random.companions=rng.state
    return out
end
return M
