-- 东八区日榜。云变量只支持 32 位读回，超过八位后按十进制数量级和前八位排序。
local M={}
local proofs=setmetatable({},{__mode="k"})
local function key(day) return "invasion_d"..day end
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
function M.upload(v)
    if v.p.best<=0 or not online() then return end
    pcall(function()clientCloud:SetInt(key(v.date),M.score(v.p.best),{})end)
end
function M.list(v,done)
    local k=key(v.date)
    query(function(events)clientCloud:GetRankList(k,0,50,events)end,function(items)
        if not items then done(nil);return end
        local rows,ids={},{}
        for i,item in ipairs(items) do
            local id=item.userId or item.player
            local score=item.iscore and tonumber(item.iscore[k])
            if not id or not score or score<1 or score>M.score(math.maxinteger) then done(nil);return end
            rows[i]={userId=id,self=id==clientCloud.userId,layer=damage(score)}
            ids[i]=id
        end
        if not GetUserNickname or #ids==0 then done(rows);return end
        local ok=pcall(GetUserNickname,{userIds=ids,onSuccess=function(names)
            local found={}
            for _,item in ipairs(names or {}) do found[item.userId]=item.nickname end
            for _,row in ipairs(rows) do row.name=found[row.userId] end
            done(rows)
        end,onError=function()done(rows)end})
        if not ok then done(rows) end
    end)
end
function M.claim(v,done)
    local day,boss=v.date-1,v.p.previous
    local user=online()
    query(function(events)clientCloud:GetUserRank(user,key(day),events)end,function(rank,score)
        rank=math.tointeger(rank)
        if not rank or rank<1 or rank>9999 or not score or score<=0 or user~=online() then
            done(nil,rank and rank>9999 and "昨日未进入奖励名次" or "未取得昨日有效名次")
            return
        end
        local req=require("hero_invasion").request(v,"rank")
        proofs[req]={rank=rank,date=day,boss=boss,user=user}
        done(req)
    end)
end
function M.verified(req,day,boss)
    local p=assert(proofs[req],"未核实名次")
    assert(p.date==day and p.boss==boss and p.user==online(),"领奖信息已过期")
    return p.rank
end
return M
