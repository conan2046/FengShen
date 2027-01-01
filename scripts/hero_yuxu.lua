-- 玉虚宫单机事务。所有可变数据位于 gear 草稿，存档仅含非负整数及字符串键。
local C=require("hero_yuxu_config")
local rule,localRule=C.rules[1],C.localRule[1]
local random=require("hero_random")
local neutral={seats={},quality={0,0},base=0,cap=0,real=0,third=0,high=0}
local function blessing(st)
    return st.gear.duobao and require("hero_duobao").jade(st) or neutral
end
local M={cfg=C,rule=rule}
local function number(n,max)
    assert(math.type(n)=="integer" and n>=0 and (not max or n<=max),"玉虚宫存档字段无效")
    return n
end
local function fresh()
    return {affixVersion=1,done=0,serial=0,base={0,0,0},grid={},books={},team={},skip=0,multi=0,auto=0,day=0,ads=0}
end
function M.unlocked(st,day)
    return require("hero_main_task").buildingOpen(st,day,rule,"yuxu",79)
end
function M.lockHint()
    return require("hero_main_task").calendarHint(rule.days,rule.tasks)
end
local function level(done)
    local lo,hi=1,#C.exp
    while lo<hi do
        local mid=(lo+hi+1)//2
        if C.exp[mid].standardNum>done then hi=mid-1 else lo=mid end
    end
    return C.exp[lo]
end
-- 暂无藏经楼贤者等级，单机按累计研读本数折算，最低第 1 档。
local function quality(done)
    local id=1
    while C.quality[id+1] and C.quality[id+1].limit<=done*localRule.qualityStep do id=id+1 end
    return id
end
local function limit(rows,id)
    for _,r in ipairs(rows) do if r[1]==id then return r[2] end end
    error("词条未配置")
end
function M.name(b)
    local def=C.books[b.id]
    return (b.real==1 and "真·" or "")..(b.other and def.finalName or def.name)
end
function M.icon(b)
    local def=C.books[b.id]
    if b.other then return b.plus==1 and def.plus or def.final end
    return def.initial
end
function M.attr(id) return require("hero_attributes").definition(id).nameCN end
local function seatOf(p,uid)
    for i=1,#C.slots do if p.team[tostring(i)]==uid then return i end end
end
M.seatOf=seatOf
function M.totals(p,jade)
    jade=jade or neutral
    local totals,caps={},level(p.done).allLimit
    for key,uid in pairs(p.team) do
        local book=assert(p.books[tostring(uid)])
        local extra=C.slots[tonumber(key)].addAttr+(jade.seats[tonumber(key)] or 0)
        for i,a in ipairs(book.attrs) do
            if i>1 and not book.other then break end
            totals[a[1]]=(totals[a[1]] or 0)+a[2]*(10000+extra)
        end
    end
    for id,n in pairs(totals) do totals[id]=math.min(n//10000,limit(caps,id)*(10000+jade.cap)//10000) end
    return totals
end
function M.attributes(st)
    local p=st.gear.yuxu
    local result={}
    local jade=blessing(st)
    for i,n in ipairs(p.base) do result[i]={type=3+i,up=n*(10000+jade.base)//10000} end
    for id,n in pairs(M.totals(p,jade)) do result[#result+1]={type=id,up=n} end
    return result
end
local function energy(slot,now,cap)
    if not slot or slot.energy>=cap then return cap,0 end
    local elapsed=math.max(0,now-slot.since)
    local value=math.min(cap,slot.energy+elapsed//rule.recovery)
    return value,value==cap and 0 or rule.recovery-elapsed%rule.recovery
end
local function count(p)
    local a,b=0,0
    for _,v in pairs(p.books) do if v.other then b=b+1 else a=a+1 end end
    return a,b
end
function M.view(st,now)
    local p=st.gear.yuxu or fresh()
    local exp=level(p.done)
    local v={p=p,exp=exp,lv=p.done==0 and 0 or exp.id,q=quality(p.done),level=st.actor.level,
        candles=st.items[tostring(rule.costItem)] or 0,potions=st.items[tostring(rule.potionItem)] or 0,
        free=rule.freeLimit-(p.day==(now+28800)//86400 and p.ads or 0),empty=0,grid={},now=now}
    for i,lv in ipairs(rule.grid) do
        local slot=p.grid[tostring(i)]
        local n,wait=energy(slot,now,exp.localMaxEnergy)
        v.grid[i]={energy=n,wait=wait,book=slot and slot.book,open=v.level>=lv}
        if v.level>=lv and not v.grid[i].book then v.empty=v.empty+1 end
    end
    v.pending,v.combined=count(p)
    v.jade=blessing(st)
    return v
end
function M.dot(st)
    if not M.unlocked(st) then return false end
    local p=st.gear.yuxu
    if p then
        for _,b in pairs(p.books) do if b.reward and tonumber(b.reward)>0 then return true end end
    end
    for i,lv in ipairs(rule.grid) do
        local s=p and p.grid[tostring(i)]
        if tonumber(st.actor.level)>=lv then
            if not s or not s.book then
                if tonumber(st.items[tostring(rule.costItem)] or 0)>0 then return true end
            elseif tonumber(s.book.read)>=tonumber(s.book.need) or tonumber(s.energy)>=localRule.progressStep then return true end
        end
    end
    return false
end
local function weighted(rng,rows,key)
    local sum=0
    for _,row in ipairs(rows) do sum=sum+row[key] end
    local roll=rng:nextInt(sum)
    for _,row in ipairs(rows) do
        roll=roll-row[key]
        if roll<0 then return row end
    end
end
local function affix(rng,def,jade)
    local weights=def.attrQualityPro
    if jade and jade.quality[1]>0 then
        weights={table.unpack(weights)}
        weights[jade.quality[1]+1]=jade.quality
    end
    local a=def.attr[rng:nextInt(#def.attr)+1]
    local rank=weighted(rng,weights,2)[1]
    local n=a[3][1]+rng:nextInt(a[3][2]-a[3][1]+1)
    return {a[1],math.max(1,n*def.attrQualityValue[rank+1]//10000),rank}
end

-- 高级属性指研读取得的词条，不限稀有度。以完成时的数值入库，供奉只计算席位加成。
local function study(b,jade)
    local function boost(a)
        a[2]=a[2]*(10000+jade.high)//10000
    end
    boost(b.attrs[1])
    if b.real==1 then
        local index=b.other and 3 or 2
        local extra=b.attrs[index] or affix(random(b.seed),C.books[b.id],jade)
        boost(extra)
        extra[2]=extra[2]*jade.third//10000
        if b.other then b.attrs[3]=extra
        else b.extra=extra;b.attrs[2]=nil end
    end
end

-- 旧版成书可能缺少第三条。只迁移已入库的书，格内残卷仍在完成研读时结算。
function M.restore(st)
    local p=st.gear.yuxu
    if p.affixVersion then return end
    local jade=blessing(st)
    for _,b in pairs(p.books) do study(b,jade) end
    p.affixVersion=1
end

local function roll(rng,q,kind,exp,jade)
    local pool={}
    for side=0,1 do
        if kind==nil or kind==side then
            for i=1,5 do pool[#pool+1]=C.books[(1+side)*100+i] end
        end
    end
    local def=weighted(rng,pool,"weight")
    local qualities={}
    for i=1,q do qualities[i]=C.quality[i] end
    local tier=weighted(rng,qualities,"probability")
    local function range(r) return r[1]+rng:nextInt(r[2]-r[1]+1) end
    local b={id=def.id,q=tier.id,read=0,need=exp.readMaxUse,base={0,0,0},target={},attrs={affix(rng,def,jade)}}
    if jade and jade.real>0 and rng:nextInt(10000)<jade.real then
        b.real=1
        -- 保持旧版祈愿随机序列和书友奖励。未预抽的词条由 study 用书内种子生成，真卷必有一条。
        if rng:nextInt(10000)<jade.third then b.attrs[2]=affix(rng,def,jade) end
    end
    for i,row in ipairs(tier.attr) do b.target[i]=range(row[2]) end
    return b
end
-- 候选固定绑定该残卷，刷新页面不能重抽另一方品质。
function M.partners(b)
    local kind=1-C.books[b.id].type
    local list,rng={},random(b.seed)
    for i=1,localRule.partnerCount do
        local peer=roll(rng,b.pool,kind,C.exp[1])
        local ids=C.books[peer.id].npcID
        peer.friend=C.friends[ids[(i-1)%#ids+1]].name
        peer.award=C.quality[b.q].award[2]+C.quality[peer.q].award[2]
        list[i]=peer
    end
    return list
end
local function checkedBook(b,p)
    assert(C.books[b.id] and C.quality[b.q] and b.uid>0 and number(b.uid,p.serial))
    number(b.read,b.need)
    assert(b.need>0 and C.quality[b.pool] and b.seed>0 and number(b.seed,0xffffffff))
    for i=1,3 do number(b.base[i]) end
    local expected=b.other and 2 or 1
    assert((not b.real or b.real==1) and (#b.attrs==expected or b.real==1 and #b.attrs==expected+1))
    local function check(a)
        assert(limit(C.exp[1].allLimit,a[1]) and C.ranks[a[3]+1])
        number(a[2])
    end
    for _,a in ipairs(b.attrs) do check(a) end
    if b.extra then
        assert(b.real==1 and not b.other and #b.attrs==1)
        check(b.extra)
    end
end
function M.validate(st)
    local p=st.gear.yuxu
    assert(p.affixVersion==nil or p.affixVersion==1,"玉虚宫词条版本无效")
    number(p.done);number(p.serial);number(p.day);number(p.ads,rule.freeLimit)
    number(p.auto,1);number(p.skip,1);number(p.multi,1)
    local exp=level(p.done)
    local seen={}
    for i=1,3 do number(p.base[i]) end
    for k,s in pairs(p.grid) do
        assert(rule.grid[tonumber(k)])
        number(s.energy,exp.localMaxEnergy);number(s.since)
        local b=s.book
        if b then
            checkedBook(b,p)
            assert(not b.other and not seen[b.uid])
            for i=1,3 do number(b.target[i]);assert(b.target[i]>=b.base[i]) end
            seen[b.uid]=true
        end
    end
    for k,b in pairs(p.books) do
        checkedBook(b,p)
        assert(k==tostring(b.uid) and not seen[b.uid] and b.read==b.need)
        if p.affixVersion and b.real==1 then
            assert(b.other and #b.attrs==3 or b.extra,"真卷词条缺失")
        end
        if b.other then
            assert(C.books[b.other].type~=C.books[b.id].type)
            number(b.plus,1);number(b.favorite,1);number(b.reward);number(b.new,1)
        end
    end
    local a,b=count(p)
    assert(a<=rule.pending and b<=rule.capacity and a+b<=p.done)
    local used={}
    for k,uid in pairs(p.team) do
        assert(C.slots[tonumber(k)] and p.books[tostring(uid)] and not used[uid],"供奉记录无效")
        used[uid]=true
    end
end
local function gain(p,b)
    for i=1,3 do p.base[i]=p.base[i]+b[i] end
end
local function read(s,p,now)
    local b=assert(s.book,"请先祈愿")
    assert(b.read<b.need,"已研读完毕")
    assert(s.energy>=rule.cost,"精力不足")
    if s.since==0 then s.since=now end
    s.energy=s.energy-rule.cost
    b.read=b.read+1
    local gains={0,0,0}
    if b.read==b.need or b.read%localRule.progressStep==0 then
        for i,n in ipairs(b.target) do
            local nextValue=n*b.read//b.need
            gains[i]=nextValue-b.base[i]
            b.base[i]=nextValue
        end
    end
    return gains
end
function M.apply(st,req,change)
    assert(M.unlocked(st,req.day),"玉虚宫尚未开放")
    local now=req.now//1000
    local v=M.view(st,now)
    local p,op,cap=v.p,req.op,v.exp.localMaxEnergy
    st.gear.yuxu=p
    for i,row in ipairs(v.grid) do
        local k=tostring(i)
        local slot=p.grid[k] or {}
        p.grid[k]=slot
        slot.energy=row.energy
        slot.since=row.wait==0 and 0 or math.max(slot.since,now+row.wait-rule.recovery)
    end
    local i=req.slot or 1
    local s=assert(p.grid[tostring(i)],"无效研读格")
    local b=s.book
    local result={}
    if op=="setting" then
        assert(req.key=="skip" or req.key=="auto" or req.key=="multi")
        p[req.key]=1-p[req.key]
    elseif op=="visit" then
        assert(v.empty>0,"研读格已满")
        assert(v.candles>0,"长明烛不足，可在藏宝阁兑换")
        local n=math.min(p.multi==1 and v.empty or 1,v.candles)
        if req.count then assert(n==req.count,"祈愿数量已变化") end
        local rng=random(p.rng or st.random.gear)
        result.draws={}
        for j,row in ipairs(v.grid) do
            if #result.draws==n then break end
            if row.open and not row.book then
                local book=roll(rng,v.q,nil,v.exp,v.jade)
                p.serial=p.serial+1
                book.uid,book.pool,book.seed=p.serial,v.q,rng:nextInt(0xfffffffe)+1
                p.grid[tostring(j)].book=book
                table.insert(result.draws,{slot=j,book=M.icon(book),name=M.name(book),high=book.attrs[1][3]>=localRule.highRank})
            end
        end
        p.rng=rng.state
        change(st,rule.costItem,-n)
    elseif op=="video" then
        assert(req.videoCompleted==true and v.free>0 and req.remaining==v.free,"本次领取未生效")
        p.day,p.ads=(now+28800)//86400,rule.freeLimit-v.free+1
        change(st,rule.potionItem,rule.freeCount)
        result.grants={{itemId=rule.potionItem,count=rule.freeCount}}
    elseif op=="refill" or op=="read" or op=="finish" then
        assert(v.grid[i].open and b and b.uid==req.uid,"研读格已变化")
        if op=="refill" then
            local n=number(req.count)
            assert(n>0 and n<=v.potions and n<=cap-s.energy and b.read<b.need,"精力或库存已变化，请重新选择")
            change(st,rule.potionItem,-n)
            s.energy=s.energy+n
            if s.energy==cap then s.since=0 end
        elseif op=="read" then
            assert(req.progress==b.read,"研读进度已更新")
            if req.auto then
                assert(p.auto==1)
                for j,row in ipairs(v.grid) do
                    if j~=i and row.open and row.book and row.book.read<row.book.need and row.energy>=rule.cost then
                        read(p.grid[tostring(j)],p,now)
                    end
                end
            end
            result.gains=read(s,p,now)
        else
            assert(b.read==b.need,"研读尚未完成")
            assert(v.pending<rule.pending,"待拼合残卷已满，请先拼合")
            p.done=p.done+1
            s.book=nil
            b.target=nil
            study(b,v.jade)
            p.books[tostring(b.uid)]=b
            gain(p,b.base)
            local nextCap=level(p.done).localMaxEnergy
            if nextCap>cap then
                for _,slot in pairs(p.grid) do if slot.since==0 then slot.since=now end end
            end
            result.book=b
            result.level=level(p.done).id
            result.quality=quality(p.done)
        end
    else
        local item=p.books[tostring(req.uid)]
        if op=="seat" then
            local key=tostring(req.seat)
            assert(v.level>=assert(C.slots[req.seat]).unlock[2],"供奉席未解锁")
            assert((p.team[key] or 0)==req.previous,"供奉席已变化")
            if req.uid==0 then
                assert(p.team[key],"当前为空席")
                p.team[key]=nil
            else
                assert(item and not seatOf(p,req.uid),"该典籍已供奉或不存在")
                p.team[key]=req.uid
                result.enter=req.previous==0
            end
        elseif op=="combine" then
            assert(item and not item.other,"残卷已拼合或不存在")
            assert(v.combined<rule.capacity,"秘卷已满，请先移出不再展示的秘卷")
            local peer=assert(M.partners(item)[req.peer],"书友已失效")
            result.left,result.right=M.icon(item),M.icon(peer)
            result.before={table.unpack(item.base)}
            item.other,item.favorite,item.reward,item.new=peer.id,0,peer.award,1
            local other=peer.attrs[1]
            other[2]=math.min(other[2],limit(v.exp.pairLimit,other[1]))
            item.attrs[2],item.attrs[3],item.extra=other,item.extra,nil
            item.plus=item.real or 0
            for _,a in ipairs(item.attrs) do
                if a[3]>=localRule.highRank then item.plus=1 end
            end
            for j,n in ipairs(peer.target) do
                local up=math.min(n,item.base[j]*rule.factor)
                item.base[j]=item.base[j]+up
                p.base[j]=p.base[j]+up
            end
            result.book=item
        else
            assert(item and item.other,"秘卷不存在")
            if op=="reward" then
                assert(item.reward>0,"奖励已领取")
                local id=C.quality[item.q].award[1]
                change(st,id,item.reward)
                result.grants={{itemId=id,count=item.reward}}
                item.reward,item.new=0,0
            elseif op=="favorite" then item.favorite=1-item.favorite
            elseif op=="remove" then
                assert(item.reward==0 and item.favorite==0 and not seatOf(p,item.uid),"请先领取奖励、取消收藏并取下供奉")
                p.books[tostring(item.uid)]=nil
            else error("无效玉虚宫操作") end
        end
    end
    return result
end
return M
