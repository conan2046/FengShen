-- 发信只能由管理员会话发起。同步、签收只使用当前连接认证的 UID。
local sessions=require("urhox-libs.Network.PlayerSessions").Server
local P=require("hero_mail_payload")
local M={}
-- 发奖权限只认服务端认证身份。旧版自投凭证仅属于最初的工作台账号。
local legacyOwner=1812170124
local senders={[tostring(legacyOwner)]=true,["1931295205"]=true}
local channel,legacy,readyKey="fs_inbox04","fs_pilot_receipt01","fs_box_format04"
local lifetime=P.days*86400
-- 已收到发送成功回调但读回未确认的原单，无论来自哪个版本都不得再发。
local disputed="m6b36faf06929a1657f67673b"
local function decode(v)
    if type(v)=="table" then return v end
    if type(v)=="string" then
        local ok,t=pcall(cjson.decode,v)
        if ok and type(t)=="table" then return t end
    end
end
function M.allowed(entry)
    return type(entry.userId)=="number" and senders[tostring(entry.userId)]==true
end
local function receipt(id) return "r3_"..id end

local function rejectReason(v,uid)
    if not v then return "decode" end
    if not P.validId(v.id) then return "id" end
    if v.to~=tostring(uid) then return "recipient_"..type(v.to) end
    if not senders[v.from] then return "sender_"..type(v.from) end
    if not P.unpack(v.items) then return "items_"..type(v.items) end
    if not P.textOK(v.title,v.body) then return "text" end
    if not math.tointeger(v.sent) then return "sent_"..type(v.sent) end
end

local function bodyKey(id) return "b4_"..id end
local function opened(raw)
    local value=decode(raw)
    return value and value.format=="inbox04" or false
end

-- 正文及附件按收件人和单号独立保存。列表只追加索引，不读改写整份信箱。
local function headers(rows,who)
    local index={}
    for _,row in ipairs(rows) do
        local v=decode(row.value)
        if v and P.validId(v.id) and v.id~=disputed and v.to==tostring(who) and math.tointeger(v.sent) then
            v.sent=math.tointeger(v.sent)
            index[v.id]=v
        end
    end
    return index
end

local function run(entry,seq,op,token,draft,ids)
    local uid,conn,st=entry.userId,entry.connection,entry.state
    local function active()
        return sessions.Get(uid)==entry and entry.connection==conn and not entry.awaitingReady
            and sessions.FromConnection(conn)==entry
    end
    local function send(status,fields)
        if not active() then return end
        local r=VariantMap()
        r["No"]=Variant(seq)
        r["Status"]=Variant(status)
        r["Clock"]=Variant(tostring(os.time()))
        for k,v in pairs(fields or {}) do r[k]=Variant(v) end
        conn:SendRemoteEvent("FengShenPilotResult",true,r)
        if op~="sync" or status=="error" then
            print("[mail-pilot] "..op.." "..status.." "..(draft and P.validId(draft.id) and draft.id or table.concat(ids or {},",")))
        end
    end
    if not serverCloud then send("error");return end
    if op=="send" or op=="check" then
        if not M.allowed(entry) or P.audience(draft.to)~="one" or not P.validId(draft.id)
            or not P.unpack(draft.items) or not P.textOK(draft.title,draft.body) then
            send("denied");return
        end
    elseif not ids or (op~="sync" and #ids==0) then send("denied");return end
    local now=time.elapsedTime
    if st.pilot and st.pilot.conn==conn and now-st.pilot.time<12 then send("busy");return end
    if st.lastPilot and st.lastOp==op and now-st.lastPilot<0.2 then send("busy");return end
    st.lastPilot,st.lastOp=now,op
    local job={conn=conn,time=now}
    st.pilot=job
    local function finish(status,fields)
        if st.pilot~=job then return end
        st.pilot=nil
        send(status,fields)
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

    -- 版本标记仅表示该账号已在此数据空间打开过新版，不代表当前在线或已读。
    local function registerMailbox()
        if st.registered or (st.registerAfter and time.elapsedTime<st.registerAfter) then return end
        st.registerAfter=time.elapsedTime+60
        local function failed() print("[mail-pilot] mailbox registration pending") end
        serverCloud:Get(uid,readyKey,{ok=function(rows)
            if not active() then return end
            if opened(rows[readyKey]) then st.registered=true;return end
            if rows[readyKey]~=nil then failed();return end
            local tx=serverCloud:BatchCommit("open mailbox")
            tx:ScoreSet(uid,readyKey,{format="inbox04"})
            tx:Commit({ok=function() st.registered=true end,error=failed})
        end,error=failed})
    end

    local function post(target,after)
        local id=draft.id
        if id==disputed then finish("denied");return end
        local key=bodyKey(id)
        local q=serverCloud:BatchGet(target)
        q:Key(key)
        q:Key(readyKey)
        q:Fetch(events("lookup delivery",function(scores)
            local old=decode(scores[key])
            if scores[key]~=nil then
                if not old or old.id~=id or old.from~=tostring(uid) or rejectReason(old,target) or old.items~=draft.items
                    or old.title~=draft.title or old.body~=draft.body then
                    finish("denied");return
                end
                serverCloud.list:Get(target,channel,events("verify index",function(rows)
                    local indexed=headers(rows,target)[id]
                    if not indexed or indexed.sent~=math.tointeger(old.sent) then finish("checking");return end
                    local ready=opened(scores[readyKey])
                    print("[mail-pilot] stored "..id.." mailboxSeen="..tostring(ready))
                    finish("delivered",{Id=id,MailboxSeen=ready})
                end))
            elseif after or op=="check" then
                finish("checking")
            else
                draft.sent,draft.from=os.time(),tostring(uid)
                local tx=serverCloud:BatchCommit("deliver mail")
                -- 与签收配额分离。重复提交同一单号无法插入第二条索引或覆盖附件。
                tx:QuotaAdd(target,"s4_"..id,1,1)
                tx:ScoreSet(target,key,draft)
                tx:ListAdd(target,channel,{id=id,to=draft.to,sent=draft.sent})
                tx:Commit(events("store delivery",function() post(target,true) end))
            end
        end))
    end

    -- 轮询仅下发新正文。领取时即使客户端已有缓存也重新核对服务端原件。
    local function bodies(index,wanted,nextStep)
        if #wanted==0 then nextStep();return end
        local q=serverCloud:BatchGet(uid)
        for _,id in ipairs(wanted) do
            if not index[id] then finish("expired");return end
            q:Key(bodyKey(id))
        end
        q:Fetch(events("read letters",function(scores)
            for _,id in ipairs(wanted) do
                local v=decode(scores[bodyKey(id)])
                local reason=rejectReason(v,uid)
                if reason or v.id~=id or math.tointeger(v.sent)~=index[id].sent then
                    print("[mail-pilot] invalid letter "..id.." "..(reason or "index"))
                    finish("error");return
                end
                index[id]=v
            end
            nextStep()
        end))
    end

    local function receipts(wanted,old,nextStep)
        if #wanted==0 and not old then nextStep({});return end
        local ev=events("receipts",function(scores)
            assert(type(scores)=="table")
            local found={}
            for _,id in ipairs(wanted) do
                local raw=scores[receipt(id)]
                if raw~=nil then
                    local r=assert(decode(raw))
                    assert(r.id==id and type(r.owner)=="string" and type(r.saved)=="boolean")
                    found[id]=r
                end
            end
            nextStep(found,old and decode(scores[legacy]) or nil)
        end)
        if #wanted==0 then serverCloud:Get(uid,legacy,ev)
        elseif #wanted==1 and not old then serverCloud:Get(uid,receipt(wanted[1]),ev)
        else
            local query=serverCloud:BatchGet(uid)
            if old then query:Key(legacy) end
            for _,id in ipairs(wanted) do query:Key(receipt(id)) end
            query:Fetch(ev)
        end
    end

    -- 每封邮件只占用自己的配额。批量领取时，所有新额度与凭证同事务写入。
    local function settle(index)
        local done=op=="ack"
        for _,id in ipairs(ids) do
            if not index[id] or (not done and os.time()>=index[id].sent+lifetime) then
                finish("expired");return
            end
        end
        receipts(ids,false,function(found)
            local writes,credits={},{}
            for _,id in ipairs(ids) do
                local r=found[id]
                if r and r.saved then
                    if not done then finish("saved");return end
                elseif r and r.owner~=token then finish("locked");return
                elseif done and not r then finish("denied");return
                elseif done or not r then writes[#writes+1]=id end
            end
            local result=done and "saved" or "permit"
            if #writes==0 then finish(result);return end
            local tx=serverCloud:BatchCommit(done and "mail saved" or "mail reserve")
            for _,id in ipairs(writes) do
                if not done then
                    tx:QuotaAdd(uid,"q3_"..id,1,1)
                    local grants=assert(P.unpack(index[id].items))
                    for _,g in ipairs(grants) do
                        if g.itemId==require("hero_coupon_rules").id then
                            credits[#credits+1]={id=id,amount=g.count}
                        end
                    end
                end
                tx:ScoreSet(uid,receipt(id),{id=id,owner=token,saved=done})
            end
            local committed=events("commit",function()
                receipts(ids,false,function(check)
                    for _,id in ipairs(ids) do
                        local r=check[id]
                        if not r or r.saved~=done or (not done and r.owner~=token) then finish("error");return end
                    end
                    finish(result)
                end)
            end)
            require("network.CouponBook").mail(tx,uid,credits,function() tx:Commit(committed) end,committed.error)
        end)
    end

    local function sync(index)
        local known,wanted={},{}
        for _,id in ipairs(ids) do known[id]=true end
        local nowSec=os.time()
        for id,v in pairs(index) do
            if nowSec>=v.sent and nowSec<v.sent+lifetime then wanted[#wanted+1]=id end
        end
        table.sort(wanted,function(a,b)
            if index[a].sent==index[b].sent then return a<b end
            return index[a].sent>index[b].sent
        end)
        receipts(wanted,uid==legacyOwner,function(found,old)
            local names,saved,reserved,missing={},{},{},{}
            for _,claimed in ipairs({false,true}) do
                for _,id in ipairs(wanted) do
                    local r=found[id]
                    if (r~=nil and r.saved)==claimed and #names<100 then
                        names[#names+1]=id
                        if r then
                            local out=r.saved and saved or reserved
                            out[#out+1]=id
                        end
                        if not known[id] then missing[#missing+1]=id end
                    end
                end
            end
            bodies(index,missing,function()
                if not st.mailLogged then
                    print("[mail-pilot] mailbox loaded count="..#names.." prior="..tostring(old and old.saved or false))
                    st.mailLogged=true
                end
                for _,id in ipairs(missing) do
                    local v=index[id]
                    send("letter",{Id=id,Title=v.title,Body=v.body,Items=v.items,Sent=tostring(v.sent)})
                end
                -- 原自投已经签收，保留展示且绝不签发新凭证。
                if old and old.saved and old.batch=="fs_pilot_mail01" and P.textOK(old.title,old.body)
                    and math.tointeger(old.sent) and nowSec<old.sent+lifetime and #names<100 then
                    names[#names+1]="pilotStone01"
                    saved[#saved+1]="pilotStone01"
                    send("letter",{Id="pilotStone01",Title=old.title,Body=old.body,Items="103=1",Sent=tostring(old.sent)})
                end
                finish("inbox",{Ids=table.concat(names,","),Saved=table.concat(saved,","),Reserved=table.concat(reserved,",")})
            end)
        end)
    end

    local ok=pcall(function()
        if op=="send" or op=="check" then post(assert(math.tointeger(draft.to)),false);return end
        serverCloud.list:Get(uid,channel,events("inbox",function(rows)
            local index=headers(rows,uid)
            if op=="sync" then
                pcall(registerMailbox)
                sync(index)
            else
                bodies(index,ids,function() settle(index) end)
            end
        end))
    end)
    if not ok then finish("error") end
end

local function handle(data)
    local conn=data["Connection"]:GetPtr("Connection")
    local entry=sessions.FromConnection(conn)
    if not entry or entry.connection~=conn or entry.awaitingReady then return end
    local op=data["Action"]:GetString()
    local seq=data["No"]:GetInt()
    if seq<1 then return end
    local token,draft,ids
    if op=="send" or op=="check" then
        draft={id=data["Id"]:GetString(),to=data["To"]:GetString(),title=data["Title"]:GetString(),
            body=data["Body"]:GetString(),items=data["Items"]:GetString()}
    elseif op=="claim" or op=="ack" or op=="sync" then
        ids=P.ids(data["Ids"]:GetString())
        if op~="sync" then
            token=data["Attempt"]:GetString()
            if #token~=32 or not token:match("^%x+$") then return end
        end
    else return end
    run(entry,seq,op,token,draft,ids)
end
function HandleFengShenPilot(_,data)
    if not pcall(handle,data) then print("[mail-pilot] invalid request") end
end
function M.start()
    network:RegisterRemoteEvent("FengShenPilot")
    SubscribeToEvent("FengShenPilot","HandleFengShenPilot")
end
return M
