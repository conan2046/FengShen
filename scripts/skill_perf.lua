-- 限量命中帧诊断：只读计时与缓存状态，不改变结算、存档内容或表现参数。
-- 额度放宽到覆盖整局测试：额度用尽后 Begin 返回 nil、几乎零开销，慢帧（≥50ms）自动打印分解。
local M={enabled=true,remaining=800}
local window=0
local bins={}
local counts={}
local marked=false
local lastSkill,snapshot,beforeCache
local wrapped=setmetatable({},{__mode='k'})
local function now()
    return time and time:GetElapsedTime()*1000 or os.clock()*1000
end
local function readSnapshot(skill)
    if not snapshot then return '' end
    local ok,result=pcall(snapshot,skill)
    return ok and tostring(result) or 'unavailable'
end
function M.Begin()
    if not M.enabled or M.remaining<=0 or window<=0 then return end
    return now()
end
function M.Finish(label,started,...)
    if started then
        bins[label]=(bins[label] or 0)+math.max(0,now()-started)
        counts[label]=(counts[label] or 0)+1
    end
    return ...
end
function M.Mark(skill)
    if not M.enabled or M.remaining<=0 then return end
    lastSkill=skill
    window=6
    marked=true
    beforeCache=readSnapshot(skill)
end
function M.Wrap(object,key,label,before)
    local original=object and object[key]
    if type(original)~='function' then return end
    local keys=wrapped[object]
    if not keys then keys={};wrapped[object]=keys end
    if keys[key] then return end
    keys[key]=true
    object[key]=function(...)
        if not M.enabled or M.remaining<=0 then return original(...) end
        if before then before(...) end
        local started=M.Begin()
        return M.Finish(label,started,original(...))
    end
end
function M.Install(battle,getSnapshot)
    snapshot=getSnapshot
    M.Wrap(battle,'doCastEffects','resolve',function(_,_,skill)M.Mark(skill)end)
    M.Wrap(battle.events,'onUnitCastStart','cast_start',function()
        M.Mark(battle.pendingCast and battle.pendingCast.sk)
    end)
    M.Wrap(battle.events,'onMonsterHurt','hurt')
    M.Wrap(battle.events,'onSkillImpact','effect')
    M.Wrap(battle.events,'onKill','kill')
end
function M.Frame(dt)
    if not M.enabled or M.remaining<=0 then return end
    if window<=0 then return end
    if window>0 then
        local frameMs=math.max(0,dt or 0)*1000
        local slow=frameMs>=50
        for _,ms in pairs(bins) do if ms>=8 then slow=true end end
        if marked or slow then
            local fields={}
            for _,label in ipairs({'cast_start','resolve','hurt','effect','kill','save','attr','top','white'}) do
                if bins[label] then fields[#fields+1]=string.format('%s=%.1f/%d',label,bins[label],counts[label]) end
            end
            local after=readSnapshot(lastSkill)
            print(string.format('[skill-perf] skill=%s frame=%.1fms %s before={%s} after={%s}',
                tostring(lastSkill and lastSkill.id or '?'),frameMs,table.concat(fields,' '),beforeCache or '',after))
            M.remaining=M.remaining-1
        end
        window=window-1
    end
    for k in pairs(bins) do bins[k]=nil end
    for k in pairs(counts) do counts[k]=nil end
    marked=false
end
return M
