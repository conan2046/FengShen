-- 自动挑战只保存设置和有效期。执行中的预算属于本次会话，离开后不自行续跑。
local cfg=require("hero_rift_config")
local rule=cfg.season[1]
local R=require("hero_resources")
local M={}
function M.remaining(r,now)
    return math.max(0,((r.autoUntil or 0)-now+999)//1000)
end
function M.door(v,road)
    local l,r=v.left,v.right
    if l.kind==12 then return l.id end
    if r.kind==12 then return r.id end
    if road==1 and r.stars>l.stars or road==2 and r.stars<l.stars then return r.id end
    return l.id
end
local function offers(v)
    local rows={}
    for _,g in pairs(cfg.gifts) do
        if g.season==(v.normal and 0 or 1) then rows[#rows+1]=g end
    end
    table.sort(rows,function(a,b)return a.level<b.level or a.level==b.level and a.id<b.id end)
    return rows
end
function M.floor(v,p)
    if p.level==1 then return cfg.floors[p.selected] end
    return v.nextFloor
end
function M.trim(st,v,p)
    local f=M.floor(v,p)
    local left=p.budget
    local gifts={}
    for _,g in ipairs(offers(v)) do
        local key=tostring(g.id)
        local n=math.min(left,p.gifts[key] or 0,R.balance(st,g.id))
        if f and f.level>=g.level and n>0 then gifts[key]=n;left=left-n end
    end
    p.gifts=gifts
end
-- 第一个按钮包含普通、精良、稀有。器灵分档从品质 2 起，铭印从 0 起。
function M.tiers(v,marks)
    if marks then return v.normal and 0 or #rule.autoMarkLevels end
    return v.normal and 7 or #rule.autoPowerLevels
end
function M.unlocked(v,marks,index)
    local levels=marks and rule.autoMarkLevels or rule.autoPowerLevels
    return index<=M.tiers(v,marks) and levels[index]<=v.cleared+1
end
local function allowedGrades(v,marks)
    local mask=0
    for i=1,M.tiers(v,marks) do
        if M.unlocked(v,marks,i) then mask=mask | (1<<(i-1)) end
    end
    return mask
end
function M.settings(st,v,f,unit,gifts)
    local last=v.r.autoPrefs and v.r.autoPrefs[tostring(f.season)] or {}
    local p={level=last.level or 1,road=last.road or 1,selected=f.id,unit=unit,
        useGifts=last.useGifts or 1,decompose=last.decompose or 1,qualities=(last.qualities or 0)&allowedGrades(v,false),
        recycleMarks=last.recycleMarks or 0,markGrades=(last.markGrades or 0)&allowedGrades(v,true),
        gifts=gifts or last.gifts or {}}
    for i=1,v.tiers do
        if rule.costs[i]==last.unit and last.unit<=v.amount then p.unit=last.unit end
    end
    if p.unit>v.amount then p.unit=rule.costs[1] end
    p.budget=math.max(p.unit,math.min(v.amount,last.budget or p.unit)//p.unit*p.unit)
    M.trim(st,v,p)
    return p
end
function M.prepare(st,v,p,now)
    if M.remaining(v.r,now)==0 then return nil,"自动挑战已到期" end
    if p.budget<p.unit or v.amount<p.unit then return nil,"钥匙不足" end
    local allowed=false
    for i=1,v.tiers do if rule.costs[i]==p.unit then allowed=true end end
    if not allowed then return nil,"当前倍率未解锁" end
    local floor=M.floor(v,p)
    if not floor or floor.id~=v.base+floor.level or floor.level>v.cleared+1 then return nil,"当前层未开放" end
    if v.reason and (floor.level>v.cleared or not v.normal and v.age>rule.durationDays) then return nil,v.reason end
    local spirit=require("hero_spirit")
    local _,bag=spirit.index(st)
    if spirit.bagCapacity>0 and #bag>=spirit.bagCapacity then return nil,"器灵背包已满，请先分解" end
    if (p.qualities & ~allowedGrades(v,false))~=0 or (p.markGrades & ~allowedGrades(v,true))~=0 then
        return nil,"分解品质未解锁"
    end
    if not v.normal then
        local marks=require("hero_rift_marks")
        local limit=marks.limit and marks.limit(v.r) or marks.capacity
        if limit and limit>0 and #(v.r.marks or {})>=limit then return nil,"铭印背包已满，请先分解" end
    end
    local req={op="challenge",floor=floor.id,count=p.unit,autoPlan=p}
    if p.useGifts==1 then
        local left=p.unit
        for _,g in ipairs(offers(v)) do
            local key=tostring(g.id)
            local n=math.min(left,p.gifts[key] or 0,R.balance(st,g.id))
            if g.level<=floor.level and n>0 then
                req.gifts=req.gifts or {}
                req.gifts[key]=n
                left=left-n
            end
        end
    end
    return req
end
function M.save(st,v,req)
    local p=req.settings
    assert((p.level==1 or p.level==2) and (p.road==1 or p.road==2)
        and math.tointeger(p.qualities) and math.tointeger(p.markGrades)
        and (p.recycleMarks==0 or p.recycleMarks==1)
        and (p.useGifts==0 or p.useGifts==1) and (p.decompose==0 or p.decompose==1)
        and math.tointeger(p.budget) and p.budget<=v.amount and p.unit>0 and p.budget%p.unit==0,"自动挑战设置无效")
    local first,reason=M.prepare(st,v,p,req.now)
    assert(first,reason)
    M.trim(st,v,p)
    v.r.autoPrefs=v.r.autoPrefs or {}
    v.r.autoPrefs[tostring(cfg.floors[first.floor].season)]=p
    return st,{}
end
-- 消耗只在正式结算保存成功后从会话预算扣减。
function M.advance(req)
    local p=req.autoPlan
    p.budget=p.budget-req.count
    for k,n in pairs(req.gifts or {}) do p.gifts[k]=p.gifts[k]-n end
    return p.budget>=p.unit
end
-- 仅分解本局回执中的新 UID。周宝库先按原掉落计数，结算页只显示保留的器灵和返还材料。
function M.recycle(st,receipt,p,change)
    if p.recycleMarks~=1 or p.markGrades==0 then return end
    local marks=require("hero_rift_marks")
    local keep,returned={},{}
    for _,g in ipairs(receipt.grants) do
        local def=cfg.marks[g.itemId]
        if def and g.markIds and p.markGrades & (1<<def.quality)~=0 then
            for _,uid in ipairs(g.markIds) do
                local m=assert(marks.find(st.gear.rift,uid))
                local _,reward=marks.apply(st,{op="recycleMark",uid=uid,previous=m.level},change)
                for _,item in ipairs(reward.grants) do
                    local id=item.itemId
                    returned[id]=(returned[id] or 0)+item.count
                end
            end
        else keep[#keep+1]=g end
    end
    for id,n in pairs(returned) do keep[#keep+1]={itemId=id,count=n} end
    receipt.grants=keep
end
function M.salvage(st,receipt,p,change)
    if p.decompose~=1 or p.qualities==0 or #receipt.powerIds==0 then return end
    local spirit=require("hero_spirit")
    local _,_,all=spirit.index(st)
    local ids,keep,grants={},{},{}
    local i=0
    for _,g in ipairs(receipt.grants) do
        if g.kind=="power" then
            local count=0
            for _=1,g.count do
                i=i+1
                local uid=receipt.powerIds[i]
                local item=assert(all[uid],"器灵结算记录不一致")
                local group=math.max(0,item.quality-2)
                if p.qualities & (1<<group)~=0 and spirit.returns(st,item) then
                    ids[#ids+1]=uid
                else
                    keep[#keep+1]=uid
                    count=count+1
                end
            end
            g.count=count
        end
        if g.count>0 then grants[#grants+1]=g end
    end
    assert(i==#receipt.powerIds,"器灵数量不一致")
    if #ids==0 then return end
    for _,g in ipairs(spirit.salvage(st,ids,change)) do grants[#grants+1]=g end
    receipt.powerIds,receipt.grants,receipt.autoSalvaged=keep,grants,#ids
end
return M
