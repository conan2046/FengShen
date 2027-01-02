-- 藏经楼事务只改 gear 草稿。棋盘、参悟随机流、赠礼、物品和回执随同一序号提交。
local C=require("hero_library_config")
local R=C.rules[1]
local random=require("hero_random")
local M={cfg=C,rule=R}
local host=C.sages[R.tokenSage]
local books={"c3","c1","c2","c4","a5","a3","a2","a1","a4"}
local tokens={}
for _,s in ipairs(C.sages) do
    if s.unlock[1]==21 then tokens[s.unlock[2]]=s end
end
function M.book(s) return "book_"..books[(s.id-1)%#books+1] end
function M.token(id) return tokens[id] end
function M.unlocked(st,day)
    if not (st and st.gear and st.actor) then return false end
    local tasks=require("hero_main_task")
    return tasks.buildingOpen(st,day,R,"library",54) or tasks.forecastClaimed(st,178)
        or st.gear.scrolls~=nil
end
function M.lockHint()
    return require("hero_main_task").calendarHint(R.days,R.tasks)
end

local function pick(rng,rows)
    local n=rng:nextInt(10000)
    for _,row in ipairs(rows) do
        n=n-row.weight
        if n<0 then return row end
    end
    error("书阁权重错误")
end
-- 同一组书格用于解除封印和播放雷符特效，交叉点只处理一次。
function M.inThunderCross(i,j)
    return (i-1)//5==(j-1)//5 or (i-j)%5==0
end
local function inside(b,i)
    local x,y=(i-1)%5,(i-1)//5
    local r=C.statues[b.kind]
    return x>=b.x and x<b.x+r.width and y>=b.y and y<b.y+r.height
end
local function newFloor(p,rng)
    local s=pick(rng,C.statues)
    local b={kind=s.id,y=1+rng:nextInt(6-s.height),x=1+rng:nextInt(5-s.width),
        cells={},tries={},taken=0,flips=0}
    for i=1,30 do
        local card=inside(b,i) and C.cards[9] or pick(rng,C.cards)
        b.cells[i]={id=card.id,left=card.cost,used=0}
    end
    p.board=b
    p.floor=p.floor+1
end

function M.visible(b)
    for _,c in ipairs(b.cells) do
        if c.id==9 and c.left>0 then return false end
    end
    return true
end
function M.stage(b)
    local steps=C.statues[b.kind].steps
    local k=1
    for _,success in ipairs(b.tries) do k=k+success end
    return steps[k][1],steps[k+1] and steps[k+1][2]
end
local function qualifies(b)
    local a=b.tries
    return #a==4 and a[1]==a[2] and a[2]==a[3] and a[3]==a[4]
end
-- 三个独立图案。只有三个金锭为特等奖，其余三同为一等奖。
function M.tier(a,b,c)
    if a==b and b==c then return a==1 and 1 or 2 end
    return (a==b or a==c or b==c) and 3 or 4
end
local function balance(st,id) return tonumber(st.items[tostring(id)]) or 0 end
function M.shrineToken(st)
    local p=st and st.gear and st.gear.library
    if st and not (p and p.friends[tostring(host.id)]) and balance(st,host.unlock[2])<host.unlock[3] then
        return host.unlock[2]
    end
end
function M.prizes(b,lv,st)
    local list={}
    for _,v in ipairs(C.statues[b.kind].awards) do
        if v[1]==lv then list[#list+1]={v[2],v[3]} end
    end
    -- 单机高阶骑装来源。预览及实际领奖共用，不能在重复打开时另发。
    if lv>=5 then list[#list+1]={1694,1} end
    -- 魔礼寿没有常驻信物来源。凑齐邀约数量或已邀约后，不再追加。
    local token=M.shrineToken(st)
    if token then list[#list+1]={token,R.tokenCount} end
    return list
end

local function value(a,n)
    if #a~=4 then return 0 end
    return ((a[1]*n+a[2])*n+a[3])*n+a[4]
end
-- 特权随邀约生效。每日红包为固定数量，其余按好感表的被动档位成长。
local specials={}
for _,s in ipairs(C.sages) do
    local kind=s.special[1]
    if kind~=38 then
        specials[kind]=specials[kind] or {}
        table.insert(specials[kind],s)
    end
end
function M.effect(s,level)
    local a=s.special
    if a[1]==36 then return a[3] end
    if not specials[a[1]] then return 0 end
    local row=C.levels[tonumber(level)]
    return value(a[#a],row and row.passiveLevel or 0)
end
function M.privilege(st,kind)
    local p=st and st.gear and st.gear.library
    if not specials[kind] or not p or not p.friends then return 0 end
    local total=0
    for _,s in ipairs(specials[kind]) do
        local f=p.friends[tostring(s.id)]
        if f then total=total+M.effect(s,f.level) end
    end
    return total
end
function M.cap(st) return R.cap+M.privilege(st,19) end
function M.packetReady(st,now)
    local p=st.gear and st.gear.library
    if not p or M.privilege(st,36)==0 then return false end
    local day=(now+28800)//86400
    return day>=tonumber(p.day) and day>tonumber(p.packetDay or 0)
end
-- 寻幽镜与其他来源共享背包。自然恢复上限不截断已有的额外补充。
function M.energy(st,now)
    local p=st.gear.library
    local n=balance(st,R.mirror)
    local cap=M.cap(st)
    if n>=cap then return n,0 end
    local since=p.since==0 and now or p.since
    local elapsed=math.max(0,now-since)
    n=math.min(cap,n+elapsed//R.seconds)
    return n,n==cap and 0 or R.seconds-elapsed%R.seconds
end
function M.ads(p,now)
    local day=(now+28800)//86400
    return day>p.day and R.adLimit or R.adLimit-p.ads,day
end
local function number(n,max)
    assert(math.type(n)=="integer" and n>=0 and (not max or n<=max),"藏经楼数据无效")
    return n
end
function M.validate(st)
    local p=st.gear.library
    local b=p.board
    local s=assert(C.statues[b.kind])
    assert(number(p.floor)>0 and number(p.rng,0xffffffff)>0 and (p.mult==1 or p.mult==3))
    number(p.since);number(p.day);number(p.ads,R.adLimit);number(p.skip,1)
    if p.packetDay then
        assert(number(p.packetDay,p.day)>0 and p.friends[tostring(host.id)],"每日红包记录无效")
    end
    number(b.flips,60);number(b.taken,1)
    assert(number(b.x,5-s.width)>0 and number(b.y,6-s.height)>0 and #b.cells==30 and #b.tries<=4)
    for i,c in ipairs(b.cells) do
        local row=assert(C.cards[c.id])
        assert((row.kind==4)==inside(b,i))
        number(c.left,row.cost);number(c.used,1)
        assert(c.used==0 or (c.left==0 and row.kind~=4))
    end
    for _,n in ipairs(b.tries) do number(n,1) end
    assert(#b.tries==0 or M.visible(b))
    assert(b.taken==0 or #b.tries==4)
    if b.blessing then assert(b.blessing==1 and b.taken==1 and qualifies(b),"赐福状态无效") end
    for k,a in pairs(p.friends) do
        local row=assert(C.sages[tonumber(k)])
        number(a.level,math.min(#C.levels,row.maxLevel))
        number(a.claimed,a.level);number(a.exp)
        local nextRow=C.levels[a.level+1]
        assert(not nextRow or a.exp<nextRow.cost)
    end
end

function M.canInvite(st,s)
    local t,n,c=table.unpack(s.unlock)
    if t==2 then return tonumber(st.actor.level)>=n,"角色达到 "..n.." 级" end
    if t==3 then return tonumber(st.gear.world)>=n,"天命等级 "..n end
    if t==4 then return tonumber(st.actor.title)>=n,"境界达到 "..n.." 阶" end
    if t==21 then return balance(st,n)>=c,"消耗信物 ×"..c end
    if t==39 then
        local wins=tonumber(st.gear.arenaWins) or 0
        local progress=math.min(wins,n).."/"..n
        return wins>=n,"擂台累计获胜 "..progress.." 次","胜场 "..progress
    end
    if t==40 then
        local farm=st.gear.juling
        local workers=tonumber(farm and farm.workers) or 0
        local progress=math.min(workers,n).."/"..n
        return workers>=n,"灵田仆役 "..progress.." 人","仆役 "..progress
    end
    return false,"尚未结缘"
end

function M.dot(st)
    if not M.unlocked(st) then return false end
    if require("hero_scrolls").dot(st) then return true end
    local p=st.gear.library
    if p then
        if p.board.blessing or M.packetReady(st,os.time()) then return true end
        if tonumber(p.board.taken)==0 then
            local ready=true
            for _,c in ipairs(p.board.cells) do if tonumber(c.id)==9 and tonumber(c.left)>0 then ready=false;break end end
            if ready then return true end
        end
        for _,f in pairs(p.friends) do if tonumber(f.claimed)<tonumber(f.level) then return true end end
    end
    for _,s in ipairs(C.sages) do
        if not (p and p.friends[tostring(s.id)]) and M.canInvite(st,s) then return true end
    end
    return false
end

function M.bonus(s,level)
    local out={}
    local function add(list,n)
        for _,a in ipairs(list) do
            out[#out+1]={type=a[1],up=value(a[2],n),scale=value(a[3],n)}
        end
    end
    add(s.attrs,level)
    add(s.passive,level==0 and 0 or C.levels[level].passiveLevel)
    return out
end
function M.attributes(st)
    local result={}
    for k,a in pairs(st.gear.library.friends) do
        for _,r in ipairs(M.bonus(C.sages[tonumber(k)],a.level)) do result[#result+1]=r end
    end
    return result
end

function M.giftCount(s,f,slot,mode)
    local nextRow=f.level<s.maxLevel and C.levels[f.level+1]
    if not nextRow then return 0 end
    if mode=="level" then
        local step=s.gifts[slot][2]
        return (nextRow.cost-f.exp+step-1)//step
    end
    return mode=="ten" and 10 or 1
end
local function friend(st,p,req,change,give)
    local row=assert(C.sages[req.id],"无效仙师")
    local k=tostring(req.id)
    local f=p.friends[k]
    if req.op=="invite" then
        assert(not f,"已邀约")
        local ok,reason=M.canInvite(st,row)
        assert(ok,reason)
        if row.unlock[1]==21 then change(st,row.unlock[2],-row.unlock[3]) end
        p.friends[k]={level=0,claimed=0,exp=0}
        return
    end
    assert(f,"请先邀约")
    if req.op=="returnGift" then
        assert(f.level>f.claimed,"暂无可领回礼")
        for i=f.claimed+1,f.level do give(C.levels[i].awards,1) end
        f.claimed=f.level
    else
        assert(req.op=="gift","赠礼操作无效")
        local item=assert(row.gifts[req.slot])
        local cap=math.min(row.maxLevel,#C.levels)
        assert(f.level<cap,"已达当前好感上限")
        if req.toLevel then
            assert(req.level==f.level and req.exp==f.exp and req.count==M.giftCount(row,f,req.slot,"level"),"好感已变化，请重新确认")
        else
            assert(req.count==1 or req.count==10,"赠礼数量无效")
        end
        assert(balance(st,item[1])>=req.count,"礼物不足")
        local exp=f.exp+req.count*item[2]
        while f.level<cap and exp>=C.levels[f.level+1].cost do
            exp=exp-C.levels[f.level+1].cost
            f.level=f.level+1
        end
        assert(f.level<cap or exp<item[2],"请减少赠礼数量")
        change(st,item[1],-req.count)
        require("hero_progress").event(st,{type=47,count=req.count})
        require("hero_encounter").record(st,"gift",req.count,req.day)
        f.exp=exp
    end
end

function M.apply(st,req,change)
    assert(M.unlocked(st,req.day),"藏经楼尚未开放")
    local now,op=req.now//1000,req.op
    local p=st.gear.library
    if not p then
        assert(op=="open","请重新进入藏经楼")
        p={floor=0,skip=0,mult=1,day=0,ads=0,since=0,friends={}}
        st.gear.library=p
        local rng=random(st.random.gear)
        newFloor(p,rng)
        p.rng=rng.state
        change(st,R.mirror,R.cap)
    end
    local energy,wait=M.energy(st,now)
    change(st,R.mirror,energy-balance(st,R.mirror))
    local left,day=M.ads(p,now)
    if day>p.day then p.day,p.ads=day,0 end
    local b=p.board
    local rng=random(p.rng)
    local result,byId={},{}
    local function give(rows,mult)
        for _,r in ipairs(rows) do
            local id,count=r[1],r[2]*mult
            change(st,id,count)
            if not byId[id] then
                result.grants=result.grants or {}
                byId[id]={itemId=id,count=0}
                table.insert(result.grants,byId[id])
            end
            byId[id].count=byId[id].count+count
        end
    end
    local function collect()
        for _,c in ipairs(b.cells) do
            local row=C.cards[c.id]
            if c.used==0 and c.left==0 and (row.kind==1 or row.kind==2) then
                give(row.awards,p.mult)
                c.used=1
            end
        end
    end
    assert(op=="open" or req.floor==p.floor,"书阁已换层")
    if op=="open" then
        -- 首次进楼生成棋盘，再次进入只结算离线恢复。
    elseif op=="skip" then p.skip=1-p.skip
    elseif op=="multi" then
        assert(b.flips==0,"本层已开始，下一层首翻前可切换")
        p.mult=p.mult==1 and 3 or 1
    elseif op=="video" then
        assert(req.completed==true and req.remaining==left and left>0 and req.adDay==day,"补充次数已变化")
        p.ads=p.ads+1
        give({{R.mirror,R.adAmount}},1)
    elseif op=="cell" then
        local i=req.index
        local c=assert(b.cells[i],"书格不存在")
        assert(c.left==req.left and c.used==0,"书格已变化")
        local kind=C.cards[c.id].kind
        if c.left>0 then
            assert(energy>=p.mult,"寻幽镜不足")
            change(st,R.mirror,-p.mult)
            require("hero_progress").event(st,{type=46,count=p.mult})
            require("hero_arrival").record(st,"mirror",p.mult)
            c.left=c.left-1
            b.flips=b.flips+1
            result.tip=c.left>0 and "封印松动，再探索一次即可揭开" or
                ({"空格，继续探索其他书格","点击宝物可一并收取","点击宝物可一并收取","点击雷符破除整行整列封印",
                M.visible(b) and "神像已显现，点击参悟" or "请继续揭开相邻的神像书格"})[kind+1]
        elseif kind==3 then
            for j,other in ipairs(b.cells) do
                if M.inThunderCross(i,j) then other.left=0 end
            end
            c.used=1
            result.tip="雷符已破除整行和整列的封印"
        else
            assert(kind==1 or kind==2,"这里没有可收取的宝物")
            collect()
        end
    elseif op=="bless" then
        assert(b.blessing==1 and b.taken==1 and qualifies(b),"本层没有待抽赐福")
        local eyes={rng:nextInt(3)+1,rng:nextInt(3)+1,rng:nextInt(3)+1}
        local tier=M.tier(table.unpack(eyes))
        local group=C.lottery[tier].group
        local drops
        drops,rng.state=require("hero_drops").randomized({group},st.actor.profession,rng.state)
        assert(#drops==1 and drops[1].kind=="item","赐福奖池异常")
        give({{drops[1].itemId,drops[1].count}},p.mult)
        b.blessing=nil
        result.eyes,result.tier=eyes,tier
    elseif op=="try" or op=="take" or op=="next" then
        assert(M.visible(b) and #b.tries==req.attempt,"神像状态已变化")
        if op=="try" then
            assert(b.taken==0 and #b.tries<4,"参悟次数已用完")
            local _,chance=M.stage(b)
            b.tries[#b.tries+1]=rng:nextInt(10000)<chance and 1 or 0
            result.success=b.tries[#b.tries]==1
        elseif op=="take" then
            assert(b.taken==0 and #b.tries==4,"请先完成四次参悟")
            give(M.prizes(b,M.stage(b),st),p.mult)
            b.taken=1
            if qualifies(b) then b.blessing=1 end
        else
            assert(b.taken==1,"请先领取神像奖励")
            assert(not b.blessing,"请先领取神像赐福")
            collect()
            newFloor(p,rng)
        end
    else
        if op=="packet" then
            assert(req.day==os.date("!%Y-%m-%d",now+28800) and M.packetReady(st,now),"今日红包不可领取")
            give({{host.special[2],M.privilege(st,36)}},1)
            p.packetDay=day
        else
            friend(st,p,req,change,give)
        end
    end
    local after=balance(st,R.mirror)
    p.since=after>=M.cap(st) and 0 or (wait==0 and now or math.max(p.since,now+wait-R.seconds))
    p.rng=rng.state
    return result
end
return M
