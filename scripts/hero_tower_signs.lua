-- 本局手牌是签编号数组。三格先后排除已选和已展示，随机流不消耗主线掉落种子。
local C=require("hero_tower_config")
local M={names={"护盾","回春","重击","铁壁","雷罚","封灵"}}
local mates={}
for i,l in ipairs(C.links) do
    if i<=20 then mates[l.left],mates[l.right]=l.right,l.left end
end
function M.rank(p,i)
    return (i==p.main or i==p.aux) and p.points[tostring(i)] or 0
end
function M.plus(p,id)
    local card=C.cards[id]
    return card.school>0 and M.rank(p,card.school)>=card.node
end
function M.held(hand)
    local h,links={},{}
    for _,id in ipairs(hand) do h[id]=true end
    for i,l in ipairs(C.links) do links[i]=h[l.left] and h[l.right] end
    return h,links
end
function M.offer(p,f)
    local run=p.run
    if C.cadence[#run.hand+1]~=f.floor-run.start+1 then return end
    local rng=require("hero_random")(run.seed)
    local used=M.held(run.hand)
    local function allowed(id)
        return not used[id] and (id>40 or id%4~=0 or M.rank(p,C.cards[id].school)>=3)
    end
    local function pool(s)
        local list={}
        for id=s*4-3,s*4 do
            if allowed(id) then
                for _=1,C.cards[id].weight do list[#list+1]=id end
            end
        end
        return list
    end
    local out={}
    local function add(list)
        if #list==0 then
            for i=47,58 do if not used[i] then list[#list+1]=i end end
        end
        local id=list[1+rng:nextInt(#list)]
        out[#out+1]=id
        used[id]=true
    end
    local primary=pool(p.main)
    if #primary==0 then primary=pool(p.aux)
    elseif p.wish and not used[p.wish] then
        if #run.hand==2 then primary={p.wish}
        elseif #run.hand<2 then
            primary[#primary+1]=p.wish
            primary[#primary+1]=p.wish
        end
    end
    add(primary)
    local counter=40+f.phases[1]
    add(used[counter] and {} or {counter})
    local targets={}
    for _,id in ipairs(run.hand) do
        local partner=mates[id]
        if partner and allowed(partner) then
            if id==p.wish then targets={partner};break end
            targets[#targets+1]=partner
        end
    end
    if #targets>0 and rng:nextInt(100)<C.linkRates[M.rank(p,p.main)+1] then add(targets)
    elseif rng:nextInt(100)<C.auxRates[M.rank(p,p.aux)+1] then add(pool(p.aux))
    else
        local others={}
        for i=1,#C.schools do if i~=p.main and i~=p.aux then others[#others+1]=i end end
        add(pool(others[1+rng:nextInt(#others)]))
    end
    run.offer=out
    run.seed=rng.state
end
return M
