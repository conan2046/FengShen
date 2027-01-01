-- 图集顺序只管展示。持久化键分别是原卡 ID、奖励掉落组 ID 和秘境掉落组 ID。
local C=require("hero_scrolls_config")
local D=require("hero_drops")
local M={cfg=C,byItem={},byId={},reward={},packs={},product=C.shop[1],
    hunt={volume=5,name="狩猎图鉴",start=325,size=162,firstTeam=37,teams=18}}
for i,c in ipairs(C.cards) do
    c.index,c.group=i,(i-1)//9+1
    c.volume=C.teams[c.group].volume
    M.byItem[c.item],M.byId[c.id]=c,c
end
for i,t in ipairs(C.teams) do
    M.reward[t.reward]={start=(i-1)*9+1,size=9,name=t.name,volume=t.volume}
end
for i,v in ipairs(C.volumes) do
    M.reward[v.reward]={start=(i-1)*81+1,size=81,name=v.name,volume=i}
end
for _,row in ipairs(C.milestones) do
    M.reward[row.id]={size=row.required,name=M.hunt.name,volume=5,milestone=row}
end
for id in pairs(C.packs) do M.packs[#M.packs+1]=id end
table.sort(M.packs)

-- 新档按首卷实际开放日起算。旧档保留原有卷次，单独参与狩猎不提前开放普通卷。
function M.hasVolumes(p)
    if not p then return false end
    if p.tasks or p.daily then return true end
    for key in pairs(p.cards) do
        local c=M.byId[tonumber(key)]
        if c and c.volume<5 then return true end
    end
    return false
end
function M.availability(st,day)
    local library=require("hero_library")
    day=day or time and require("hero_gear_battle").day() or st.manual.day
    if not library.unlocked(st,day) then return 0,0 end
    local tasks,r,p=require("hero_main_task"),library.rule,st.gear.scrolls
    local first=p and p.tasks and tonumber(p.tasks.first)
    if not first and (M.hasVolumes(p) or tasks.forecastClaimed(st,178)) then
        first=tonumber(st.gear.rift and st.gear.rift.first)
    end
    if not first and not tasks.calendarGate(st,day,r.scrollDay,r.scrollTasks) then return 0,0 end
    local today=require("hero_rift").dayNumber(day)
    local age=math.max(1,today-(first or today)+1)
    for i=#C.volumes,1,-1 do
        if age>=C.volumes[i].openDay then return i,age end
    end
    return 0,age
end
function M.lockText(volume)
    if volume==1 then
        local rule=require("hero_library").rule
        return require("hero_main_task").calendarHint(rule.scrollDay,rule.scrollTasks)
    end
    local v=C.volumes[volume]
    return v.name.."在绘卷开放第 "..v.openDay.." 天开启"
end

-- 狩猎绘章不占普通四卷的开放日、登录天数或掉落池。
function M.huntOpen(st,day)
    if not require("hero_library").unlocked(st,day) then return false,"藏经楼尚未开放" end
    return require("hero_rift").seasonOpen(st,day or require("hero_gear_battle").day())
end
local function checkOpen(st,req,volume,opened)
    if volume==5 then
        local ok,hint=M.huntOpen(st,req.day)
        assert(ok,hint)
    elseif volume>opened then error(M.lockText(volume)) end
end

function M.art(c)
    if c.volume==5 then return require("hero_reward_view").huntArt(c.group-M.hunt.firstTeam+1) end
    return "atlas:hero_scrolls_"..c.volume..":card_"..c.id
end
function M.describe(id)
    local c=M.byItem[id]
    if c then
        if c.volume==5 then return c.name,"狩猎绘章 · "..C.teams[c.group].name,M.art(c) end
        return c.name.."绘卷",C.volumes[c.volume].name.." · "..C.teams[c.group].name..
            "\n"..c.star.."星，前往主城的藏经楼，在绘卷中激活。",M.art(c)
    end
    if id==M.product.currency then return "绘卷碎片","在藏经楼的绘卷商店兑换绘卷包。",78 end
    local pack=C.packs[id]
    if pack then
        local slot=id%1000-162
        local kind=slot==6 and "兑换" or (slot>6 and "专属"..(slot-6) or tostring(slot)).."星"
        return C.volumes[pack.volume].name..kind.."绘卷包","在洞府仓库或藏经楼的绘卷列表开启，获得对应图集的人物卡。",78
    end
end
local function data(st)
    return st.gear and st.gear.scrolls
end
local function ensure(st)
    local p=data(st)
    if not p then
        p={cards={},claimed={}}
        st.gear.scrolls=p
    end
    return p
end
function M.amount(st,id)
    return tonumber(st.items[tostring(id)]) or 0
end
function M.active(st,c)
    local p=data(st)
    return p and p.cards[tostring(c.id)]~=nil or false
end
function M.claimed(st,id)
    local p=data(st)
    return p and p.claimed[tostring(id)]~=nil or false
end
function M.progress(st,id)
    local range=assert(M.reward[id],"图集无效")
    if range.milestone then
        local n=math.min(M.huntStatus(st),range.size)
        return n,n==range.size and not M.claimed(st,id)
    end
    local total,dot=0,false
    for i=range.start,range.start+range.size-1 do
        local c=C.cards[i]
        if M.active(st,c) then total=total+1
        elseif M.amount(st,c.item)>=c.cost then dot=true end
    end
    if range.size==81 and not dot then
        for i=range.start,range.start+80,9 do
            local _,ready=M.progress(st,C.teams[C.cards[i].group].reward)
            if ready then dot=true;break end
        end
    end
    return total,dot or (total==range.size and not M.claimed(st,id))
end
function M.huntStatus(st)
    local full,red=0,false
    for i=M.hunt.firstTeam,M.hunt.firstTeam+M.hunt.teams-1 do
        local n,ready=M.progress(st,C.teams[i].reward)
        if n==9 then full=full+1 end
        red=red or ready
    end
    local nextReward,available
    for _,row in ipairs(C.milestones) do
        if not M.claimed(st,row.id) then
            nextReward=row
            available=full>=row.required
            break
        end
    end
    return full,red or available or false,nextReward,available
end
function M.huntDot(st,day)
    if not M.huntOpen(st,day) then return false end
    local _,red=M.huntStatus(st)
    return red
end
function M.huntCollected(st,item)
    local c=M.byItem[item]
    return M.amount(st,item)>0 or c and c.volume==5 and M.active(st,c) or false
end
function M.dot(st,day)
    if not st or not st.gear then return false end
    local opened=M.availability(st,day)
    for i=1,opened do
        if require("hero_scroll_tasks").red(st,i) then return true end
    end
    for k,n in pairs(st.items) do
        local id=tonumber(k)
        local c=M.byItem[id]
        if c and c.volume<=opened and tonumber(n)>=c.cost and not M.active(st,c) then return true end
        local pack=C.packs[id]
        if pack and pack.volume<=opened and tonumber(n)>0 and D.group(pack.group) then return true end
    end
    if data(st) and next(data(st).cards) then
        for i=1,opened do if select(2,M.progress(st,C.volumes[i].reward)) then return true end end
    end
    return M.huntDot(st,day)
end
function M.validate(st)
    local p=data(st)
    if p.tasks then require("hero_scroll_tasks").validate(st,p.tasks) end
    for k,n in pairs(p.cards) do
        local c=M.byId[tonumber(k)]
        assert(c and k==tostring(c.id) and n==1,"绘卷激活记录无效")
    end
    local full
    for k,n in pairs(p.claimed) do
        local id=tonumber(k)
        local t=M.reward[id]
        assert(t and k==tostring(id) and n==1,"绘卷领奖记录无效")
        if t.milestone then full=full or M.huntStatus(st) end
        assert((t.milestone and full or M.progress(st,id))>=t.size,"绘卷领奖进度不足")
    end
    if p.daily then
        assert(math.tointeger(p.daily.day) and p.daily.day>0,"绘卷掉落日无效")
        for k,a in pairs(p.daily.pools) do
            local r=C.pools[tonumber(k)]
            assert(r and k==tostring(r.id) and math.tointeger(a.won) and a.won>=0 and a.won<=r.cap
                and math.tointeger(a.miss) and a.miss>=0,"绘卷掉落记录无效")
        end
    end
end

-- CardBag 在 hero_stats_config 的原 atrGroup 内汇总，星级不参与倍率。
function M.attributes(st,range,arena)
    local rows,byType={},{}
    local p=data(st)
    if not p then return rows end
    for k in pairs(p.cards) do
        local c=M.byId[tonumber(k)]
        if c and (not range or (c.index>=range.start and c.index<range.start+range.size)) then
            for _,a in ipairs(c.attr) do
                if arena==false and (a[1]==60 or a[1]==61) then goto continue end
                local tag=a[1].."/"..a[5]
                local row=byType[tag]
                if not row then
                    row={type=a[1],up=0,scale=0,res=0,arg=a[5]}
                    rows[#rows+1],byType[tag]=row,row
                end
                row.up,row.scale,row.res=row.up+a[2],row.scale+a[3],row.res+a[4]
                ::continue::
            end
        end
    end
    table.sort(rows,function(a,b)return a.type<b.type end)
    return rows
end

local function positive(n)
    assert(type(n)=="number" and math.tointeger(n) and n>0,"数量无效")
    return math.tointeger(n)
end
local function give(st,change,out,id,count)
    positive(count)
    change(st,id,count)
    local grants=out.grants
    if not grants then grants={};out.grants=grants end
    for _,g in ipairs(grants) do
        if g.itemId==id then g.count=g.count+count;return end
    end
    grants[#grants+1]={itemId=id,count=count}
end
function M.rewards(st,id)
    local row=assert(M.reward[id],"奖励无效").milestone
    local list=D.fixed({id},st.actor.profession)
    if row then table.insert(list,1,{itemId=row.item,count=row.count}) end
    return list
end
function M.convertible(st,c)
    return c and c.frame<6 and c.fragment==M.product.currency and c.value>0 and M.active(st,c)
        and M.amount(st,c.item)>0
end
function M.quote(st,picks,day)
    local opened=M.availability(st,day)
    local sum,high=0,false
    for k,n in pairs(picks) do
        local c=M.byId[tonumber(k)]
        assert(c and k==tostring(c.id) and M.convertible(st,c),"仅可转化已激活的可兑换重复卡")
        if c.volume>opened then error(M.lockText(c.volume)) end
        assert(positive(n)<=M.amount(st,c.item),"重复卡不足")
        sum=sum+c.value*n
        high=high or c.frame>=4
    end
    assert(sum>0,"请选择重复卡")
    return sum,high
end
function M.apply(st,req,change)
    local opened=M.availability(st,req.day)
    if opened==0 then
        local row=req.op=="activate" and M.byId[req.id] or req.op=="claim" and M.reward[req.id]
        assert(row and row.volume==5,M.lockText(1))
    end
    if req.op=="taskLogin" then
        assert(require("hero_scroll_tasks").login(st,req.day),"今日登录已记录")
        return {}
    end
    assert(not (st.gear.rift and st.gear.rift.active),"请先完成当前秘境对局")
    local p=ensure(st)
    local out={}
    local id=req.id
    if req.op=="taskClaim" or req.op=="taskAll" then
        local grants=require("hero_scroll_tasks").claim(st,req,opened)
        for _,g in ipairs(grants) do give(st,change,out,g.itemId,g.count) end
    elseif req.op=="activate" then
        local c=assert(M.byId[id],"人物卡无效")
        checkOpen(st,req,c.volume,opened)
        assert(not M.active(st,c),"已经激活")
        assert(M.amount(st,c.item)>=c.cost,"人物卡不足")
        change(st,c.item,-c.cost)
        p.cards[tostring(id)]=1
        out.activated=id
    elseif req.op=="claim" then
        local r=assert(M.reward[id],"奖励无效")
        checkOpen(st,req,r.volume,opened)
        assert(not M.claimed(st,id),"已经领取")
        assert(M.progress(st,id)==r.size,"尚未集齐")
        for _,g in ipairs(M.rewards(st,id)) do give(st,change,out,g.itemId,g.count) end
        p.claimed[tostring(id)]=1
    elseif req.op=="convert" then
        local sum,high=M.quote(st,req.picks,req.day)
        assert(not high or req.confirm==true,"含有金色或橙色绘卷，请再次确认")
        for k,n in pairs(req.picks) do change(st,M.byId[tonumber(k)].item,-n) end
        give(st,change,out,M.product.currency,sum)
    elseif req.op=="buy" then
        local n,shop=positive(req.count),M.product
        assert(id==shop.id and n<=M.amount(st,shop.currency)//shop.price,"绘卷碎片不足")
        change(st,shop.currency,-n*shop.price)
        for _,g in ipairs(D.fixed({shop.group},st.actor.profession)) do
            assert(C.packs[g.itemId] and D.group(C.packs[g.itemId].group),"兑换包未配置")
            if C.packs[g.itemId].volume>opened then error(M.lockText(C.packs[g.itemId].volume)) end
            give(st,change,out,g.itemId,g.count*n)
        end
    elseif req.op=="open" then
        local pack=assert(C.packs[id],"绘卷包无效")
        if pack.volume>opened then error(M.lockText(pack.volume)) end
        assert(D.group(pack.group),"该绘卷包暂无掉落配置，已保留")
        local n=positive(req.count)
        assert(n<=M.amount(st,id) and n<=100,"请检查绘卷包数量")
        change(st,id,-n)
        for _=1,n do
            local rows
            rows,st.random.scrollOpen=D.randomized({pack.group},st.actor.profession,st.random.scrollOpen or st.random.gear,1)
            assert(#rows>0,"该绘卷包未配置奖励，已保留")
            for _,g in ipairs(rows) do
                local c=M.byItem[g.itemId]
                assert(c and c.volume==pack.volume,"绘卷包与图集不符，已保留")
                give(st,change,out,g.itemId,g.count)
            end
        end
        require("hero_scroll_tasks").opened(p,pack.volume,id,n)
    else error("未知绘卷操作") end
    return out
end

-- 两种秘境共用各卷的三池。跨日只保留第三池未中数，不沿用昨天的已中次数。
local carry={}
for _,realm in ipairs(C.realms) do carry[tostring(realm.groups[3])]=true end
local function newDay(previous,current)
    local pools={}
    if previous then
        for key,n in pairs(previous.pools) do
            if carry[key] and n.miss>0 then pools[key]={won=0,miss=n.miss} end
        end
    end
    return {day=current,pools=pools}
end
function M.onClear(st,day,rift,level,tickets,change,out)
    local opened=M.availability(st,day)
    local current=require("hero_rift").dayNumber(day)
    local rng
    for _,realm in ipairs(C.realms) do
        if realm.volume<=opened and realm.rift==rift and level>=realm.first and level<=realm.last then
            local p=ensure(st)
            if not p.daily or current>p.daily.day then p.daily=newDay(p.daily,current) end
            if current<p.daily.day then return end
            rng=rng or require("hero_random")(st.random.scrollDrop or st.random.gear)
            for _=1,tickets do
                for j,group in ipairs(realm.groups) do
                    local key,rule=tostring(group),C.pools[group]
                    local n=p.daily.pools[key] or {won=0,miss=0}
                    p.daily.pools[key]=n
                    if n.won<rule.cap then
                        n.miss=n.miss+1
                        if n.miss>rule.delay and ((rule.pity>0 and n.miss>=rule.pity) or rng:nextInt(10000)<realm.odds[j]) then
                            local rows
                            rows,rng.state=D.randomized({group},st.actor.profession,rng.state,1)
                            if #rows>0 then
                                for _,g in ipairs(rows) do
                                    assert(C.packs[g.itemId].volume==realm.volume,"秘境绘卷包分卷错误")
                                    give(st,change,out,g.itemId,g.count)
                                end
                                n.won,n.miss=n.won+1,0
                            end
                        end
                    end
                end
            end
        end
    end
    if rng then st.random.scrollDrop=rng.state end
end
return M
