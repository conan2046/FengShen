-- 神通符文。只操作资源事务的草稿，抽取与背包共用提交点。
local C=require("hero_rune_config")
local S=require("hero_skill_config")
local book=require("hero_synergy")
local P=C.pool
local R={cfg=C,colors={0x25659a,0x884798,0xa47914,0xc34d1f},names={"精良","稀有","史诗","传奇"}}
local pools={}
for i,d in pairs(C.drops) do
    local total=0
    for _,a in ipairs(d.cards) do total=total+a[2] end
    pools[i]=total
end
function R.tier(id,q) return C.tiers[id*10+q] end
-- 神通、召唤与领奖按同一门神通、同一枚玉符命名。碎片与成符沿用各自的物品编号。
function R.name(id)
    local v=C.runes[id]
    return require("hero_skill").byId[v.parent].name.."·"..v.nameCN
end
function R.item(id)
    local tier=C.tiers[id]
    local v=C.runes[tier and tier.rune or id]
    if not v then return end
    if not tier then
        return v.nameCN.."碎片","用以修炼「"..R.name(id).."」，提升符文等级。",id,0
    end
    return R.name(v.id),R.names[tier.grade].."符文。"..tier.definitionCN,v.id,tier.grade
end
function R.tasksRemaining(st)
    -- tGTask 前 136 条从 1001 连续编号，最后一条 1136 同时发放首枚符文。
    return require("hero_main_task").stageRemaining(st,1000+S.runeTask)
end
function R.open(st) return R.tasksRemaining(st)==0 end
function R.count(st,id) return tonumber(st.items[tostring(id)]) or 0 end
function R.info(st,id)
    local x=st.skills
    local a=x and x.runes and x.runes[tostring(id)]
    if a then return tonumber(a.q),tonumber(a.lv),tonumber(a.asc) end
    return 0,0,0
end
function R.equipped(st,sid)
    local x=st.skills
    return x and x.chosen and tonumber(x.chosen[tostring(sid)])
end
function R.daily(st,day)
    local d=st.skills and st.skills.summon
    local fresh=not d or tonumber((day:gsub("-","")))>tonumber(d.date)
    return {free=fresh and 0 or tonumber(d.free),used=fresh and 0 or tonumber(d.used),
        ad=fresh and 0 or tonumber(d.ad or 0),
        counter=d and tonumber(d.counter) or 0,total=d and tonumber(d.total) or 0}
end
function R.videoAvailable(d)
    if d.ad>=P.adTime or d.used>=P.limit or not (sdk and sdk.ShowRewardVideoAd) then return false end
    local game=require("gameui")
    return game.AdPolicy.enabled and game.gameShowAd~=nil
end
function R.price(st,day,n,video)
    local d=R.daily(st,day)
    local cost=assert(({[1]=P.single,[10]=P.ten,[100]=P.hundred})[n],"召唤次数无效")
    local free=d.free<P.free
    local amount=(video or free) and n==1 and 0 or cost[2]
    local why,missing=nil,0
    if st.skills and st.skills.summon and tonumber((day:gsub("-","")))<tonumber(st.skills.summon.date) then why="设备日期异常"
    elseif d.used+n>P.limit then why="今日召唤次数不足"
    elseif video and (n~=1 or d.ad>=P.adTime) then why="视频召唤次数不足或非单抽"
    elseif R.count(st,cost[1])<amount then
        missing=amount-R.count(st,cost[1])
        why="唤法符卷不足"
    end
    return amount,why,d,cost[1],missing
end
function R.buyLimit(st)
    local id=P.single[1]
    local space=require("hero_resources").item(id).ownnum-R.count(st,id)
    return math.max(0,math.min(space,R.count(st,P.coin[1])//P.coin[2]))
end
local function valid(n,lo,hi)
    return type(n)=="number" and math.tointeger(n) and n>=lo and n<=hi
end
function R.validate(st)
    local x=st.skills
    if x.upgradeAll~=nil then
        assert(R.open(st) and (x.upgradeAll==0 or x.upgradeAll==1),"符文升级范围无效")
    end
    if x.drawCount or x.skip then
        assert(R.open(st) and (x.drawCount==1 or x.drawCount==10 or x.drawCount==100)
            and (x.skip==0 or x.skip==1),"召唤偏好无效")
    end
    for key,value in pairs(x.read or {}) do
        local s=require("hero_skill").byId[tonumber(key)]
        assert(s and tostring(s.id)==key and s.level<=st.actor.level and value==1,"神通阅读记录无效")
    end
    if x.runes or x.summon or x.chosen or x.resonance then assert(R.open(st),"符文未开放") end
    book.validate(st)
    for k,a in pairs(x.runes or {}) do
        local spec=C.runes[tonumber(k)]
        assert(spec and k==tostring(spec.id) and st.actor.level>=spec.unlock and valid(a.q,1,4)
            and valid(a.lv,1,R.tier(spec.id,a.q).limit) and valid(a.asc,0,a.q==4 and #C.ascend or 0),"符文记录无效")
    end
    for k,id in pairs(x.chosen or {}) do
        assert(C.runes[id] and tostring(C.runes[id].parent)==k and R.info(st,id)>0,"符文归属错误")
    end
    local d=x.summon
    if d then
        assert(valid(d.date,10000101,99991231) and valid(d.total,1,9007199254740991) and valid(d.used,1,P.limit)
            and valid(d.free,0,math.min(P.free,d.used)) and valid(d.counter,0,P.majorAt-1)
            and valid(d.ad or 0,0,math.min(P.adTime,d.used-d.free))
            and d.used<=d.total and d.counter<=d.total and st.random.rune,"召唤记录无效")
    end
    for _,name in ipairs({"seenActive","seenPassive"}) do
        if x[name] then assert(valid(x[name],0,st.actor.level),"神通阅读记录无效") end
    end
end
local function draw(st,req,change)
    local n=req.count
    local video=req.video==true
    assert(not video or req.videoCompleted==true,"请完整观看视频")
    local amount,why,d,item=R.price(st,req.day,n,video)
    assert(not why,why)
    assert(req.cost==amount and (req.coins or 0)==0,"召唤消耗已变化，请重新确认")
    if video then d.ad=d.ad+1
    elseif amount==0 then d.free=d.free+1
    else change(st,item,-amount) end
    local rng=require("hero_random")(st.random.rune or st.random.gear)
    local results={}
    for i=1,n do
        local nextDraw=d.counter+1
        local group=nextDraw==P.majorAt and P.major or nextDraw==P.minorAt and P.minor or P.normal
        local roll=rng:nextInt(pools[group])
        local a
        for _,pair in ipairs(C.drops[group].cards) do
            roll=roll-pair[2]
            if roll<0 then a=C.tiers[pair[1]];break end
        end
        assert(a and a.card==a.id,"召唤配置无效")
        local row={id=a.rune,q=a.grade,card=a.card}
        if a.grade<4 and R.info(st,a.rune)>=a.grade then
            local count=R.count(st,a.card)
            if count>0 then change(st,a.card,-count) end
            row.fragments=(count+1)*a.fragment
            change(st,a.rune,row.fragments)
        else change(st,a.card,1) end
        results[i]=row
        d.counter=a.itemQuality>=5 and 0 or nextDraw
    end
    d.used,d.total=d.used+n,d.total+n
    d.date=tonumber((req.day:gsub("-","")))
    st.skills.summon=d
    require("hero_encounter").record(st,"rune",#results,req.day)
    st.random.rune=rng.state
    return {action="summon",results=results}
end
function R.options(st,id)
    local q,lv,asc=R.info(st,id)
    if tonumber(st.actor.level)<C.runes[id].unlock then return end
    local better
    for j=4,q+1,-1 do
        local a=R.tier(id,j)
        if R.count(st,a.card)>=a.count then better=j;break end
    end
    local upgrade=q>0 and lv<R.tier(id,q).limit and R.count(st,id)>=C.level[lv+1].cost
    local ascend=q==4 and C.ascend[asc+1] and R.count(st,R.tier(id,4).card)>=C.ascend[asc+1].cost
    return better,upgrade,ascend
end
-- 明细预览和实际扣除共用逐级价格，不能把不同符文的碎片混用。
function R.upgradePlan(st,id,all,single)
    local rows,total,levels,missing={},0,0,nil
    for _,skill in ipairs(S.active) do
        if all or skill.id==C.runes[id].parent then
            for _,v in ipairs(skill.variants) do
                local q,lv=R.info(st,v)
                if q>0 and (not single or id==v) then
                    local have,used,target=R.count(st,v),0,lv
                    while target<R.tier(v,q).limit do
                        local cost=C.level[target+1].cost
                        if used+cost>have then
                            missing=missing or {id=v,need=cost}
                            break
                        end
                        target,used=target+1,used+cost
                        if single then break end
                    end
                    if target>lv then
                        rows[#rows+1]={id=v,cost=used,level=target}
                        total,levels=total+used,levels+target-lv
                    end
                end
            end
        end
    end
    return rows,total,levels,missing
end
function R.unread(st,s)
    local x=st.skills or {}
    local old=tonumber(x[s.slot and "seenActive" or "seenPassive"] or 0)
    return s.level<=tonumber(st.actor.level) and s.level>old and not (x.read and x.read[tostring(s.id)])
end
function R.apply(st,req,change)
    local x,op=st.skills,req.action
    if op=="readActive" or op=="readPassive" then
        local s=require("hero_skill").byId[req.id]
        assert(s and (s.slot~=nil)==(op=="readActive") and s.level<=st.actor.level,"神通尚未解锁")
        x.read=x.read or {}
        x.read[tostring(s.id)]=1
        return {action=op}
    end
    assert(R.open(st),"完成固定任务后开启符文")
    if op=="runeUpgradeScope" then
        assert(type(req.all)=="boolean","符文升级范围无效")
        x.upgradeAll=req.all and 1 or 0
        return {action=op}
    end
    if op=="runeSettings" then
        assert(type(req.skip)=="boolean" and (req.count==1 or req.count==10 or req.count==100),"召唤偏好无效")
        x.drawCount,x.skip=req.count,req.skip and 1 or 0
        return {action=op}
    end
    if op=="resonate" or op=="claimRank" or op=="activateThrough" or op=="lightRune" or op=="convertRunes" then
        return book.apply(st,req,change)
    end
    if op=="buyScroll" then
        assert(valid(req.count,1,R.buyLimit(st)),"可购数量已变化，请重新确认")
        assert(req.coins==req.count*P.coin[2],"价格已变化，请重新确认")
        change(st,P.coin[1],-req.coins)
        change(st,P.single[1],req.count)
        return {action=op,count=req.count}
    end
    if op=="summon" then return draw(st,req,change) end
    x.runes=x.runes or {}
    x.chosen=x.chosen or {}
    local id=req.id
    local spec=assert(C.runes[id],"未知符文")
    assert(st.actor.level>=spec.unlock,"神通尚未解锁")
    local key,parent=tostring(id),tostring(spec.parent)
    local a=x.runes[key]
    local q,lv,asc=R.info(st,id)
    local better,_,ascend=R.options(st,id)
    local result={action=op,id=id}
    if op=="activate" then
        assert(better and req.q==better,"缺少对应品质的符文")
        local cost=R.tier(id,better)
        change(st,cost.card,-cost.count)
        x.runes[key]={q=better,lv=math.max(1,lv),asc=asc}
        local gained=0
        for j=1,math.min(3,better) do
            local card=R.tier(id,j)
            local n=R.count(st,card.card)
            if n>0 then change(st,card.card,-n);gained=gained+card.fragment*n end
        end
        if gained>0 then change(st,id,gained) end
        result.fragments=gained
    elseif op=="removeRune" then
        assert(x.chosen[parent]==id,"未装备此符文")
        x.chosen[parent]=nil
    elseif op=="wear" then
        assert(q>0,"请先激活符文")
        x.chosen[parent]=id
        if req.slot then
            assert(require("hero_skill").byId[spec.parent].slot==req.slot,"神通槽不匹配")
            x.active[tostring(req.slot)]=spec.parent
        end
    elseif op=="ascend" then
        assert(ascend,"飞升材料不足或已满阶")
        change(st,R.tier(id,4).card,-C.ascend[asc+1].cost)
        a.asc=asc+1
    elseif op=="upgrade" or op=="bulk" then
        local plan,_,changed=R.upgradePlan(st,id,op=="bulk" and req.all,op=="upgrade")
        for _,row in ipairs(plan) do
            change(st,row.id,-row.cost)
            x.runes[tostring(row.id)].lv=row.level
        end
        assert(changed>0,"暂无可升级的符文")
        result.levels=changed
    else error("未知符文操作") end
    return result
end

-- 源表逐档校验过攻防生命三项等值。主界面与战斗共用这些属性行，镶嵌不重复计入。
function R.baseBonus(st,id)
    local q,lv,asc=R.info(st,id)
    if q==0 then return 0 end
    return C.level[lv].base+R.tier(id,q).base+(asc>0 and C.ascend[asc].base or 0)
end
function R.baseBonuses(st)
    local total=0
    for k in pairs(st.skills and st.skills.runes or {}) do
        total=total+R.baseBonus(st,tonumber(k))
    end
    if total==0 then return {},0 end
    return {{type=4,scale=total},{type=5,scale=total},{type=6,scale=total}},total
end
function R.attributes(st)
    local x=st.skills
    local rows,total=R.baseBonuses(st)
    local function append(list,rune)
        for _,v in ipairs(list) do
            -- 原表五雷正法的史诗暴击指向同槽另一招，按本符文所属神通修正作用域。
            local arg=rune==1043 and v[1]==26 and v[5]==1050 and C.runes[rune].parent or v[5]
            rows[#rows+1]={type=v[1],up=v[2],scale=v[3],res=v[4],arg=arg}
        end
    end
    for _,sid in pairs(x.active) do
        local id=R.equipped(st,tonumber(sid))
        if id then
            local q,_,asc=R.info(st,id)
            for j=1,q do append(R.tier(id,j).attrs,id) end
            if asc>0 then append(C.bonus[id].levels[asc]) end
        end
    end
    return rows,total
end

function R.dots(st,day)
    local x=st.skills or {}
    local lv=tonumber(st.actor.level)
    local d={nodes={},slots={},runes={},groups={}}
    if lv<S.level then return d end
    local open=R.open(st)
    for _,s in ipairs(S.active) do
        if lv>=s.level then
            local empty=not (x.active and x.active[tostring(s.slot)])
            d.groups[s.slot]=empty
            local dot=empty or R.unread(st,s)
            for _,id in ipairs(s.variants) do
                if open then
                    local better,up,asc=R.options(st,id)
                    local canWear=R.info(st,id)>0 and not R.equipped(st,s.id)
                    d.runes[id]=not not (better or up or asc or canWear)
                    dot=dot or d.runes[id]
                    d.upgrade=d.upgrade or up
                end
            end
            d.nodes[s.id]=dot
            d.tree=d.tree or dot
        end
    end
    local fresh=false
    for _,s in ipairs(S.passive) do if R.unread(st,s) then fresh=true end end
    local skill=require("hero_skill")
    local _,nextLevel,openArtifact=skill.artifact(st)
    d.artifact=openArtifact and nextLevel and R.count(st,nextLevel.item)>=nextLevel.count
    d.tree=d.tree or d.artifact
    for slot=1,4 do
        d.slots[slot]=skill.slot(st,slot) and (fresh or not (x.passive and x.passive[tostring(slot)]))
        d.tree=d.tree or d.slots[slot]
    end
    if open then
        local daily=R.daily(st,day)
        d.summon=daily.used<P.limit and (daily.free<P.free or R.videoAvailable(daily))
        for i in ipairs(S.groups) do if book.dot(st,i) then d.book=true;break end end
    end
    d.tree=d.tree or d.summon or d.book
    d.peak=require("hero_skill").read(st).left>0
    d.any=d.tree or d.peak
    return d
end
return R
