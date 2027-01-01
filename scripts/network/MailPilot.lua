-- 一次性自投。客户端提交标题、正文和预览参数，实际收件人和物品由服务端固定。
local sessions=require("urhox-libs.Network.PlayerSessions").Server
local Payload=require("hero_mail_payload")
local M={}
local account=1812170124
local channel,key,quota="fs_pilot_mail01","fs_pilot_receipt01","fs_pilot_once01"
local lifetime=Payload.days*86400
local function decode(v)
    if type(v)=="table" then return v end
    if type(v)=="string" then
        local ok,t=pcall(cjson.decode,v)
        if ok and type(t)=="table" then return t end
    end
end

function M.allowed(entry)
    return entry.userId==account
end

local function run(entry,seq,op,token,draft)
    local uid,conn,st=entry.userId,entry.connection,entry.state
    local letter
    local function active()
        return sessions.Get(uid)==entry and entry.connection==conn and not entry.awaitingReady
            and sessions.FromConnection(conn)==entry
    end
    local function send(status,sent)
        if not active() then return end
        local r=VariantMap()
        r["No"]=Variant(seq)
        r["Status"]=Variant(status)
        r["Sent"]=Variant(tostring(sent or 0))
        r["Clock"]=Variant(tostring(os.time()))
        if letter and sent then
            r["Title"]=Variant(letter.title)
            r["Body"]=Variant(letter.body)
        end
        conn:SendRemoteEvent("FengShenPilotResult",true,r)
        if op~="sync" or status=="error" then print("[mail-pilot] "..op.." "..status) end
    end
    if not serverCloud then send("error");return end
    if op=="send" and (not Payload.authorized(draft.to,uid,draft.item,draft.count)
        or not Payload.textOK(draft.title,draft.body)) then send("denied");return end
    local now=time.elapsedTime
    if st.pilot and st.pilot.conn==conn and now-st.pilot.time<12 then send("busy");return end
    if st.lastPilot and st.lastOp==op and now-st.lastPilot<0.2 then send("busy");return end
    st.lastPilot,st.lastOp=now,op
    local job={conn=conn,time=now}
    st.pilot=job
    local function finish(status,sent)
        if st.pilot~=job then return end
        st.pilot=nil
        send(status,sent)
    end
    local function events(stage,fn)
        local called=false
        local function callback(ok,...)
            if called or st.pilot~=job or not active() then return end
            called=true
            if ok and pcall(fn,...) then return end
            print("[mail-pilot] failed "..stage)
            finish("error")
        end
        return {ok=function(...) callback(true,...) end,error=function() callback(false) end}
    end

    -- 配额和领取请求编号在同一事务内写入。超时只允许原设备用原编号查询、续领。
    local function readReceipt(nextStep)
        serverCloud:Get(uid,key,events("lookup",function(rows)
            assert(type(rows)=="table")
            if rows[key]==nil then nextStep(nil);return end
            local v=assert(decode(rows[key]))
            assert(v.batch==channel and type(v.owner)=="string" and math.tointeger(v.sent)
                and type(v.saved)=="boolean" and Payload.textOK(v.title,v.body))
            letter=v
            nextStep(v)
        end))
    end
    local function commit(sent,done)
        local tx=serverCloud:BatchCommit(done and "pilot mail saved" or "pilot mail reserve")
        if not done then tx:QuotaAdd(uid,quota,1,1) end
        tx:ScoreSet(uid,key,{batch=channel,owner=token,sent=sent,saved=done,title=letter.title,body=letter.body})
        tx:Commit(events("commit",function()
            readReceipt(function(v)
                if not v or v.owner~=token or v.saved~=done then finish("error");return end
                finish(done and "saved" or "permit",sent)
            end)
        end))
    end
    local function inbox(afterSend)
        serverCloud.message:Get(uid,channel,false,events("inbox",function(list)
            assert(type(list)=="table")
            local sent
            for _,row in ipairs(list) do
                local v=assert(decode(row.value))
                local at=assert(math.tointeger(v.sent))
                assert(v.batch==channel and at>0 and v.item==Payload.item and v.count==Payload.count
                    and Payload.textOK(v.title,v.body))
                -- 同一批次始终只映射到一个邮箱编号，重复消息不能生成第二封可领信。
                if not sent or at<sent then sent,letter=at,v end
            end
            if sent then
                st.pilotSent=true
                if os.time()>=sent+lifetime then finish("expired");return end
                if op=="claim" then commit(sent,false) else finish("delivered",sent) end
            elseif op=="send" and not afterSend and not st.pilotSent then
                st.pilotSent=true
                serverCloud.message:Send(uid,channel,uid,{batch=channel,sent=os.time(),item=Payload.item,count=Payload.count,
                    title=draft.title,body=draft.body},
                    events("delivery",function(code)
                        if code and code~=0 then st.pilotSent=nil;finish("error");return end
                        inbox(true)
                    end))
            elseif st.pilotSent then finish("checking")
            else finish("empty") end
        end))
    end
    local ok=pcall(readReceipt,function(v)
        if not v then
            if op=="ack" then finish("error") else inbox(false) end
        elseif v.saved==true then finish("saved",v.sent)
        elseif op=="sync" or op=="send" then finish("reserved",v.sent)
        elseif v.owner~=token then finish("locked")
        elseif op=="ack" then commit(v.sent,true)
        else finish("permit",v.sent) end
    end)
    if not ok then finish("error") end
end

local function handle(data)
    local conn=data["Connection"]:GetPtr("Connection")
    local entry=sessions.FromConnection(conn)
    if not entry or entry.connection~=conn or entry.awaitingReady or not M.allowed(entry) then return end
    local op=data["Action"]:GetString()
    local seq=data["No"]:GetInt()
    if seq<1 then return end
    local token,draft
    if op=="claim" or op=="ack" then
        token=data["Attempt"]:GetString()
        if #token~=32 or not token:match("^%x+$") then return end
    elseif op=="send" then
        draft={to=data["To"]:GetString(),title=data["Title"]:GetString(),body=data["Body"]:GetString(),
            item=data["Item"]:GetInt(),count=data["Count"]:GetInt()}
    elseif op~="sync" then return end
    run(entry,seq,op,token,draft)
end
function HandleFengShenPilot(_,data)
    if not pcall(handle,data) then print("[mail-pilot] invalid request") end
end
function M.start()
    network:RegisterRemoteEvent("FengShenPilot")
    SubscribeToEvent("FengShenPilot","HandleFengShenPilot")
end
return M
