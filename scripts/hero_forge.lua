-- 铸造属于单件，专精属于角色。原始词条永不就地加星，统一从实例派生。
local C=require("hero_forge_config")
local random=require("hero_random")
local rule=C.rule[1]
local M={cfg=C,rule=rule,pool={},offers={}}
local levels,buffs={},{}
for _,v in pairs(C.levels) do
    levels[v.quality]=levels[v.quality] or {}
    levels[v.quality][v.level]=v
end
for _,v in pairs(C.buffs) do
    buffs[v.group]=buffs[v.group] or {}
    buffs[v.group][v.level]=v
end
for id in pairs(C.pool) do M.pool[#M.pool+1]=id end
table.sort(M.pool)
for id in pairs(C.shop) do M.offers[#M.offers+1]=id end
table.sort(M.offers)

function M.remaining(week,id)
    local limit=C.shop[id].limit
    if limit==0 then return nil end
    return math.max(0,limit-((week.purchases or {})[tostring(id)] or 0))
end

function M.shop(st,req,change)
    local r=st.gear.rift
    local receipt={grants={},powerIds={}}
    local R=require("hero_resources")
    local function grant(id,level,n)
        local award=R.grantKeySpirit(st,id,level,req.now,"riftStore",n)
        for _,v in ipairs(award.grants) do table.insert(receipt.grants,v) end
        for _,v in ipairs(award.powerIds) do table.insert(receipt.powerIds,v) end
        receipt.riftLevel=level
    end
    if req.op=="ancientGift" then
        local n=req.count
        local entry=assert(C.pool[req.item],"请选择普通太古器灵")
        assert(type(n)=="number" and math.tointeger(n) and n>=1 and n<=require("hero_spirit").bagCapacity,"开匣数量错误")
        assert(R.balance(st,rule.box)>=n,"自选匣不足")
        change(st,rule.box,-n)
        grant(req.item,entry.level,n)
        return receipt
    end
    assert(r.normal>=rule.floor,"器灵秘境普通模式通关第"..rule.floor.."层后开放商店")
    local offer=assert(C.shop[req.offer],"商品不存在")
    local offerId=math.tointeger(req.offer)
    local w=r.current
    assert(w.index==req.week and req.price==offer.price,"已跨周或价格变化，请重新打开")
    local left=M.remaining(w,offerId)
    assert(left~=0,"本周已售罄")
    assert(R.balance(st,rule.token)>=offer.price,"太古精华不足")
    local id,n=offer.reward,offer.count
    if offer.randomSpirit==0 then
        local item=R.item(id)
        assert(R.balance(st,id)+n<=item.ownnum,item.nameCN.."持有数量已达上限")
    end
    change(st,rule.token,-offer.price)
    if offer.randomSpirit==0 then
        change(st,id,n)
        receipt.grants[1]={kind="item",itemId=id,count=n}
        if st.progress then require("hero_progress").event(st,{type=6,itemId=id,count=n}) end
    else
        -- 离线还原的逐件等权池，非蚀梦，不触发保底。
        local rng=random(st.random.riftStore or st.random.gear)
        local id=M.pool[1+rng:nextInt(#M.pool)]
        st.random.riftStore=rng.state
        grant(id,require("hero_rift_config").floors[r.normal].powerLevel,1)
    end
    if left then
        w.purchases=w.purchases or {}
        w.purchases[tostring(offerId)]=offer.limit-left+1
    end
    return receipt
end

function M.hint(st,day,skill)
    local r=st.gear.rift
    local need=skill and rule.skillDay or rule.castDay
    local age=r and r.first and require("hero_rift").dayNumber(day)-r.first+1 or 1
    if age<need then return "第"..need.."天开放（当前第"..age.."天）","day" end
    if not require("hero_main_task").claimed(st,rule.task) then return "请完成装配器灵后的主线装备任务并领奖","task" end
    if skill and (not r or tonumber(r.normal)<rule.needFloor) then return "请在器灵秘境普通模式通关第"..rule.needFloor.."层","floor" end
end

local function tier(v,level)
    return levels[v.quality][level or v.forge.level]
end
function M.maxLevel(v)
    local cap=0
    if v.forge then
        for i,row in ipairs(levels[v.quality]) do
            if row.unlock>v.forge.count then break end
            cap=i
        end
    end
    return cap
end
function M.nextCost(v)
    if v.forge and v.forge.level<M.maxLevel(v) then return tier(v).price end
end
function M.refund(v,level)
    local sum=0
    for i=1,(level or v.forge.level)-1 do sum=sum+tier(v,i).price end
    return (sum*rule.refund+9999)//10000
end
function M.sealed(id)
    local row=C.items[id]
    return row and row.sealed or 0
end
function M.available(v)
    if M.sealed(v.id)==0 then return #v.randomAttributes end
    local lv=v.forge and v.forge.level or 0
    return 4+(lv>=6 and 2 or lv>=3 and 1 or 0)
end
-- 固有星不放在可重置的 forge 中。四条开放的专属词条每星均为固定值。
function M.innate(v,i)
    if not v.mutation then return 0 end
    local rule=require("hero_depths_config").mutations[v.id]
    return rule and rule.slot==i and rule.stars or 0
end
function M.effective(v,i,e)
    local bonus=v.forge and v.forge.bonuses[tostring(i)] or 0
    local stars=M.innate(v,i)
    if stars>0 then
        local row=assert(C.stars[e.entryId],"缺少星辉专属词条")
        assert(#row.values==1,"星辉专属词条增量异常")
        bonus=bonus+stars*row.values[1]
    end
    if bonus==0 then return e end
    return {type=e.type,arg=e.arg,entryId=e.entryId,up=e.up+bonus,scale=e.scale,refreshable=e.refreshable}
end
function M.entry(v,i)
    if i>M.available(v) then return end
    return M.effective(v,i,v.randomAttributes[i])
end
local function base(a,l)
    local p=a[2]
    return (((p[1]*l+p[2])*l+p[3])*l+p[4]+9999)//10000
end
function M.energy(v)
    if v.forge then
        for _,a in ipairs(C.items[tonumber(v.id)].base) do
            if a[1]==129 then return base(a,tonumber(v.forge.level)) end
        end
    end
    return 0
end
local function put(rows,a)
    rows[#rows+1]={type=a[1],up=a[2],scale=a[3],res=a[4],arg=a[5]}
end
function M.addForge(rows,v)
    if not v.forge then return end
    local row=C.items[v.id]
    for _,a in ipairs(row.base) do
        rows[#rows+1]={type=a[1],up=base(a,v.forge.level)}
    end
    for i=1,tier(v).unlock do
        for _,a in ipairs(C.slots[row.slots[i]].mods) do put(rows,a) end
    end
end

function M.buff(bag,group,inc)
    return buffs[group][((bag.expertise or {})[tostring(group)] or 0)+(inc or 0)]
end
function M.partLevel(steps,i) return (steps+12-i)//12 end
function M.masteryPlan(bag,quick)
    local start=bag.training or 0
    local n,total=start,0
    repeat
        local row=C.parts[n%12+1]
        local l=n//12+1
        local cost=(row.quadratic*l*l+999)//1000+row.linear*l+row.baseCost
        if total+cost>(bag.proficiency or 0) and n>start then break end
        total,n=total+cost,n+1
    until not quick or total>=(bag.proficiency or 0)
    return n,total
end
function M.addTraining(rows,bag,worn)
    if not bag or not bag.training then return end
    local mastery=M.buff(bag,1)
    for i,row in ipairs(C.parts) do
        local scale=M.partLevel(bag.training,i)*row.scale
        if mastery and worn[i] then
            for _,a in ipairs(worn[i].attributes) do
                if a[1]==row.stat then scale=scale+(a[2]*mastery.mastery+5000)//10000 end
            end
        end
        if scale>0 then rows[#rows+1]={type=row.stat,scale=scale} end
    end
    for i=2,5 do
        local b=M.buff(bag,i)
        if b then for _,a in ipairs(b.mods) do put(rows,a) end end
    end
end
function M.credit(bag,id,spent)
    bag.proficiency=(bag.proficiency or 0)+spent*C.gain[id].points
end

local function draw(weights,rng)
    local total=0
    for _,n in ipairs(weights) do total=total+n end
    local x=rng:nextInt(total)
    for i,n in ipairs(weights) do
        if x<n then return i end
        x=x-n
    end
end
local function enhance(v,rng,selected)
    local options={}
    for i=1,M.available(v) do
        if C.stars[v.randomAttributes[i].entryId] then options[#options+1]=i end
    end
    -- 位置权重未见服务端表；命中后按原词条的档位、概率取增量。
    local index=selected or options[1+rng:nextInt(#options)]
    local star=C.stars[v.randomAttributes[index].entryId]
    local key=tostring(index)
    local f=v.forge
    f.bonuses[key]=(f.bonuses[key] or 0)+star.values[draw(star.weights,rng)]
    f.stars[key]=(f.stars[key] or 0)+1
    return index
end
-- 预铸礼盒指定成品，不模拟玩家逐次铸造，不扣铸石、不发熟练度。所有星落在同一词条。
function M.gift(v,factor,rng)
    local mode,level,stars,stone,count=table.unpack(factor)
    assert(mode==0 and M.sealed(v.id)>0 and not v.forge,"预铸造器灵配置不符")
    v.forge={level=level,count=count,stone=stone,bonuses={},stars={}}
    assert(level<=M.maxLevel(v) and tier(v).stars==stars,"预铸造星级无效")
    for i=#v.randomAttributes+1,M.available(v) do require("hero_special").unseal(v,i,rng) end
    local index
    for _=1,stars do index=enhance(v,rng,index) end
    if count==5 and stone==240 and v.quality~=11 then v.goldFive=1 end
end
local function reset(st,v,change)
    local refund=M.refund(v)
    if refund>0 then change(st,242,refund) end
    if M.sealed(v.id)>0 then
        for i=#v.randomAttributes,5,-1 do v.randomAttributes[i]=nil end
    end
    v.forge=nil
    return refund
end
local function train(bag,req)
    if req.action=="expertise" then
        local row=M.buff(bag,req.group,1)
        assert(row and row.level==req.level and (bag.training or 0)//12>=row.limit,"专精等级不足或技能已变化")
        bag.expertise=bag.expertise or {}
        bag.expertise[tostring(req.group)]=row.level
    else
        local n,cost=M.masteryPlan(bag,req.quick)
        assert((bag.proficiency or 0)>=cost,"熟练度不足")
        assert(req.cost==cost and req.target==n,"专精进度已变化")
        bag.training,bag.proficiency=n,bag.proficiency-cost
        bag.quickTrain=req.quick and 1 or nil
    end
end
function M.apply(st,req,change,all,result)
    local bag=st.powers
    local training=req.action=="train" or req.action=="expertise"
    local hint=M.hint(st,req.day,training)
    if hint then error(hint,0) end
    assert(not bag.pending,"请先完成洗炼选择")
    if training then return train(bag,req) end
    local v=assert(all[req.uid],"器灵已变化")
    local row=assert(C.items[v.id],"该器灵不可铸造")
    local f=v.forge
    assert((f and f.level or 0)==req.level,"铸造等级已变化")
    local rng=random(st.random.forge or st.random.gear)
    if req.action=="resetForge" then
        assert(f,"尚未铸造")
        result.refund=reset(st,v,change)
    elseif req.action=="forge" then
        local cost
        for _,pair in ipairs(row.stones) do if pair[1]==req.stone then cost=pair[2] end end
        assert(cost and (st.items[tostring(req.stone)] or 0)>=cost,"铸石不足")
        if f then
            assert(req.stone>=f.stone,"重铸不能降低铸石品质")
            assert(row.sealed==0 or f.count~=5 or tier(v).locked==0,"五格蚀梦器灵达到 +3 后可重铸")
            result.refund=reset(st,v,change)
        end
        change(st,req.stone,-cost)
        M.credit(bag,req.stone,cost)
        local n=C.stones[req.stone].low+draw(C.localWeights[req.stone].counts,rng)-1
        if row.sealed>0 and req.stone==240 and v.quality~=11 then
            if v.goldFive then n=5 end
            if n==5 then v.goldFive=1 end
        end
        v.forge={level=1,count=n,stone=req.stone,bonuses={},stars={}}
        if row.sealed==0 then result.index=enhance(v,rng) end
        result.count=n
    else
        local cost=assert(M.nextCost(v),"当前格数已达上限")
        assert(req.cost==cost and (st.items["242"] or 0)>=cost,"百炼铁不足或费用已变化")
        local before,refund=tier(v),M.refund(v)
        change(st,242,-cost)
        f.level=f.level+1
        M.credit(bag,242,cost-(M.refund(v)-refund))
        local after=tier(v)
        if row.sealed>0 and after.extra>before.extra then
            require("hero_special").unseal(v,M.available(v),rng)
        elseif row.sealed==0 and after.unlock>before.unlock or row.sealed>0 and after.stars>before.stars then
            result.index=enhance(v,rng)
        end
    end
    st.random.forge=rng.state
end
local function natural(n)
    return type(n)=="number" and math.tointeger(n) and n>=0 and n<=9007199254740991
end
function M.validate(bag)
    assert(natural(bag.proficiency or 0) and natural(bag.training or 0) and (bag.training or 0)<120000000,"专精进度无效")
    for key,n in pairs(bag.expertise or {}) do
        local group=tonumber(key)
        local row=buffs[group] and buffs[group][n]
        assert(row and key==tostring(group) and row.limit<=(bag.training or 0)//12,"专精技能异常")
    end
    for _,v in ipairs(bag.list) do
        local f=v.forge
        if v.goldFive then assert(v.goldFive==1 and v.quality~=11 and M.sealed(v.id)>0,"赤金五格记录无效") end
        if f then
            local stone=C.stones[f.stone]
            assert(C.items[v.id] and stone and natural(f.count) and f.count>=stone.low and f.count<=stone.high
                and (v.quality~=11 or f.stone==240) and natural(f.level) and f.level>=1 and f.level<=M.maxLevel(v),"铸造数据异常")
            local total=0
            for key,count in pairs(f.stars) do
                local i=tonumber(key)
                local e=i and i>=1 and i<=M.available(v) and v.randomAttributes[i]
                local vals=e and C.stars[e.entryId]
                assert(vals and natural(count) and count>0 and key==tostring(i) and natural(f.bonuses[key])
                    and f.bonuses[key]<=count*math.max(table.unpack(vals.values)),"铸造升星异常")
                total=total+count
            end
            for k in pairs(f.bonuses) do assert(f.stars[k],"铸造增量异常") end
            assert(total==(M.sealed(v.id)>0 and tier(v).stars or tier(v).unlock+1),"铸造星数异常")
        end
    end
end
return M
