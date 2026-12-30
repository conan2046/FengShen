-- 常规归墟只结算本层 reward。章预览、旧三场景进度均不参与结算。
local R=require("hero_resources")
local Rift=require("hero_rift")
local cfg=require("hero_abyss_config")
local M={cfg=cfg}
local victories=setmetatable({},{__mode="k"})
local indices={}
local function monsterGroups(source)
    if indices[source] then return indices[source] end
    local index={}
    for _,row in pairs(source) do
        local rows=index[row.group] or {}
        index[row.group]=rows
        rows[#rows+1]=row
    end
    for _,rows in pairs(index) do table.sort(rows,function(a,b)return a.order<b.order end) end
    indices[source]=index
    return index
end

function M.validate(v)
    assert(type(v)=="table" and math.tointeger(v.season) and v.season>0
        and math.tointeger(v.cleared) and v.cleared>=0 and v.cleared<=#cfg.costs,"归墟进度无效")
end

function M.passed(st)
    local v=st.gear.abyssFloor
    return v and v.season==Rift.rule.id and v.cleared or 0
end

function M.current(st)
    return cfg.floors[M.passed(st)+1]
end

function M.locked(row,passed,age)
    local ch=cfg.chapters[row.chapter]
    if age<ch.openTime then return "赛季第 "..ch.openTime.." 天开放" end
    if passed<row.unlock then
        return row.level==1 and "通关前一章解锁" or "通关第 "..(row.level-1).." 层解锁"
    end
end

local function check(st,req)
    local open,reason=Rift.seasonOpen(st,req.day)
    assert(open,reason)
    assert(req.action=="abyss" and req.op=="challenge","无效的归墟挑战")
    local row=assert(cfg.floors[req.floor],"归墟层数无效")
    local age=Rift.seasonAge(st,req.day)
    assert(not st.gear.rift.active,"请先完成或放弃未结束的器灵秘境")
    local passed=M.passed(st)
    local locked=M.locked(row,passed,age)
    assert(not locked,locked)
    assert(row.unlock==passed or row.id==passed and require("hero_duobao").open(st),"仅可重战最高通关层")
    assert(R.balance(st,cfg.keyId)>=row.cost,R.item(cfg.keyId).nameCN.."不足")
    return row
end

function M.request(st,id,day)
    local req={action="abyss",op="challenge",floor=id,day=day}
    check(st,req)
    return req
end

-- 同组按方案权重选一条，每条再按各怪物权重独立抽取。
local function pick(rng,list,step,weight)
    local total=0
    for i=1,#list,step do total=total+weight(list,i) end
    local n=rng:nextInt(total)
    for i=1,#list,step do
        n=n-weight(list,i)
        if n<0 then return list[i] end
    end
    error("归墟怪群权重异常")
end
local function variant(rows,i)return rows[i].weight end
local function role(pool,i)return pool[i+2] end
function M.schedule(row,rng,variants)
    local waves,t={},0
    for i,group in ipairs(row.waves[2]) do
        t=t+row.waves[1][i]
        local wave=waves[#waves]
        if not wave or wave.at~=t then
            wave={at=t,ids={}}
            waves[#waves+1]=wave
        end
        local chosen=pick(rng,monsterGroups(variants or cfg.variants)[group],1,variant)
        for _,spawn in ipairs(chosen.spawns) do
            local count=spawn[3]
            for _=1,count[1]+rng:nextInt(count[2]-count[1]+1) do
                wave.ids[#wave.ids+1]=pick(rng,spawn[4],3,role)
            end
        end
    end
    return waves
end

function M.fight(st,req,play,pets)
    local row=check(st,req)
    local seed=st.random.abyss or st.random.gear
    local rng=require("hero_random")(seed)
    local waves=M.schedule(row,rng)
    local activity={pets=pets,crowd=true,abyssTags=cfg.tags,roles=cfg.roles,seconds=row.seconds,scale=row.scale,attrs=row.attrs,
        bossSrc=require("hero_pasture").bossSrc,bossGoal=true,bossName="归墟首领",guardName="归墟守卫"}
    function activity.run(fight,report)
        report.total,report.wave=#waves,1
        function activity.reinforce(time)
            local wave=waves[report.wave+1]
            if wave and time*1000+1e-5>=wave.at then
                report.wave=report.wave+1
                return wave.ids
            end
        end
        return fight(1,{id=row.map,name=cfg.chapters[row.chapter].name},waves[1].ids,function()return 0 end)
    end
    local won,_,_,report=require("hero_rift_rooms").run(st,row,seed,nil,play,nil,nil,activity)
    if not won then return nil,report end
    local token={}
    victories[token]={id=row.id,seq=st.sequence.gear+1,seed=seed,nextSeed=rng.state,season=Rift.rule.id,day=req.day}
    return token,report
end

function M.apply(st,req)
    local row=check(st,req)
    local win=victories[req.result]
    assert(win and win.id==row.id and win.seq==st.sequence.gear and win.season==Rift.rule.id
        and win.seed==(st.random.abyss or st.random.gear),"归墟挑战无效或已结算")
    st.random.abyss=win.nextSeed
    -- 仅有胜场回执可计次。重战消耗同等密钥，不重复发放首通掉落，不重置进度。
    require("hero_duobao").victory(st)
    require("hero_depths").victory(st,win.day,row)
    if row.id==M.passed(st) then
        local key=tostring(cfg.keyId)
        st.items[key]=st.items[key]-row.cost
        return st,{grants={},powerIds={},riftLevel=row.powerLevel,repeatAbyss=true}
    end
    local nextState,receipt=R.reward(st,st.sequence.reward+1,{
        mode="abyss",day=req.day,stream="abyss",season=win.season,ids=row.groups,
        costs={{itemId=cfg.keyId,count=row.cost}},accepts=function()return true end,
        power={level=row.powerLevel,createdAt=req.now},
    })
    if #receipt.powerIds>0 then require("hero_spirit").checkBag(nextState) end
    nextState.gear.abyssFloor={season=win.season,cleared=row.id}
    receipt.riftLevel=row.powerLevel
    return nextState,receipt
end

function M.preview(st,chapter,id)
    local drops=require("hero_drops")
    local job=st.actor.profession
    local seen,ids={},{}
    local list=id and cfg.floors[id].groups or {cfg.chapters[chapter].preview}
    for _,group in ipairs(list) do
        for _,v in ipairs(drops.previewGroup(group,job,Rift.rule.id)) do
            local item=v.power and require("hero_special").resolve(v.id,job) or v.id
            if not seen[item] then seen[item]=true;ids[#ids+1]=item end
        end
    end
    return ids
end
return M
