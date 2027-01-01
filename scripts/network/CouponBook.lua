-- 每个版本的配额只能提交一次。旧读、断线重试、两局同时操作不会覆盖余额。
local Rule=require("hero_coupon_rules")
local M={}
local bookKey="fs_coupon_v1"
local currency="fs_coupon"
local tiers=require("hero_online_config")
local function decode(v)
    if type(v)=="string" then v=cjson.decode(v) end
    assert(type(v)=="table")
    return v
end
local function exact(n)
    local i=math.tointeger(n)
    assert(i and i>=0 and i<=Rule.max)
    return i
end
local function guard(fn,failed)
    local called=false
    return {ok=function(...)
        if called then return end
        called=true
        if not pcall(fn,...) then failed() end
    end,error=function()
        if not called then called=true;failed() end
    end}
end
local function load(uid,fn,failed)
    serverCloud:Get(uid,bookKey,guard(function(rows)
        local v=rows[bookKey]
        if v==nil then fn(nil);return end
        local b=decode(v)
        for _,key in ipairs({"balance","ver","all","gain","cost","day","seconds","last","claimed","carry","updated"}) do
            b[key]=exact(b[key])
        end
        assert(b.gain+b.cost==b.all and b.ver>0)
        fn(b)
    end,failed))
end
local function write(tx,uid,b)
    b.ver=b.ver+1
    tx:QuotaAdd(uid,"ac_v"..b.ver,1,1)
    -- 大额旧档余额按十进制保存，避开 JSON 浮点有效位截断。
    local record={}
    for k,v in pairs(b) do record[k]=v end
    record.balance=tostring(b.balance)
    tx:ScoreSet(uid,bookKey,record)
end
local function lineKey(filter,n) return "ac_"..filter.."_"..n end
local function change(tx,uid,b,kind,amount,item,ref)
    assert(amount~=0)
    b.balance=exact(b.balance+amount)
    local filter=amount>0 and "gain" or "cost"
    if amount>0 then tx:MoneyAdd(uid,currency,amount) else tx:MoneyCost(uid,currency,-amount) end
    b.all,b[filter],b.updated=b.all+1,b[filter]+1,os.time()
    local row={id=b.all,kind=kind,delta=tostring(amount),balance=tostring(b.balance),at=b.updated,item=item,ref=ref}
    tx:ScoreSet(uid,lineKey("all",b.all),row)
    tx:ScoreSet(uid,lineKey(filter,b[filter]),row)
end
local function summary(b)
    return {ver=b.ver,balance=b.balance,updated=b.updated,pending=b.pending,ad=b.ad and b.ad.ticket,
        claimed=b.claimed,date=os.date("!%Y-%m-%d",b.day*86400)}
end

-- 附件券与发放凭证同事务入账，仅在首次预留时执行。
function M.mail(tx,uid,credits,commit,failed)
    if #credits==0 then commit();return end
    load(uid,function(b)
        if not b or b.pending then failed();return end
        for _,v in ipairs(credits) do change(tx,uid,b,"mail",v.amount,nil,v.id) end
        write(tx,uid,b)
        commit()
    end,failed)
end

local function query(uid,r,reply,failed)
    local target=assert(math.tointeger(r.target))
    local k,page=r.filter,exact(r.page)
    assert(target>0 and tostring(target)==r.target and (k=="all" or k=="gain" or k=="cost") and page>=1)
    load(target,function(b)
        if not b then reply("absent");return end
        local pages=math.max(1,(b[k]+5)//6)
        page=math.min(page,pages)
        local data={balance=b.balance,updated=b.updated,page=page,pages=pages,rows={}}
        local top=b[k]-(page-1)*6
        if top==0 then reply("history",data);return end
        local q=serverCloud:BatchGet(target)
        local low=math.max(1,top-5)
        for i=top,low,-1 do q:Key(lineKey(k,i)) end
        q:Fetch(guard(function(rows)
            for i=top,low,-1 do
                local row=decode(rows[lineKey(k,i)])
                row.delta,row.balance=assert(math.tointeger(row.delta)),exact(row.balance)
                data.rows[#data.rows+1]=row
            end
            reply("history",data)
        end,failed))
    end,failed)
end

-- 只累计服务端实测相邻心跳间隔。重连首跳、长时间挂起及重复连接不叠加。
local function online(tx,uid,b,s,r,now)
    local day=(now+28800)//86400
    assert(day>=b.day)
    if day>b.day then
        for i,t in ipairs(tiers) do
            if b.seconds>=60*t.minutes and b.claimed&(1<<(i-1))==0 then b.carry=b.carry+1 end
        end
        b.day,b.claimed,b.seconds=day,0,0
    end
    local since=math.max(s.pulse or now,b.last,day*86400-28800)
    if r.active==true and now-since<=45 then b.seconds=math.min(86400,b.seconds+math.max(0,now-since)) end
    s.pulse=r.active==true and now or nil
    b.last=now
    local mask=exact(r.claimed)
    if r.date==Rule.date(now) then
        for i,t in ipairs(tiers) do
            local flag=1<<(i-1)
            if mask&flag~=0 and b.claimed&flag==0 and b.seconds>=t.minutes*60 then
                b.claimed=b.claimed|flag
                change(tx,uid,b,"online",1,t.minutes)
            end
        end
    end
    if exact(r.carry)>b.carrySeq then
        b.carrySeq=exact(r.carry)
        if b.carry>0 then
            change(tx,uid,b,"carry",b.carry)
            b.carry=0
        end
    end
end

local function transact(uid,s,r,b,reply,failed)
    local op,now=r.op,os.time()
    if not b and op~="sync" then reply("unready");return end
    local tx=serverCloud:BatchCommit("coupon "..op)
    local initial=not b
    if initial then
        local amount=exact(r.initial)
        b={balance=0,ver=0,all=0,gain=0,cost=0,day=(now+28800)//86400,
            seconds=0,last=now,claimed=r.date==Rule.date(now) and exact(r.claimed) or 0,carry=0,carrySeq=exact(r.carry),updated=now}
        tx:QuotaAdd(uid,"ac_import",1,1)
        if amount>0 then change(tx,uid,b,"import",amount) end
    end
    if b.pending then
        if op~="ack" or r.receipt~=b.pending.receipt then reply("pending",summary(b));return end
        b.pending=nil
    elseif op=="sync" then
        if not initial and not r.active and not s.pulse and b.day==(now+28800)//86400 and exact(r.carry)<=b.carrySeq then
            reply("ok",summary(b));return
        end
        online(tx,uid,b,s,r,now)
    elseif op=="ack" then reply("ok",summary(b));return
    elseif op=="pay" then
        if r.version~=b.ver then reply("stale",summary(b));return end
        local valid,q,key,limit=pcall(Rule.quote,r.order,now)
        if not valid or q.cost~=r.price then reply("invalid");return end
        if b.balance<q.cost then reply("poor",summary(b));return end
        if key then tx:QuotaAdd(uid,key,q.n,limit) end
        change(tx,uid,b,q.kind,-q.cost,q.item,q.n)
        q.receipt=b.all
        b.pending=q
    elseif op=="watch" then
        if b.lastWatch and now-b.lastWatch<3 then reply("busy");return end
        b.lastWatch=now
        b.ad={ticket=tostring(b.ver+1).."_"..now,at=now}
    elseif op=="finish" then
        if not b.ad or b.ad.ticket~=r.ticket or now<b.ad.at or now-b.ad.at>600 then
            reply("expired",summary(b));return
        end
        local amount=exact(require("data").global.adCouponPerWatch)
        tx:QuotaAdd(uid,"ac_ad_"..b.ad.ticket,1,1)
        change(tx,uid,b,"watch",amount,nil,b.ad.ticket)
        b.ad=nil
    else reply("invalid");return end
    write(tx,uid,b)
    local version=b.ver
    tx:Commit(guard(function()
        if op~="sync" or initial then
            print("[coupon] "..op.." version="..version.." ledger="..b.all.." balance="..b.balance)
        end
        reply("ok",summary(b))
    end,failed))
end

function M.run(entry,r,reply)
    local uid=entry.userId
    local function failed() reply("failed") end
    if r.op=="query" then
        if not require("network.MailPilot").allowed(entry) then reply("denied");return end
        query(uid,r,reply,failed)
        return
    end
    assert(r.op=="sync" or r.op=="pay" or r.op=="watch" or r.op=="finish" or r.op=="ack")
    load(uid,function(b) transact(uid,entry.state,r,b,reply,failed) end,failed)
end

local sessions=require("urhox-libs.Network.PlayerSessions").Server
local function receive(data)
    local conn=data["Connection"]:GetPtr("Connection")
    local entry=sessions.FromConnection(conn)
    if not entry or entry.awaitingReady or entry.connection~=conn then return end
    local seq=data["No"]:GetInt()
    local raw=data["Data"]:GetString()
    if seq<1 or #raw>1024 then return end
    local s=entry.state
    local now=time.elapsedTime
    if s.wallet and now-s.wallet.at<15 then return end
    if s.lastCoupon and now-s.lastCoupon<0.05 then return end
    local job={at=now}
    s.wallet,s.lastCoupon=job,now
    local function reply(status,result)
        if s.wallet~=job then return end
        s.wallet=nil
        if sessions.FromConnection(conn)~=entry or entry.connection~=conn or entry.awaitingReady then return end
        local m=VariantMap()
        m["No"]=Variant(seq)
        m["Status"]=Variant(status)
        if result then
            result.balance=tostring(result.balance)
            for _,row in ipairs(result.rows or {}) do
                row.balance,row.delta=tostring(row.balance),tostring(row.delta)
            end
        end
        m["Data"]=Variant(cjson.encode(result or {}))
        conn:SendRemoteEvent("FengShenCouponResult",true,m)
    end
    local ok=pcall(function() M.run(entry,decode(raw),reply) end)
    if not ok then reply("invalid") end
end
function HandleFengShenCoupon(_,data)
    if not pcall(receive,data) then print("[coupon] invalid request") end
end
function M.start()
    network:RegisterRemoteEvent("FengShenCoupon")
    SubscribeToEvent("FengShenCoupon","HandleFengShenCoupon")
end
return M
