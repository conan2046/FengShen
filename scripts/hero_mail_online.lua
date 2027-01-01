-- 仅在收到服务器的白名单快照后启用，不接管主线和存档初始化。
local Sessions=require("urhox-libs.Network.PlayerSessions").Client
local GD=require("gamedata")
local Cloud=require("cloudsave")
local Mail=require("hero_mail")
local Payload=require("hero_mail_payload")
local M={}
local id="pilotStone01"
local uid,connected,started,permitted
local pending,serial,nextSync=nil,0,0
local phase="waiting"
local function sameUser()
    return uid and uid==tonumber(Cloud.GetUserId()) and uid==tonumber(Sessions.GetUserId())
end
local function active()
    return connected and sameUser() and network:GetServerConnection()~=nil
end
local function localClaim()
    local s=GD.main and GD.main.heroResources
    local v=tonumber(s and s.mail and s.mail[id])
    return v==2 or v==3
end

-- 这是本次领取的请求号，不是身份凭据。先落盘再请求，换设备不自动续领。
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
local function allow()
    return permitted and active() and Cloud.CanSyncMail()
end
local function deliver(sent,saved,data)
    local title,body=data["Title"]:GetString(),data["Body"]:GetString()
    local stamp=math.tointeger(data["Clock"]:GetString())
    if not stamp or stamp<sent or not Payload.textOK(title,body) then return false end
    local start=time.elapsedTime
    Mail.setPilot({id=id,title=title,sender="封神制作组",body=body,
        sentAt=sent,expiresAt=sent+Payload.days*86400,saved=saved,allow=allow,
        clock=function() return stamp+math.floor(time.elapsedTime-start) end,
        grants={{itemId=Payload.item,count=Payload.count}}})
    return true
end
local notices={
    denied="本次测试仅限本人领取一枚封神石，请核对邮件内容",
    delivered="已收到测试邮件，请到洞府邮箱领取",reserved="本批次已投递，请在原设备继续领取",
    saved="本批次已领取",checking="发信结果核对中，请稍候",empty="暂未查到测试信",
    locked="该奖励已在另一设备申请，请回原设备领取",expired="测试邮件已过期",
    busy="正在处理，请稍后重试",error="邮件服务暂不可用，请稍后核对",offline="请联网后重试",
    timeout="回复超时，请稍后核对邮件状态",storage="无法保存领取编号，请检查本机存储",
    blocked="云存档尚未确认，请联网重新进入",permit="领取已核准",
}
local function notify(cb,status)
    if cb then cb(status=="permit",notices[status] or notices.error,status) end
end
local function cancel(reason)
    local old=pending
    pending=nil
    permitted=false
    if old then notify(old.callback,reason) end
end
local function request(action,callback,draft)
    if pending then notify(callback,"busy");return end
    if not active() then notify(callback,"offline");return end
    local body=VariantMap()
    if action=="send" then
        body["To"]=Variant(draft.to)
        body["Title"]=Variant(draft.title)
        body["Body"]=Variant(draft.body)
        body["Item"]=Variant(Payload.item)
        body["Count"]=Variant(Payload.count)
    end
    if action=="claim" or action=="ack" then
        if not Cloud.CanSyncMail() then notify(callback,"blocked");return end
        local ok,token=pcall(attempt,action=="claim")
        if not ok or not token then notify(callback,"storage");return end
        body["Attempt"]=Variant(token)
    end
    serial=serial+1
    body["Action"]=Variant(action)
    body["No"]=Variant(serial)
    pending={seq=serial,action=action,callback=callback,deadline=time.elapsedTime+14}
    nextSync=time.elapsedTime+20
    local ok=pcall(function() network:GetServerConnection():SendRemoteEvent("FengShenPilot",true,body) end)
    if not ok then cancel("offline") end
end

local function result(data)
    local job=pending
    if not job or not active() or data["No"]:GetInt()~=job.seq then return end
    local status=data["Status"]:GetString()
    local sent=math.tointeger(data["Sent"]:GetString())
    if not notices[status] then status="error" end
    if status=="permit" and job.action~="claim" then status="error" end
    if status=="delivered" or status=="reserved" or status=="permit" or status=="saved" then
        if not sent or sent<=0 or not deliver(sent,status=="saved",data) then cancel("error");return end
        phase=status=="permit" and "reserved" or status
    elseif status=="expired" or status=="empty" then
        phase=status
        Mail.setPilot(nil)
    elseif status=="checking" then
        phase=status
    elseif job.action=="send" then
        phase="checking"
    end
    pending=nil
    if job.action~="sync" or status=="error" then print("[mail-pilot] "..job.action.." "..status) end
    -- 授权仅在这次同步落盘的调用栈中有效，不允许复用或在下一帧直接加物品。
    permitted=status=="permit"
    local ok=pcall(notify,job.callback,status)
    permitted=false
    if not ok then print("[mail-pilot] client callback failed") end
    if phase=="checking" or (phase=="reserved" and localClaim()) then nextSync=time.elapsedTime+2 end
end

function HandleFengShenPilotResult(_,data)
    if not pcall(result,data) then cancel("error") end
end
local function ready(data)
    cancel("offline")
    local actor=tonumber(Sessions.GetUserId())
    local eligible=data["MailProtocol"]:GetInt()==2 and data["MailPilot"]:GetBool()
    if not eligible or actor~=uid then Mail.setPilot(nil);phase="waiting" end
    uid=eligible and math.tointeger(actor) or nil
    connected=uid~=nil
    nextSync=0
    print("[mail-pilot] connected access="..tostring(connected))
end
function HandleFengShenMailReady()
    Sessions.RequestSnapshot()
end
function HandleFengShenMailDisconnected()
    connected=false
    cancel("offline")
end
function M.start()
    if started or not network then return end
    network:RegisterRemoteEvent("FengShenPilotResult")
    SubscribeToEvent("FengShenPilotResult","HandleFengShenPilotResult")
    SubscribeToEvent("ServerReady","HandleFengShenMailReady")
    SubscribeToEvent("ServerDisconnected","HandleFengShenMailDisconnected")
    Sessions.Setup({scene=Scene(),onFreshStart=ready,onApplySnapshot=ready,timeoutSec=30,
        onRestoreTimeout=function() print("[mail-pilot] waiting for server") end})
    started=true
end
function M.stop()
    if started then Sessions.Shutdown() end
    started,connected,uid,pending,permitted=false,false,nil,nil,false
    Mail.setPilot(nil)
    phase="waiting"
end
function M.tick()
    if not uid then return end
    local now=time.elapsedTime
    if pending and now>=pending.deadline then
        if pending.action=="send" then phase="checking" end
        cancel("timeout")
        nextSync=now+1
    end
    if pending or now<nextSync then return end
    nextSync=now+4
    if not sameUser() then Mail.setPilot(nil);phase="waiting";return end
    if not active() then return end
    if phase=="reserved" and localClaim() then request("ack")
    elseif phase~="saved" and phase~="expired" then request("sync") end
end
function M.claim(callback)
    request("claim",callback)
end
function M.saved()
    print("[mail-pilot] local receipt +1")
    nextSync=time.elapsedTime+0.5
    Cloud.Push("auto",function(ok) print("[mail-pilot] cloud saved="..tostring(ok)) end)
end
function M.admin()
    return sameUser() and not GD.previewProfile
end
function M.recipient()
    return M.admin() and tostring(uid) or nil
end
function M.blocked()
    if not M.admin() or not active() then return notices.offline end
    if phase=="saved" or localClaim() then return notices.saved end
    if phase=="delivered" or phase=="reserved" then return "已投递，请查看洞府邮箱" end
    if phase=="expired" then return notices.expired end
    if pending or phase~="empty" then return notices.checking end
end
function M.send(draft,callback)
    local reason=M.blocked()
    if reason then callback(false,reason);return end
    local g=draft.grants[1]
    if #draft.grants~=1 or not Payload.authorized(draft.to,uid,g.itemId,g.count)
        or not Payload.textOK(draft.title,draft.body) then callback(false,notices.denied);return end
    request("send",function(_,msg,status) callback(status=="delivered",msg) end,draft)
end
return M
