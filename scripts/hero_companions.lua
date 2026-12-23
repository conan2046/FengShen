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
local function roll(p,rng)
    local high=false
    p.round=p.round+1
    p.offers={}
    for i=1,3 do
        local id=pick(rng,high and C.pool.low or C.pool.normal)
        if M.items[id].q==5 then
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
        roll(p,rng)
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
    elseif req.action=="wish" then
        assert(wish(req.id),"不可选择此灵宠")
        p.wish=req.id
    elseif req.action=="refresh" or req.action=="buy" then
        assert(req.round==p.round,"候选已更新")
        if req.action=="refresh" then
            spend(C.pool.refresh)
            roll(p,rng)
        else
            local r=assert(p.offers[req.slot],"候选无效")
            assert(r.item==req.id and r.bought==0,"该灵宠已被招募")
            local size=0
            for _,s in ipairs(C.species) do size=size+(st.items[tostring(s.item)] or 0) end
            assert(size<200,"灵宠已满")
            local s=M.items[r.item]
            spend(s.price)
            grant(s.item,1)
            r.bought=1
            out.uid=s.item.."_"..require("hero_pet_growth").serial(p,s.item,st.items[tostring(s.item)])
            p.talents[out.uid]=M.talents(s,rng)
            out.item=s.item
        end
    elseif req.action~="open" then
        require("hero_pet_growth").apply(st,req,old,change,rng,out)
    end
    st.random.companions=rng.state
    return out
end
return M
