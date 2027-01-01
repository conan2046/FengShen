-- 收信只需身份一致；发信另需服务端快照授权。轮询和重连不得阻塞主线。
local Sessions=require("urhox-libs.Network.PlayerSessions").Client
local GD=require("gamedata")
local Cloud=require("cloudsave")
local Mail=require("hero_mail")
local P=require("hero_mail_payload")
local M={}
local uid,admin,connected,started,permitted
local pending,serial,nextSync=nil,0,0
local inbox,acks={},{}
local function sameUser()
    return uid and uid==tonumber(Cloud.GetUserId()) and uid==tonumber(Sessions.GetUserId())
end
local function active()
    return connected and sameUser() and network:GetServerConnection()~=nil
end
local function localClaim(id)
    local s=GD.main and GD.main.heroResources
    local v=tonumber(s and s.mail and s.mail[id])
    return v==2 or v==3
end
local function clear()
    inbox,acks={},{}
    Mail.setInbox({})
end

-- 这是本账号在当前设备上的恢复编号，不是身份凭据。先落盘再请求，换设备不自动续领。
local function attempt(create)
    local path="fs_pilot01_"..tostring(uid)..".txt"
    if not fileSystem:FileExists(path) then
        if not create then return end
        local f=File(path,FILE_WRITE)
        if not f or not f:IsOpen() then return end
        local text=string.format("%08x%08x%08x%08x",os.time(),math.random(0,2147483647),
            math.random(0,2147483647),math.random(0,2147483647))
        local ok=f:WriteString(text)
        f:Close()
        if not ok then return end
    end
    local f=File(path,FILE_READ)
    if not f or not f:IsOpen() then return end
    local value=f:ReadString()
    f:Close()
    if value and #value==32 and value:match("^%x+$") then return value end
end
local function allow(id)
    return permitted and permitted[id] and active() and Cloud.CanSyncMail()
end
local function readLetter(data)
    local id=data["Id"]:GetString()
    assert(P.validId(id) or id=="pilotStone01")
    local title,body=data["Title"]:GetString(),data["Body"]:GetString()
    local sent=assert(math.tointeger(data["Sent"]:GetString()))
    assert(sent>0 and P.textOK(title,body))
    return {id=id,title=title,sender="封神制作组",body=body,sentAt=sent,expiresAt=sent+P.days*86400,
        allow=allow,grants=assert(P.unpack(data["Items"]:GetString()))}
end
local function updateInbox(job,data)
    local stamp=assert(math.tointeger(data["Clock"]:GetString()))
    local start=time.elapsedTime
    local function clock() return stamp+math.floor(time.elapsedTime-start) end
    local nextInbox,letters,saved,reserved={},{},{},{}
    for id in data["Saved"]:GetString():gmatch("[^,]+") do saved[id]=true end
    for id in data["Reserved"]:GetString():gmatch("[^,]+") do reserved[id]=true end
    for id in data["Ids"]:GetString():gmatch("[^,]+") do
        local m=assert(job.letters[id] or inbox[id])
        assert(not nextInbox[id] and m.sentAt<=stamp)
        if not inbox[id] then print("[mail-pilot] received "..id.." "..P.pack(m.grants)..(saved[id] and " claimed" or " available")) end
        m.clock,m.saved=clock,saved[id] or false
        nextInbox[id],letters[#letters+1]=m,m
    end
    local retry={}
    for id in pairs(reserved) do
        if localClaim(id) then retry[#retry+1]=id end
    end
    inbox,acks=nextInbox,retry
    Mail.setInbox(letters)
end
local retryText="暂未领取，请稍后再试"
local notices={
    denied="请核对发奖权限、玩家 ID 和附件",delivered="邮件已投递至指定账号",
    checking="投递尚未确认，可再次查询，请勿重新发信",saved="该邮件已领取",
    locked="请在原设备继续领取",expired="邮件已过期或不存在",busy="正在处理，请稍后重试",
    error="操作未确认，请稍后再试",offline="发奖服务暂不可用",timeout="结果未确认，请在当前确认页查询",
    storage="无法保存领取编号，请检查本机存储",blocked="存档尚未确认，请重新进入后再领",permit="领取已核准",
}
local function notify(job,status)
    if not job.callback then return end
    local msg=notices[status] or notices.error
    if status=="delivered" and not job.seen then
        msg="已存入邮箱，暂未检测到对方在同服打开新版"
    end
    if job.action=="claim" and (status=="offline" or status=="error" or status=="timeout" or status=="busy") then
        msg=retryText
    end
    job.callback(status=="permit" or status=="delivered",msg)
end
local function cancel(reason)
    local old=pending
    pending,permitted=nil,nil
    if old then notify(old,reason) end
end
local function request(action,ids,callback,draft)
    local job={action=action,ids=ids,callback=callback,letters={}}
    if pending then notify(job,"busy");return end
    if not active() then notify(job,"offline");return end
    local body=VariantMap()
    if action=="send" or action=="check" then
        job.id=draft.id
        body["Id"]=Variant(draft.id)
        body["To"]=Variant(draft.to)
        body["Title"]=Variant(draft.title)
        body["Body"]=Variant(draft.body)
        body["Items"]=Variant(P.pack(draft.grants))
    else
        body["Ids"]=Variant(table.concat(ids,","))
    end
    if action=="claim" or action=="ack" then
        if not Cloud.CanSyncMail() then notify(job,"blocked");return end
        local ok,token=pcall(attempt,action=="claim")
        if not ok or not token then notify(job,"storage");return end
        body["Attempt"]=Variant(token)
    end
    serial=serial+1
    body["Action"]=Variant(action)
    body["No"]=Variant(serial)
    job.seq,job.deadline=serial,time.elapsedTime+14
    pending=job
    local ok=pcall(function() network:GetServerConnection():SendRemoteEvent("FengShenPilot",true,body) end)
    if not ok then cancel("offline") end
end

local function result(data)
    local job=pending
    if not job or not active() or data["No"]:GetInt()~=job.seq then return end
    local status=data["Status"]:GetString()
    if job.action=="sync" and status=="letter" then
        local m=readLetter(data)
        job.letters[m.id]=m
        return
    end
    if job.action=="sync" and status=="inbox" then
        updateInbox(job,data)
    elseif status=="permit" then
        assert(job.action=="claim")
    elseif status=="delivered" then
        assert((job.action=="send" or job.action=="check") and data["Id"]:GetString()==job.id)
        job.seen=data["MailboxSeen"]:GetBool()
        print("[mail-pilot] stored "..job.id.." mailboxSeen="..tostring(job.seen))
    elseif not notices[status] then status="error" end
    pending=nil
    if job.action~="sync" or status=="error" then
        print("[mail-pilot] "..job.action.." "..status.." "..(job.id or table.concat(job.ids,",")))
    end
    if job.action~="sync" then nextSync=time.elapsedTime+0.4 end
    if job.action=="ack" then acks={} end
    -- 授权仅限这次同步写档的调用栈和本次核准的信件编号。
    if status=="permit" then
        permitted={}
        for _,id in ipairs(job.ids) do permitted[id]=true end
    end
    local ok=pcall(notify,job,status)
    permitted=nil
    if not ok then print("[mail-pilot] client callback failed") end
end
function HandleFengShenPilotResult(_,data)
    if not pcall(result,data) then print("[mail-pilot] invalid response");cancel("error") end
end
local function ready(data)
    cancel("offline")
    local actor=math.tointeger(Sessions.GetUserId())
    if data["MailProtocol"]:GetInt()~=P.protocol or not actor or actor<=0 then actor=nil end
    if not actor or actor~=uid then clear() end
    uid,connected=actor,actor~=nil
    admin=connected and data["MailPilot"]:GetBool()
    if data["CouponProtocol"] and data["CouponProtocol"]:GetInt()==1 then
        require("hero_coupon_online").ready(uid)
    end
    nextSync=0
    print("[mail-pilot] connected inbox="..tostring(connected).." admin="..tostring(admin))
end
function HandleFengShenMailReady()
    Sessions.RequestSnapshot()
end
function HandleFengShenMailDisconnected()
    connected=false
    require("hero_coupon_online").disconnected()
    cancel("offline")
end
function M.start()
    if started or not network then return end
    network:RegisterRemoteEvent("FengShenPilotResult")
    require("hero_coupon_online").start()
    SubscribeToEvent("FengShenPilotResult","HandleFengShenPilotResult")
    SubscribeToEvent("ServerReady","HandleFengShenMailReady")
    SubscribeToEvent("ServerDisconnected","HandleFengShenMailDisconnected")
    Sessions.Setup({scene=Scene(),onFreshStart=ready,onApplySnapshot=ready,timeoutSec=30,
        onRestoreTimeout=function() print("[mail-pilot] waiting for server") end})
    started=true
end
function M.stop()
    require("hero_coupon_online").stop()
    if started then Sessions.Shutdown() end
    started,connected,admin,uid,pending,permitted=false,false,false,nil,nil,nil
    clear()
end
function M.tick()
    if connected then require("hero_coupon_online").tick() end
    if not uid or GD.previewProfile then return end
    local now=time.elapsedTime
    if pending and now>=pending.deadline then
        cancel("timeout")
        nextSync=now+1
    end
    if pending or now<nextSync then return end
    nextSync=now+4
    if not sameUser() then clear();return end
    if not active() then return end
    if #acks>0 and Cloud.CanSyncMail() then
        local ids=acks
        acks={}
        request("ack",ids)
        return
    end
    local known={}
    for id in pairs(inbox) do if P.validId(id) then known[#known+1]=id end end
    request("sync",known)
end
function M.claim(ids,callback)
    request("claim",ids,callback)
end
function M.saved(ids)
    require("hero_coupon_online").refresh()
    local s=GD.main.heroResources
    for _,id in ipairs(ids) do
        local parts={}
        for _,g in ipairs(inbox[id].grants) do
            local key=tostring(g.itemId)
            local suffix=g.itemId==require("hero_coupon_rules").id and " server credit" or " balance="..tostring(s.items[key])
            parts[#parts+1]=key.."+"..g.count..suffix
        end
        print("[mail-pilot] local receipt "..id.." "..table.concat(parts,","))
    end
    acks=ids
    nextSync=time.elapsedTime+0.5
    local batch=table.concat(ids,",")
    Cloud.Push("auto",function(ok) print("[mail-pilot] cloud saved="..tostring(ok).." "..batch) end)
end
function M.admin()
    return admin and sameUser() and not GD.previewProfile
end
function M.recipient()
    return M.admin() and tostring(uid) or nil
end
function M.blocked()
    if not M.admin() or not active() then return notices.offline end
    if pending then return notices.busy end
end
function M.send(draft,callback)
    local reason=M.blocked()
    if reason then callback(false,reason);return end
    if P.audience(draft.to)~="one" or not P.pack(draft.grants)
        or not P.textOK(draft.title,draft.body) then callback(false,notices.denied);return end
    -- 本确认页只申请一次投递。即使首次回调丢失，后续也只回查。
    local action=draft.id and "check" or "send"
    draft.id=draft.id or string.format("m%08x%08x%08x",os.time(),math.random(0,2147483647),math.random(0,2147483647))
    request(action,{},callback,draft)
end
return M
