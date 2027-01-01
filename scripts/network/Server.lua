-- 当前入口只注册 MailPilot 和会话握手。下方旧版无价值回执保留供协议回归。
local sessions=require("urhox-libs.Network.PlayerSessions").Server
local incoming,outgoing="FengShenReceiptRequest","FengShenReceiptResult"
local channel="fs_delivery_v1"

local function reply(entry,action,status)
    local conn=entry.connection
    if not conn or entry.awaitingReady or sessions.FromConnection(conn)~=entry then return end
    local data=VariantMap()
    data["Action"]=Variant(action)
    data["Status"]=Variant(status)
    data["Receipt"]=Variant(entry.state.token or "")
    conn:SendRemoteEvent(outgoing,true,data)
end

local function decode(value)
    if type(value)=="string" then
        local ok,t=pcall(cjson.decode,value)
        if ok then return t end
    elseif type(value)=="table" then return value end
end

-- 单会话串行。写入结果未知时只报告所在步骤，超时不盲重发。
local function handle(entry,action)
    local st,uid=entry.state,entry.userId
    if st.pending then
        reply(entry,action,(time.elapsedTime-st.since>15 and "unknown_" or "busy_")..st.pending)
        return
    end
    if not serverCloud then reply(entry,action,"unavailable"); return end
    if st.phase=="failed" or st.phase=="closed" then reply(entry,action,st.phase); return end

    local function finish(phase,status)
        st.phase,st.pending=phase,nil
        reply(entry,action,status or phase)
    end
    local function fail(stage,code)
        print("[receipt] "..stage.." failed: "..tostring(code))
        finish("failed","failed_"..stage)
    end
    local function events(stage,callback)
        st.pending,st.since=stage,time.elapsedTime
        local function active()
            return sessions.Get(uid)==entry and st.pending==stage
        end
        return {
            ok=function(...)
                if not active() then return end
                local ok=pcall(callback,...)
                if not ok then fail(stage,"callback") end
            end,
            error=function(code) if active() then fail(stage,code) end end,
        }
    end
    local function find(read,stage,nextStep)
        serverCloud.message:Get(uid,channel,read,events(stage,function(rows)
            if type(rows)~="table" then fail(stage,"invalid_list"); return end
            for _,row in ipairs(rows) do
                local value=decode(row.value)
                if type(value)=="table" and value.receipt==st.token and value.kind=="delivery"
                    and (not st.id or st.id==row.message_id) then
                    nextStep(assert(row.message_id))
                    return
                end
            end
            nextStep(nil)
        end))
    end
    local function readBack(repeated)
        serverCloud:Get(uid,st.key,events("lookup",function(values)
            local saved=values and decode(values[st.key])
            if type(saved)~="table" or saved.receipt~=st.token then fail("lookup","missing"); return end
            finish("confirmed",repeated and "already_confirmed" or "confirmed")
        end))
    end
    if st.phase=="new" then
        -- 重登时先从本人的消息列表重建索引，再查原签收键。不能以空会话代替空收件箱。
        ---@type table|nil
        local found
        local function resume(phase)
            st.pending,st.phase=nil,phase
            handle(entry,action)
        end
        local function scan(read)
            local stage=read and "restore_read" or "restore_unread"
            serverCloud.message:Get(uid,channel,read,events(stage,function(rows)
                if type(rows)~="table" then fail(stage,"invalid_list");return end
                for _,row in ipairs(rows) do
                    local v=decode(row.value)
                    if type(v)=="table" and v.kind=="delivery" and type(v.receipt)=="string" and v.receipt:match("^%d+%-%d+$") then
                        if found and found.id~=row.message_id then fail(stage,"multiple_receipts");return end
                        found={id=assert(row.message_id),token=v.receipt,read=read}
                    end
                end
                if not read then scan(true);return end
                if not found then resume("empty");return end
                st.id,st.token,st.key=found.id,found.token,"fs_receipt_"..tostring(found.id)
                if not found.read then resume("unread");return end
                serverCloud:Get(uid,st.key,events("restore_receipt",function(values)
                    if type(values)~="table" then fail("restore_receipt","invalid");return end
                    if values[st.key]==nil then resume("read");return end
                    local saved=decode(values[st.key])
                    if type(saved)~="table" or saved.receipt~=st.token then fail("restore_receipt","mismatch");return end
                    resume("confirmed")
                end))
            end))
        end
        scan(false)
    elseif action=="status" then
        reply(entry,action,st.phase)
    elseif action=="issue" and st.phase=="empty" then
        st.token=tostring(os.time()).."-"..tostring(math.random(1,2147483647))
        serverCloud.message:Send(uid,channel,uid,{kind="delivery",receipt=st.token},events("send",function(code)
            if code~=nil and code~=0 then fail("send",code); return end
            find(false,"inbox",function(id)
                if not id then fail("inbox","missing"); return end
                st.id,st.key=id,"fs_receipt_"..tostring(id)
                finish("unread")
            end)
        end))
    elseif action=="read" and st.phase=="unread" then
        serverCloud.message:MarkRead(st.id,events("mark",function()
            find(true,"readback",function(id)
                if not id then fail("readback","missing"); return end
                finish("read")
            end)
        end))
    elseif action=="confirm" and st.phase=="read" then
        local commit=serverCloud:BatchCommit("mail receipt")
        commit:ScoreSet(uid,st.key,{receipt=st.token})
        commit:Commit(events("commit",function() readBack(false) end))
    elseif action=="confirm" and st.phase=="confirmed" then
        readBack(true)
    elseif action=="close" and st.phase=="confirmed" then
        -- 仅清理无价值的传输回执。实际资产凭证不能跟随邮件删除。
        serverCloud.message:Delete(st.id,events("remove",function()
            find(true,"check_read",function(id)
                if id then fail("check_read","present"); return end
                find(false,"check_unread",function(other)
                    if other then fail("check_unread","present"); return end
                    serverCloud:Delete(uid,st.key,events("release",function()
                        serverCloud:Get(uid,st.key,events("check_release",function(values)
                            if values and values[st.key]~=nil then fail("check_release","present"); return end
                            finish("closed")
                        end))
                    end))
                end)
            end)
        end))
    else
        reply(entry,action,st.phase)
    end
end

local actions={issue=true,read=true,confirm=true,close=true,status=true}
function HandleFengShenReceipt(_,data)
    local conn=data["Connection"]:GetPtr("Connection")
    local entry=sessions.FromConnection(conn)
    if not entry or entry.userId<=0 or entry.awaitingReady then return end
    local action=data["Action"] and data["Action"]:GetString()
    if not action or not actions[action] then return end
    local st=entry.state
    if st.requests>=32 then return end
    st.requests=st.requests+1
    if not pcall(handle,entry,action) then
        local stage=st.pending or "request"
        st.phase,st.pending="failed",nil
        reply(entry,action,"failed_"..stage)
    end
end

function Start()
    if not IsServerMode() then return end
    local pilot=require("network.MailPilot")
    pilot.start()
    require("network.CouponBook").start()
    sessions.Setup({
        scene=Scene(),
        onCreatePlayer=function() return {phase="new",requests=0} end,
        onBuildSnapshot=function(entry,_,snapshot)
            snapshot["MailProtocol"]=Variant(require("hero_mail_payload").protocol)
            snapshot["MailPilot"]=Variant(pilot.allowed(entry))
            snapshot["CouponProtocol"]=Variant(1)
        end,
    })
    -- 旧版无价值回执保留源码，不在本轮开放投递与清理事件。
end

function Stop()
    sessions.Shutdown()
end
