-- 普通及 S1 共用路线。传入 fight 时只收死亡回调，省略时仅供全楼层配置检查。
local cfg=require("hero_rift_config")
local random=require("hero_random")

local function pick(rng,list,weight)
    local total=0
    for _,v in ipairs(list) do total=total+weight(v) end
    local n=rng:nextInt(total)
    for _,v in ipairs(list) do
        n=n-weight(v)
        if n<0 then return v end
    end
end

local function choices(rng,section,prev)
    local a,b=section[1],section[2] or section[1]
    if #section>2 then
        local function weight(k) return k~=prev and cfg.groups[k].weight or 0 end
        a=pick(rng,section,weight)
        b=pick(rng,section,function(k) return k~=a and weight(k) or 0 end)
    end
    local first=pick(rng,cfg.groups[a].maps,function(v)return v[2] end)[1]
    local second=pick(rng,cfg.groups[b].maps,function(v)return v[1]~=first and v[2] or 0 end)[1]
    return a,cfg.maps[first],b,cfg.maps[second]
end

-- 热更先确定房间的敌群，再按每个出生点的数量范围和相对权重抽角色。
-- 旧局没有波次时间和数量上限，保留原千分阈值及随机数消费顺序。
local function rollWave(rng,spawns,old)
    local ids={}
    for _,spawn in ipairs(spawns) do
        local n,pool,hi=table.unpack(spawn)
        if not old and hi then n=n+rng:nextInt(hi-n+1) end
        local total=0
        for j=3,#pool,3 do total=total+pool[j] end
        for _=1,n do
            local v=rng:nextInt(old and 1000 or total)
            for j=1,#pool-2,3 do
                if v<pool[j+2] then
                    ids[#ids+1]=pool[j]
                    break
                end
                if not old then v=v-pool[j+2] end
            end
        end
    end
    return ids
end

local function variant(rng,group)
    return pick(rng,cfg.enemies[group].pool,function(r)return r[1] end)[2]
end

return function(floor,seed,fight,choose,cleared,old,oldBoss)
    local doors,kills,souls={}, {},0
    local route,rng=random(seed),random(seed)
    local prev
    local value={}
    local function confirm(mid)
        kills[#kills+1]=mid
        souls=souls+(value[mid] or value[cfg.monsters[mid].kind] or 0)
        return souls
    end
    local i=0
    while souls<floor.souls do
        i=i+1
        assert(i<=floor.souls+#floor.route,"秘境路线无法集满魂力")
        local section=floor.route[math.min(i,#floor.route)]
        local a,left,b,right=choices(route,section,prev)
        local map=left
        prev=a
        if i>1 then
            if choose then
                local id=choose(i,left,right)
                assert(id==left.id or id==right.id,"传送门已变化")
                if id==right.id then map,prev=right,b end
            elseif right.stars>left.stars then map,prev=right,b end
            doors[#doors+1]=map.stars
        end
        value={}
        for _,r in ipairs(map.soulsByType) do value[r[1]]=r[2] end
        if old then
            for _,group in ipairs(map.waves) do
                if souls>=floor.souls then break end
                local ids=rollWave(rng,variant(rng,group),true)
                if #ids>0 and not fight(i,map,ids,confirm) then return nil,doors,souls end
            end
        else
            local waves={}
            for j,group in ipairs(map.waves) do waves[j]=variant(rng,group) end
            for j,spawns in ipairs(waves) do waves[j]=rollWave(rng,spawns) end
            if fight then
                if not fight(i,map,waves[1],confirm,nil,waves) then return nil,doors,souls end
            else
                for _,ids in ipairs(waves) do
                    if souls>=floor.souls then break end
                    for _,mid in ipairs(ids) do confirm(mid) end
                end
            end
        end
        if cleared then cleared(i,map) end
    end
    if not old and not oldBoss then
        local function group(id) return rollWave(rng,variant(rng,id)) end
        local ids=group(cfg.guards[floor.season+1].enemyGroup)
        -- 沿用末房魂值表。随从和召唤物只在实际击杀时登记，不预发。
        if fight then
            if not fight(i+1,nil,ids,confirm,nil,nil,group) then return nil,doors,souls end
        else
            for _,id in ipairs(ids) do confirm(id) end
        end
        return kills,doors,souls
    end
    if fight then
        if not fight(i+1,nil,{floor.boss},function(mid)
            assert(mid==floor.boss)
            kills[#kills+1]=mid
            return souls
        end) then return nil,doors,souls end
        return kills,doors,souls
    end
    kills[#kills+1]=floor.boss
    return kills,doors,souls
end
