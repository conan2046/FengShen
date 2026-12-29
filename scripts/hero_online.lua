-- 领取位按固定档序保存。跨日只结转已经达标的未领奖励，不结转时间。
local tiers=require("hero_online_config")
local M={tiers=tiers}
local maxMs=86400000
local function bit(i) return 1<<(i-1) end
local function number(n) return tonumber(n) or 0 end
local function empty() return {ms=0,claimed=0,carry={}} end

function M.view(a)
    local o=a and a.online or empty()
    local ms=number(o.ms)
    local past=next(o.carry)~=nil
    local v={ms=ms,past=past,red=past,rows={}}
    for i,t in ipairs(tiers) do
        local got=number(o.claimed)&bit(i)~=0
        local target=t.minutes*60000
        local ready=not got and ms>=target
        v.rows[i]={got=got,ready=ready}
        if ready then v.red=true end
        if ms<target and not v.nextMs then v.nextMs=target end
    end
    return v
end

local function valid(n,limit)
    return type(n)=="number" and math.tointeger(n) and n>=0 and n<=limit
end
function M.validate(a)
    local o=a.online
    if not o then return end -- 旧档从首次前台计时开始
    assert(valid(o.ms,maxMs) and valid(o.claimed,bit(#tiers+1)-1) and type(o.carry)=="table","在线记录无效")
    for i,t in ipairs(tiers) do
        assert(o.claimed&bit(i)==0 or o.ms>=t.minutes*60000,"未达标的在线领奖记录")
    end
    for k,n in pairs(o.carry) do
        local i=tonumber(k)
        assert(tiers[i] and tostring(i)==k and valid(n,a.last-a.start) and n>0,"在线补领记录无效")
    end
end

function M.clock(a,today,delta)
    local o=a.online or empty()
    local old,now=0,0
    if delta then
        assert(delta.from==a.last and valid(delta.old,maxMs) and valid(delta.now,maxMs),"在线时间无效")
        old,now=delta.old,delta.now
    end
    if today>a.last then
        o.ms=math.min(maxMs,o.ms+old)
        for i,t in ipairs(tiers) do
            if o.ms>=t.minutes*60000 and o.claimed&bit(i)==0 then
                local k=tostring(i)
                o.carry[k]=(o.carry[k] or 0)+1
            end
        end
        o.ms,o.claimed=0,0
    end
    o.ms=math.min(maxMs,o.ms+now)
    a.online=o
end

function M.claim(a,req)
    local o=a.online
    local v=M.view(a)
    if req.kind=="onlineClaim" then
        local i=req.index
        assert(v.rows[i] and v.rows[i].ready,"在线奖励未达标或已领取")
        o.claimed=o.claimed|bit(i)
        return tiers[i].grants
    end
    assert(v.past,"没有待补领的在线奖励")
    local grants,index={},{}
    for i,t in ipairs(tiers) do
        local n=o.carry[tostring(i)]
        if n then
            for _,g in ipairs(t.grants) do
                local item=index[g.itemId]
                if not item then
                    item={itemId=g.itemId,count=0}
                    grants[#grants+1],index[g.itemId]=item,item
                end
                item.count=item.count+g.count*n
            end
        end
    end
    o.carry={}
    return grants
end
return M
