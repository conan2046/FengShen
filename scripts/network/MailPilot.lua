-- 发信只能由管理员会话发起。同步、签收只使用当前连接认证的 UID。
local sessions=require("urhox-libs.Network.PlayerSessions").Server
local P=require("hero_mail_payload")
local M={}
local admin=1812170124
local channel,legacy="fs_mail03","fs_pilot_receipt01"
local lifetime=P.days*86400
local function decode(v)
    if type(v)=="table" then return v end
    if type(v)=="string" then
        local ok,t=pcall(cjson.decode,v)
        if ok and type(t)=="table" then return t end
    end
end
function M.allowed(entry) return entry.userId==admin end
local function receipt(id) return "r3_"..id end

-- 一份邮件在投递重试及多个会话中始终使用同一编号。重试只能取回原件。
local function collect(rows,uid)
    local index={}
    for _,row in ipairs(rows) do
        local v=decode(row.value)
        if v and P.validId(v.id) and v.to==tostring(uid) and v.from==tostring(admin)
            and P.unpack(v.items) and P.textOK(v.title,v.body) and math.tointeger(v.sent) then
            v.sent=math.tointeger(v.sent)
            if not index[v.id] or index[v.id].sent>v.sent then index[v.id]=v end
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
    if op=="send" then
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

    local function post(target,after)
        serverCloud.message:Get(target,channel,false,events("delivery lookup",function(rows)
            local old=collect(rows,target)[draft.id]
            if old then
                if old.items~=draft.items or old.title~=draft.title or old.body~=draft.body then
                    finish("denied")
                else finish("delivered",{Id=draft.id}) end
            elseif after then finish("checking")
            else
                draft.sent,draft.from=os.time(),tostring(uid)
                serverCloud.message:Send(uid,channel,target,draft,events("delivery",function(code)
                    if code and code~=0 then finish("error");return end
                    post(target,true)
                end))
            end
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
            local writes={}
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
                if not done then tx:QuotaAdd(uid,"q3_"..id,1,1) end
                tx:ScoreSet(uid,receipt(id),{id=id,owner=token,saved=done})
            end
            tx:Commit(events("commit",function()
                receipts(ids,false,function(check)
                    for _,id in ipairs(ids) do
                        local r=check[id]
                        if not r or r.saved~=done or (not done and r.owner~=token) then finish("error");return end
                    end
                    finish(result)
                end)
            end))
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
        receipts(wanted,uid==admin,function(found,old)
            local names,saved,reserved={},{},{}
            -- 已收未领优先展示；服务端仍保留其余信件。分封发送正文，轮询只带状态。
            local function include(id,v,s)
                names[#names+1]=id
                if s then
                    local out=s.saved and saved or reserved
                    out[#out+1]=id
                end
                if not known[id] then
                    send("letter",{Id=id,Title=v.title,Body=v.body,Items=v.items,Sent=tostring(v.sent)})
                end
            end
            for _,claimed in ipairs({false,true}) do
                for _,id in ipairs(wanted) do
                    local r=found[id]
                    if (r~=nil and r.saved)==claimed and #names<100 then include(id,index[id],r) end
                end
            end
            -- 保留上一轮已经到账的测试信，绝不为它签发新凭证。
            if old and old.saved and old.batch=="fs_pilot_mail01" and P.textOK(old.title,old.body)
                and math.tointeger(old.sent) and nowSec<old.sent+lifetime and #names<100 then
                old.items="103=1"
                include("pilotStone01",old,old)
            end
            finish("inbox",{Ids=table.concat(names,","),Saved=table.concat(saved,","),Reserved=table.concat(reserved,",")})
        end)
    end

    local ok=pcall(function()
        if op=="send" then post(assert(math.tointeger(draft.to)),false);return end
        serverCloud.message:Get(uid,channel,false,events("inbox",function(rows)
            local index=collect(rows,uid)
            if op=="sync" then sync(index) else settle(index) end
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
    if op=="send" then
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
