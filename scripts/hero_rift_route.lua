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

return function(floor,seed,fight,choose,cleared)
    local doors,kills,souls={}, {},0
    local route,rng=random(seed),random(seed)
    local prev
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
        local value={}
        for _,r in ipairs(map.soulsByType) do value[r[1]]=r[2] end
        for _,group in ipairs(map.waves) do
            if fight and souls>=floor.souls then break end
            local rows=cfg.enemies[group]
            if rows then
                local pending={}
                local wave=pick(rng,rows.pool,function(r)return r[1] end)
                for _,spawn in ipairs(wave[2]) do
                    local pool=spawn[2]
                    for _=1,spawn[1] do
                        if souls>=floor.souls then break end
                        local v=rng:nextInt(1000)
                        for j=1,#pool-2,3 do
                            if v<pool[j+2] then
                                local role=cfg.monsters[pool[j]]
                                if role and fight then
                                    pending[#pending+1]=role.id
                                elseif role then
                                    kills[#kills+1]=role.id
                                    souls=souls+(value[role.id] or value[role.kind] or 0)
                                end
                                break
                            end
                        end
                    end
                end
                if #pending>0 then
                    local ok=fight(i,map,pending,function(mid)
                        kills[#kills+1]=mid
                        souls=souls+(value[mid] or value[cfg.monsters[mid].kind] or 0)
                        return souls
                    end)
                    if not ok then return nil,doors,souls end
                end
            end
        end
        if cleared then cleared(i,map) end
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
