-- 广告券网络队列与主线存档、邮件轮询独立，不等待房间或阻塞 Update。
local GD=require("gamedata")
local Cloud=require("cloudsave")
local Rule=require("hero_coupon_rules")
local M={}
local uid,main,version,pending,queued,ack,finish
local started,serial,due,nextSend=false,0,0,0
local tierMask,tierDay=0,nil
function M.received(day,index)
    return tierDay==tonumber(day) and tierMask&(1<<(index-1))~=0
end
local errors={offline="广告券暂不可用",unready="广告券同步中，请稍后再试",busy="广告券正在结算",
    invalid="请重新确认商品",poor="广告券不足",stale="广告券余额已更新，请重新确认",
    pending="上一笔正在结算",denied="无查询权限",absent="此账号暂无广告券账本",
    failed="未确认，请稍后核对余额或限购次数",timeout="正在核对结算结果",expired="本次广告凭证已失效"}
local function callback(job,ok,result)
    if job and job.cb and not pcall(job.cb,ok,result) then print("[coupon] callback failed") end
end
local function active()
    return uid and GD.main and GD.main.heroResources and not GD.previewProfile and Cloud.CanSyncMail()
        and uid==tonumber(Cloud.GetUserId()) and uid==tonumber(require("urhox-libs.Network.PlayerSessions").Client.GetUserId())
        and network:GetServerConnection()~=nil
end
local function reset()
    local p,q=pending,queued
    uid,main,version,pending,queued,ack,finish=nil,nil,nil,nil,nil,nil,nil
    due,nextSend,tierMask,tierDay=0,0,0,nil
    callback(p,false,errors.offline)
    callback(q,false,errors.offline)
end
function M.ready(id)
    if uid~=id then reset() end
    uid,version,due=id,nil,0
end
function M.disconnected()
    local p,q=pending,queued
    pending,queued,version,due=nil,nil,nil,0
    if p~=finish then callback(p,false,errors.offline) end
    callback(q,false,errors.offline)
end
function M.refresh() due=0 end
local function enqueue(data,cb)
    if not active() or main~=GD.main or not version then cb(false,errors.unready);return end
    if queued or finish or (pending and pending.data.op~="sync" and pending.data.op~="ack") then cb(false,errors.busy);return end
    queued={data=data,cb=cb}
end
function M.query(target,filter,page,cb)
    enqueue({op="query",target=target,filter=filter,page=page},cb)
end
function M.watch(cb)
    enqueue({op="watch"},cb)
end
local function ticketPath() return "fs_ad_"..uid..".txt" end
local function saveTicket(value)
    local f=File(ticketPath(),FILE_WRITE)
    if not f or not f:IsOpen() then return end
    f:WriteString(value or "")
    f:Close()
end
local function loadTicket()
    if not fileSystem:FileExists(ticketPath()) then return end
    local f=File(ticketPath(),FILE_READ)
    if not f or not f:IsOpen() then return end
    local v=f:ReadString()
    f:Close()
    if v and v:match("^%d+_%d+$") then return {data={op="finish",ticket=v}} end
end
function M.complete(ticket,cb)
    if not ticket or not uid or main~=GD.main or uid~=tonumber(Cloud.GetUserId()) then return end
    finish={data={op="finish",ticket=ticket},cb=cb}
    pcall(saveTicket,ticket)
end
function M.pay(kind,req,cb)
    if not active() or not version or main~=GD.main then cb(false,errors.unready);return end
    ---@type table
    local st=main.heroResources
    local ok,section=pcall(require("hero_resource_save").prepare,main,kind,tonumber(st.sequence[kind] or 0)+1,req)
    if not ok then cb(false,tostring(section):gsub("^.-:%d+: ",""));return end
    local price=tonumber(st.items[Rule.key] or 0)-tonumber(section.items[Rule.key] or 0)
    if price<=0 then cb(false,errors.invalid);return end
    enqueue({op="pay",order=Rule.order(kind,req),price=price},cb)
end
local function normalize(t)
    for k,v in pairs(t) do
        if k=="balance" or k=="delta" or type(v)=="number" then t[k]=assert(math.tointeger(v))
        elseif type(v)=="table" then normalize(v) end
    end
    return t
end
local function result(data)
    local job=pending
    if not job or job.seq~=data["No"]:GetInt() or not active() or GD.main~=main then return end
    local status=data["Status"]:GetString()
    local out=normalize(cjson.decode(data["Data"]:GetString()))
    local op=job.data.op
    pending=nil
    if op=="query" then
        callback(job,status=="history",status=="history" and out or errors[status] or errors.failed)
        return
    end
    if op=="finish" and (status=="ok" or status=="expired") then
        finish=nil
        pcall(saveTicket,"")
    end
    local receipt
    if out.ver and out.balance then
        local saved
        saved,receipt=GD.ApplyCouponReceipt(out)
        if not saved then
            print("[coupon] save pending "..tostring(receipt))
            version,due=nil,time.elapsedTime+4
            callback(job,false,"广告券结算待恢复")
            return
        end
        version=out.ver
        tierMask,tierDay=out.claimed,require("hero_weekly").dayIndex(out.date)
        if out.pending then
            ack=out.pending.receipt
            if not receipt.duplicate then Cloud.Push("auto") end
        elseif op=="ack" then ack=nil end
        if op=="pay" and status=="ok" then
            assert(out.pending and out.pending.kind==job.data.order.kind)
        end
    elseif status=="failed" or status=="unready" then
        version,due,nextSend=nil,time.elapsedTime+2,time.elapsedTime+2
    end
    if op=="finish" and finish then nextSend=time.elapsedTime+4;return end
    if status=="ok" then
        callback(job,true,op=="pay" and receipt or out)
    else
        callback(job,false,errors[status] or errors.failed)
    end
end
function HandleFengShenCouponResult(_,data)
    if not pcall(result,data) then
        print("[coupon] invalid response")
        version,due=nil,time.elapsedTime+3
    end
end
function M.start()
    if started then return end
    network:RegisterRemoteEvent("FengShenCouponResult")
    SubscribeToEvent("FengShenCouponResult","HandleFengShenCouponResult")
    started=true
end
function M.stop() reset();started=false end
local function sync()
    ---@type table
    local st=main.heroResources
    local a=st.activity
    local today=Rule.date(os.time())
    local current=a and tonumber(a.last)==require("hero_weekly").dayIndex(today)
    local online=current and a.online
    return {data={op="sync",date=today,active=not not online,claimed=tonumber(online and online.claimed or 0),
        initial=tostring(st.items[Rule.key] or "0"),carry=tonumber(st.sequence.couponCarry or 0)}}
end
local function tick()
    if not active() then
        if pending or queued or version then M.disconnected() end
        return
    end
    local now=time.elapsedTime
    if main~=GD.main then
        local id=uid
        reset()
        uid,main=id,GD.main
        local ok,job=pcall(loadTicket)
        if ok then finish=job end
    end
    if pending then
        if now<pending.untilTime then return end
        local job=pending
        pending,version,due=nil,nil,now+1
        if job~=finish then callback(job,false,errors.timeout) end
    end
    if now<nextSend then return end
    local job
    if ack then job={data={op="ack",receipt=ack}}
    elseif not version then
        if now<due then return end
        job=sync()
    elseif finish then job=finish
    elseif queued then job,queued=queued,nil
    elseif now>=due then job=sync()
    else return end
    serial=serial+1
    if job.data.op=="sync" then due=now+20 end
    if job.data.op=="pay" then job.data.version=version end
    job.seq,job.untilTime=serial,now+12
    pending,nextSend=job,now+0.25
    local m=VariantMap()
    m["No"]=Variant(serial)
    m["Data"]=Variant(cjson.encode(job.data))
    network:GetServerConnection():SendRemoteEvent("FengShenCoupon",true,m)
end
function M.tick()
    if uid and not pcall(tick) then
        print("[coupon] waiting for next connection")
        reset()
    end
end
return M
