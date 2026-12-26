-- 只从已保存的特权、开服日和正式配置读取资格。随机流在同一个奖励草稿内推进。
local cfg=require("hero_rift_config")
local marks=require("hero_rift_marks")
local random=require("hero_random")
local D=require("hero_drops")
local M={}
local cardLimit,events={},{}
for _,row in ipairs(cfg.cardLimits) do
    for _,k in ipairs(row.groups) do cardLimit[k]=cardLimit[k] or row end
end
for id in pairs(cfg.events) do events[#events+1]=id end
table.sort(events)
function M.perks(st,now)
    local flags={}
    for _,card in ipairs(st.privilegeCards or {}) do
        local def=cfg.cards[card.id]
        if def and (card.expireTime==0 or card.expireTime>now) then
            flags.any=true
            flags.ticketTiers=(flags.ticketTiers or 0)+def.ticketTiers
            for _,n in ipairs(def.perks) do flags[n]=true end
        end
    end
    return flags
end
local function open(e,r,now)
    local age=r.day-r.first+1
    local function reached(v)
        if v[1]==0 then return age>=v[2] end
        if v[1]==2 then return now>=v[2] end
        if v[1]==7 then return r.first*86400-28800>=v[2] end
        return false
    end
    for _,v in ipairs(e.starts) do if not reached(v) then return false end end
    for _,v in ipairs(e.ends) do
        if v[1]==2 then
            if now>v[2] then return false end
        elseif reached(v) then return false end
    end
    return true
end
local function eventDrops(st,plan,perks,draw)
    local r=st.gear.rift
    local f=plan.floor
    local stream=plan.stream
    if r.logDay~=r.day then r.logDay,r.log=r.day,{} end
    local log=r.log
    for _,id in ipairs(events) do
        local e=cfg.events[id]
        if open(e,r,plan.power.createdAt//1000) then
            if e.kind==24 then
                for _,a in ipairs(cfg.loot[f.id].activities) do
                    if a[1]==id then
                        local key="limit"..id
                        for _=1,plan.tickets do
                            for _,g in ipairs(a[2]) do draw({g},"event") end
                            if perks.any and (log[key] or 0)<e.limited[2] then
                                for _,g in ipairs(a[3]) do
                                    for _,reward in ipairs(draw({g},"event")) do
                                        if reward.itemId==e.limited[1] then log[key]=(log[key] or 0)+reward.count end
                                    end
                                end
                            end
                        end
                    end
                end
            elseif e.kind==38 then
                for _,row in ipairs(cfg.cardDrops) do
                    if row.param==e.param and row.mode==3001+f.season and f.level>=row.low and f.level<=row.high then
                        local groups=perks.any and row.vipPacks or row.packs
                        local odds=perks.any and row.vipRates or row.rates
                        for _=1,plan.tickets do for j,g in ipairs(groups) do
                            local rule=cardLimit[g]
                            local key,miss="pack"..g,"miss"..g
                            if rule and (log[key] or 0)<(perks.any and rule.vip or rule.normal) then
                                local n=(log[miss] or 0)+1
                                local win=rule.pity>0 and n>=rule.pity
                                if n>rule.skip and not win then
                                    local rng=random(st.random[stream])
                                    win=rng:nextInt(10000)<odds[j]
                                    st.random[stream]=rng.state
                                end
                                if n>rule.skip and win and #draw({g},"event")>0 then
                                    log[key],log[miss]=(log[key] or 0)+1,0
                                else log[miss]=n end
                            end
                        end end
                        break
                    end
                end
            end
        end
    end
end
function M.monsterGroups(f,id,roles)
    if id<0 then
        for _,v in ipairs(cfg.loot[f.id].machines) do
            if v[1]==-id then return v[2] end
        end
        return {}
    end
    local groups={}
    local function append(rows,key)
        for _,v in ipairs(rows) do
            if v[1]==key then
                for _,g in ipairs(v[2]) do groups[#groups+1]=g end
                return
            end
        end
    end
    append(cfg.loot[f.id].monsterIds,id)
    append(f.monsterDrops,(roles or cfg.monsters)[id].kind)
    return groups
end
function M.roll(st,plan,grant,preview)
    local f,stream=plan.floor,plan.stream
    local perks=plan.baseOnly and {} or M.perks(st,plan.power.createdAt//1000)
    local result,ids={},{}
    st.random[stream]=st.random[stream] or plan.seed
    local function draw(groups,kind,split)
        local list
        list,st.random[stream]=D.randomized(groups,st.actor.profession,st.random[stream],f.season,nil,split)
        for _,g in ipairs(list) do
            if kind~="gift" and g.kind=="item" and g.itemId>=301001 and g.itemId<=303020 then
                require("hero_gems").distribute(st,g)
            end
            if kind=="gift" then g.gift=true end
            if g.kind=="power" then
                assert(kind~="event","限时奖励类型异常")
                grant(st,g,plan,st.actor.profession,ids)
            end
            result[#result+1]=g
        end
        return list
    end
    local cache={}
    for _,id in ipairs(plan.path or plan.kills) do
        cache[id]=cache[id] or M.monsterGroups(f,id,plan.roles)
        if #cache[id]>0 then
            for _=1,plan.tickets do draw(cache[id],"monster") end
        end
    end
    if preview then return result end
    local boss={table.unpack(f.groups)}
    for _,v in ipairs(cfg.loot[f.id].specials) do
        if perks[v[1]] then for _,g in ipairs(v[2]) do boss[#boss+1]=g end end
    end
    for _=1,plan.tickets do draw(boss,"boss",#f.groups) end
    if #plan.hunt>0 then draw(plan.hunt,"hunt") end
    for _,g in ipairs(result) do
        if cfg.marks[g.itemId] then marks.grant(st,g,stream) end
    end
    if not plan.baseOnly then eventDrops(st,plan,perks,draw) end
    if plan.gift then draw({plan.gift},"gift") end
    for _,group in ipairs(plan.gifts or {}) do draw({group},"gift") end
    for _,g in ipairs(result) do
        if cfg.marks[g.itemId] and not g.markIds then marks.grant(st,g,stream) end
    end
    if #ids>0 and not plan.checkAfterSalvage then require("hero_spirit").checkBag(st) end
    return result,ids
end
return M
