-- 坐骑入场 / 助战。计时与目标伤害历史归战场所有，不能挂到缓存面板或写入存档。
local A=require("hero_attributes")
local mounts=require("hero_trinket_config").mounts
local M={}
local function ratio(n)
    return n>=0 and 1+n/10000 or 10000/(10000-n)
end
function M.new(panel,t,random)
    local gear=panel.trinket
    if not gear then return end
    local mount=mounts[gear.riding]
    local h={gear=gear,mount=mount,start=t,random=random,history=setmetatable({},{__mode="k"}),
        nextAt=mount and t or math.huge,up=1,down=1,crits=0}
    return h
end

-- 同一帧的多段合计，按受击单位分开保留，助战本身不触发第二次助战。
function M.record(h,v,t,n)
    if not h.mount or n<=0 then return end
    local list=h.history[v] or {}
    h.history[v]=list
    local row=list[#list]
    if row and row[1]==t then row[2]=row[2]+n
    else list[#list+1]={t,n} end
end
function M.amount(h,owner,target,enemy,t)
    local m=h.mount
    if h.entry then return math.floor(A.get(owner,4)*(m.entry/10000)+.5),false end
    local sum=0
    for _,row in ipairs(h.history[target] or {}) do
        if row[1]>=t-m.window then sum=sum+row[2] end
    end
    h.history[target]=nil
    local function stat(k) return enemy and A.get(enemy,k) or 0 end
    local bonus=ratio(A.get(owner,179)-stat(180))*ratio(A.get(owner,177)-stat(178))
    local crit=h.random()<.5
    if crit then
        h.crits=h.crits+1
        bonus=bonus*ratio(A.get(owner,181)-stat(182))
    end
    return math.floor(math.max(sum*(m.rate/10000)*bonus,A.get(owner,4)*(m.minimum/10000))+.5),crit
end
function M.advance(h,t)
    h.entry=h.start==h.nextAt
    h.nextAt=h.nextAt+h.mount.interval
    h.untilTime=t+(h.entry and 1000 or 0)+3000
    h.after=t+(h.entry and 1000 or 0)
    h.modifiers=h.entry and h.gear.entry or h.gear.assist
end
function M.panel(h,base,t)
    local attrs=h.after and t>=h.after and t<h.untilTime and h.modifiers or nil
    local entry=h.mount and t<h.start+1000 or false
    if h.base==base and h.active==attrs and h.inEntry==entry then return h.panel end
    local g=h.gear
    h.base,h.active,h.inEntry=base,attrs,entry
    h.up=1+(g["132"] or 0)/10000
    h.down=(1-(g["133"] or 0)/10000)*10000/(10000+A.get(base,183))
    if h.mount then h.down=h.down*(entry and .01 or .8) end
    local out=base
    if attrs and #attrs>0 then
        local values=setmetatable({},{__index=base.values})
        out=setmetatable({values=values},{__index=base})
        local scales={}
        h.cover,h.strike=0,0
        for _,v in ipairs(attrs) do
            local k=v.type
            if k==132 then h.up=h.up*(1+v.up/10000)
            elseif k==133 then h.down=h.down*(1-v.up/10000)
            elseif k==0 then
                if v.id%100==22 then h.cover=h.cover+v.up
                elseif v.id%100==23 then h.strike=h.strike+v.up end
            else
                values[k]=(values[k] or 0)+v.up
                if v.scale>0 then scales[k]=(scales[k] or 0)+v.scale end
            end
        end
        for k,n in pairs(scales) do values[k]=math.floor(values[k]*(1+n/10000)+.5) end
    else h.cover,h.strike=0,0 end
    h.panel=out
    return out
end
function M.factor(h,outgoing,t)
    if outgoing then
        return h.up*((h.strike or 0)>0 and h.random()*10000<h.strike and 1.25 or 1)
    end
    if t<(h.immune or 0) then return 0 end
    for _,v in pairs(h.gear.protect) do
        if h.random()<v/(20000+v) then h.immune=t+300;return 0 end
    end
    return h.down*((h.cover or 0)>0 and h.random()*10000<h.cover and .8 or 1)
end
-- 只加减本次临时生命差，不重置其他护盾或治疗。面板重建时旧值已由角色刷新覆盖。
function M.syncHealth(h,unit,base,panel)
    local value=A.get(panel,6)-A.get(base,6)
    local old=h.healthBase==base and h.health or 0
    if old~=value then
        unit.maxHp=math.max(1,unit.maxHp-old+value)
        unit.hp=math.min(unit.hp,unit.maxHp)
    end
    h.healthBase,h.health=base,value
    return panel
end
function M.tick(core,base)
    local owner=core.heroGear
    local t=math.floor(core.time*1000+.5)
    local h=owner.horse
    if not base.trinket then
        if h then
            if h.health and h.health~=0 and h.healthBase==base then M.syncHealth(h,core.player,base,base) end
            owner.horse=nil
        end
        return
    end
    if not h then
        local stream=require("hero_random")(((core.seed or 1)+161010)%4294967295+1)
        h=M.new(base,t,function()return stream:nextInt(1000000)/1000000 end)
        if owner.rideStarted and h.mount then
            h.start=owner.rideStarted
            h.nextAt=t+h.mount.interval
        end
        owner.horse=h
    elseif h.gear~=base.trinket then
        -- 主线装备刷新时沿用入场时间，不能通过刷新界面反复触发入场技。
        if h.gear.riding~=base.trinket.riding then
            h.mount=mounts[base.trinket.riding]
            h.nextAt=h.mount and t+h.mount.interval or math.huge
        end
        h.gear=base.trinket
        h.modifiers=h.entry and h.gear.entry or h.gear.assist
    end
    local panel=M.syncHealth(h,core.player,base,M.panel(h,base,t))
    if t<h.nextAt or core.player.hp<=0 then return end
    local any=false
    for _,m in ipairs(core.monsters) do if m.alive then any=true break end end
    if not any then return end
    M.advance(h,t)
    owner.rideStarted=owner.rideStarted or t
    for _,m in ipairs(core.monsters) do
        if m.alive then
            local n,crit=M.amount(h,panel,m,m.heroPanel,t)
            core:applyDamage(m,n,h.entry and "坐骑入场" or "坐骑助战",true,nil,crit,
                {kind="Mount",entry=h.entry})
        end
    end
    M.syncHealth(h,core.player,base,M.panel(h,base,t))
end
return M
