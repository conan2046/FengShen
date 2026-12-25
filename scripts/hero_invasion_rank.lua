-- 常驻历史榜。云排序键保留前八位，另存十进制原值，避免单精度和 JSON 舍入。
local M={}
local key,exact="invasion_best","invasion_damage"
local syncing={}
local function online()
    return not require("gamedata").previewProfile and clientCloud and clientCloud.userId
end
function M.score(n)
    local shift=0
    while n>=100000000 do n=n//10;shift=shift+1 end
    return shift*100000000+n
end
local function damage(score)
    local n=score%100000000
    for _=1,score//100000000 do n=n*10 end
    return n
end
local function query(call,done)
    local sent=false
    local function finish(...)
        if sent then return end
        sent=true
        done(...)
    end
    local function fail() finish(nil) end
    if not online() then fail();return end
    local ok=pcall(call,{ok=finish,error=fail,timeout=fail})
    if not ok then fail() end
end

function M.best(v)
    local best=0
    for _,n in pairs(v.p.records) do best=math.max(best,n) end
    return best
end

local function unpackScore(score,value)
    score=math.tointeger(score)
    if not score or score<1 or score>M.score(math.maxinteger) then return end
    local full=type(value)=="string" and math.tointeger(value)
    if full and full>0 and M.score(full)==score then return full end
    return damage(score)
end

-- 对同一玩家串行比较后写入。切号或读榜失败不允许旧存档回写更低的成绩。
function M.upload(v,done)
    local user,n=online(),M.best(v)
    if not user or n<=0 then if done then done() end;return end
    local q=syncing[user]
    if q then
        q.best=math.max(n,q.best)
        if done then q.callbacks[#q.callbacks+1]=done end
        return
    end
    q={best=n,callbacks=done and {done} or {}}
    syncing[user]=q
    local function finish()
        syncing[user]=nil
        for _,fn in ipairs(q.callbacks) do fn() end
    end
    local function write()
        if user~=online() then finish();return end
        local value=q.best
        query(function(events)
            clientCloud:BatchSet():SetInt(key,M.score(value)):Set(exact,tostring(value)):Save("天魔入侵历史最高",events)
        end,function()
            if q.best>value then write() else finish() end
        end)
    end
    query(function(events)clientCloud:BatchGet():Key(key):Key(exact):Fetch(events)end,function(values,scores)
        if user~=online() or type(scores)~="table" then finish();return end
        local old=scores[key] or 0
        local best=old==0 and 0 or unpackScore(old,values and values[exact])
        if not best or best>=q.best then finish() else write() end
    end)
end

function M.list(v,done)
    local user=online()
    local function load()
        if not user or user~=online() then done(nil);return end
        query(function(events)clientCloud:GetRankList(key,0,50,events,exact)end,function(items)
            if user~=online() or type(items)~="table" then done(nil);return end
            local rows,ids={},{}
            for i,item in ipairs(items) do
                local id=item.userId or item.player
                local value=unpackScore(item.iscore and item.iscore[key],item.score and item.score[exact])
                if not id or not value then done(nil);return end
                rows[i]={userId=id,self=id==user,layer=value}
                ids[i]=id
            end
            if not GetUserNickname or #ids==0 then done(rows);return end
            local ok=pcall(GetUserNickname,{userIds=ids,onSuccess=function(names)
                local found={}
                for _,item in ipairs(names or {}) do found[item.userId]=item.nickname end
                for _,row in ipairs(rows) do row.name=found[row.userId] end
                done(user==online() and rows or nil)
            end,onError=function()done(user==online() and rows or nil)end})
            if not ok then done(rows) end
        end)
    end
    M.upload(v,load)
end
return M
