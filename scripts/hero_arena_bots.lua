-- 纯数据匹配。显示排序和结算档位分离，周次由宿主按服务器日历传入。
local cfg=require("hero_arena_config")
local Random=require("hero_random")
local Gear=require("hero_gear")
local titles=require("hero_realm_config").titles
local M={}
local teams,order,all={},{},{}
local family={"陆","柳","姜","秦","白","顾","苏","沈","宋","楚"}
local middle={"清","凌","若","青","寒","千","长","逐","晚","知"}
local names={"云","月","星","羽","风","雪","尘","霜","山","舟"}
local faces={"012","014","021","022","026","032","037","039","024","027"}
local function indexTeams()
    if #all>0 then return end
    for id,bot in pairs(cfg.bots) do
        if not teams[bot.team] then
            teams[bot.team]={weak={},other={}}
            order[#order+1]=bot.team
        end
        local pool=teams[bot.team][bot.score<cfg.rule.baseScore and "weak" or "other"]
        pool[#pool+1]=id
        all[#all+1]=id
    end
    table.sort(order)
    table.sort(all)
    for _,pool in pairs(teams) do table.sort(pool.weak);table.sort(pool.other) end
end

function M.team(week)
    indexTeams()
    assert(math.tointeger(week) and week>=1 and week<=53)
    return order[week%#order+1]
end
local function entry(id)
    return {uid="bot:"..id,bot=id,score=cfg.bots[id].score}
end
function M.profile(id)
    local b=cfg.bots[id]
    local row=entry(id)
    local n=(id-1)*317%1000
    row.name=family[n//100+1]..middle[n//10%10+1]..names[n%10+1]
    row.face=faces[b.head%#faces+1]
    row.title=titles[b.title]
    return row
end

-- 装备仅按需展开。重新打开、查看资料和开战使用相同种子。
function M.build(id)
    local b=assert(cfg.bots[id])
    local seed=(id*2654435761)&0xffffffff
    local rng=Random(seed==0 and 1 or seed)
    -- 机器人没有主线首通记录，按零进度计算外观收藏加成。
    local st={actor={profession=b.job,title=b.title,level=b.level,experience=0},
        gear={worn={},cleared=0},skills={active={},passive={},points={}}}
    for i,cid in ipairs(b.equipment) do
        local slot=Gear.item(cid).slot
        assert(not st.gear.worn[slot],"机器人装备部位重复")
        st.gear.worn[slot]=Gear.build(cid,b.level,rng,i)
    end
    for i,s in ipairs(b.skills) do st.skills.active[tostring(i)]=s[1] end
    for i,s in ipairs(b.passives) do st.skills.passive[tostring(i)]=s end
    return st
end

function M.band(rank)
    for i=#cfg.ranks,1,-1 do if rank>=cfg.ranks[i].rank then return cfg.ranks[i] end end
    error("无效擂台名次")
end
-- humans 是去重的公开排行摘要，不包含背包、货币和私有存档。
function M.board(humans)
    indexTeams()
    local rows,index={},{}
    for _,id in ipairs(all) do rows[#rows+1]=entry(id) end
    for _,v in ipairs(humans) do rows[#rows+1]=v end
    table.sort(rows,function(a,b)
        if a.score==b.score then return a.uid<b.uid end
        return a.score>b.score
    end)
    for i,v in ipairs(rows) do
        assert(not index[v.uid],"擂台编号重复")
        index[v.uid]=i
    end
    return rows,index
end

local function take(pool,count,rng,used)
    local candidates={}
    for _,id in ipairs(pool) do
        if not used["bot:"..id] then candidates[#candidates+1]=id end
    end
    local out={}
    for i=1,math.min(count,#candidates) do
        local row=entry(table.remove(candidates,rng:nextInt(#candidates)+1))
        used[row.uid]=true
        out[i]=row
    end
    return out
end
function M.group(week,first,rng,used)
    local pool=teams[M.team(week)]
    used=used or {}
    local group=take(pool.other,first and 2 or 0,rng,used)
    for _,row in ipairs(take(pool.weak,5-#group,rng,used)) do group[#group+1]=row end
    table.sort(group,function(a,b)
        if a.score==b.score then return a.bot<b.bot end
        return a.score>b.score
    end)
    return group
end

function M.nearest(score)
    indexTeams()
    local ids={table.unpack(all)}
    table.sort(ids,function(a,b)
        local x,y=math.abs(cfg.bots[a].score-score),math.abs(cfg.bots[b].score-score)
        return x<y or x==y and a<b
    end)
    local list={}
    for i=1,5 do list[i]={uid=entry(ids[i]).uid,slot=i} end
    return list
end

function M.search(rows,rank,week,losses,rng)
    local used,list={[rows[rank].uid]=true},{}
    local function add(slot,row)
        used[row.uid]=true
        list[slot]={uid=row.uid,slot=slot}
    end
    for i,r in ipairs(M.band(rank).slots) do
        local lo,hi=math.max(1,rank-r.high),math.min(#rows,rank-r.low)
        if hi>=lo then
            local start=rng:nextInt(hi-lo+1)
            for n=0,hi-lo do
                local row=rows[lo+(start+n)%(hi-lo+1)]
                if not used[row.uid] then add(i,row);break end
            end
        end
    end
    -- 保底单独均匀抽取，不能从按分数排好的候补里只取最高分。
    if losses>=3 then
        local weak=take(teams[M.team(week)].weak,1,rng,used)
        add(5,assert(weak[1],"守擂池不足"))
    end
    local fallback
    for i=1,5 do
        if not list[i] then
            fallback=fallback or M.group(week,false,rng,used)
            add(i,assert(table.remove(fallback,1),"守擂池不足"))
        end
    end
    return list
end
return M
