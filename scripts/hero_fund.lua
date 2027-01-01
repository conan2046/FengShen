-- 基金借用活动事务，按角色/期次/阶次/奖励编号保存双栏凭证。
local cfg=require("hero_fund_config")
local coupon=require("hero_coupon_config")
local drops=require("hero_drops")
local task=require("hero_main_task")
local M={cfg=cfg,coupon=coupon.id}
local groups,byTier,records,incoming={},{},{},{}
local function num(x) return tonumber(x) or 0 end
for id,t in pairs(cfg.tiers) do
    t.key=t.season.."/"..id
    t.price=assert(coupon.prices[t.product],"基金缺少券价")
    t.byId={}
    for _,row in ipairs(t.rows) do t.byId[tostring(row.id)]=row end
    records[t.key]=t
    if t.nextId>0 then incoming[t.nextId]=true end
end
for id,t in pairs(cfg.tiers) do
    if not incoming[id] then
        local chain={season=t.season,order=t.order,first=id}
        while t do
            byTier[t.id]=chain
            if t.enabled then chain[#chain+1]=t end
            t=cfg.tiers[t.nextId]
        end
        if #chain>0 then groups[#groups+1]=chain end
    end
end
table.sort(groups,function(a,b)
    if a.order~=b.order then return a.order<b.order end
    return a.first<b.first
end)
M.groups=groups
M.byTier=byTier

function M.validate(a)
    for k,r in pairs(a.funds or {}) do
        -- 已撤下的评价基金只兼容旧存档凭证，不参与入口、红点或结算。
        local retired=k=="1/20301"
        local t=records[k]
        assert(t or retired,"基金阶次无效")
        assert(r.active==nil or r.active==1,"基金激活记录无效")
        for id,n in pairs(r) do
            if id~="active" then
                local oldId=retired and math.tointeger(id)
                local valid=t and t.byId[id] or oldId and oldId>=2030101 and oldId<=2030112
                assert(valid and (n==1 or (n==2 or n==3) and r.active==1),"基金领取凭证无效")
            end
        end
    end
end

function M.open(st) return st and st.gear and task.remaining(st,cfg.gate)==0 end
function M.season(st,day)
    if task.remaining(st,cfg.seasonGate)>0 then return false,"完成"..cfg.seasonGate.."条主线任务后开启蚀梦基金","battle" end
    local rift=require("hero_rift")
    local open,hint,page,reason=rift.seasonOpen(st,day)
    if reason=="floor" then return false,"通关普通模式第"..rift.seasonFloor.."层后开启蚀梦基金",page end
    return open,hint,page
end
local function measure(st,kind)
    local g=st.gear
    if kind==2 then return num(st.actor.level),"当前角色 %d 级" end
    if kind==3 then return num(g.world),"当前天命 %d 级" end
    if kind==5 then
        local stage=require("hero_gear").stage(num(g.cleared))
        return stage and stage.chapter*100+stage.sort or 0,
            stage and ("已通关 "..require("hero_campaign").label(g.cleared)) or "尚未通关"
    end
    if kind==10 then return num(g.rift and g.rift.normal),"普通模式已通关 %d 层" end
    if kind==27 then
        local s=st.activity and st.activity.seven
        return math.max(num(g.arenaChallenges),num(g.arenaWins),num(s and s.arena)),"已挑战 %d 次"
    end
    if kind==52 then
        local n=0
        for _,x in pairs(st.relic and st.relic.items or {}) do if num(x.level)>0 then n=n+1 end end
        return n,"已收集 %d 件灵宝"
    end
    if kind==119 then return require("hero_rift").energy(st),"当前灵韵 %d 点" end
    if kind==120 then return num(g.rift and g.rift.cleared),"蚀梦模式已通关 %d 层" end
    if kind==192 then return num(g.mount and g.mount.level),"当前坐骑 %d 级" end
    error("未支持的基金条件")
end
local function met(n,row)
    local c=row.cond
    if c[1]==5 then return n>c[2]*100+c[3] end
    if c[1]==120 then return n+1000>=row.target end
    return n>=row.target
end
local suffix={[2]="级",[3]="级",[10]="层",[27]="次",[52]="件",[119]="级",[120]="层",[192]="级"}
function M.label(row)
    return row.goal..(suffix[row.cond[1]] or "")
end
local empty={}
local function ledger(st,t)
    local a=st.activity
    return a and a.funds and a.funds[t.key] or empty
end
function M.status(st,t)
    local rec=ledger(st,t)
    local kind=t.rows[1].cond[1]
    local value,fmt=measure(st,kind)
    local active=num(rec.active)==1
    local v={tier=t,active=active,ready=false,done=true,rows={},progress=fmt:format(value)}
    for i,row in ipairs(t.rows) do
        local flag=num(rec[tostring(row.id)])
        local ok=met(value,row)
        local r={row=row,met=ok,free=flag&1~=0,paid=flag&2~=0}
        r.ready=ok and (not r.free or active and not r.paid)
        v.rows[i]=r
        if r.ready then v.ready=true end
        if flag~=3 then v.done=false end
    end
    return v
end
function M.group(st,chain)
    local ready,first
    for _,t in ipairs(chain) do
        local v=M.status(st,t)
        if v.ready then ready=ready or v end
        if not v.done then first=first or v end
    end
    return ready or first or M.status(st,chain[#chain])
end
function M.red(st,day)
    if not M.open(st) then return false end
    local season
    for _,chain in ipairs(groups) do
        if chain.season>0 and season==nil then season=M.season(st,day) end
        if chain.season==0 or season then
            for _,t in ipairs(chain) do
                local rec=ledger(st,t)
                local mask=num(rec.active)==1 and 3 or 1
                local current
                for _,r in ipairs(t.rows) do
                    if num(rec[tostring(r.id)])&mask~=mask then
                        current=current or measure(st,r.cond[1])
                        if met(current,r) then return true end
                    end
                end
            end
        end
    end
    return false
end
function M.prizes(t,ids)
    return drops.fixed(ids,2,{season=t.season})
end
function M.apply(st,req,change,balance)
    local t=cfg.tiers[req.tier]
    assert(t and t.enabled and M.open(st),"基金尚未开放")
    if t.season>0 then assert(M.season(st,req.day)) end
    local a=st.activity
    a.funds=a.funds or {}
    local r=a.funds[t.key] or {}
    local grants
    if req.kind=="fundActivate" then
        assert(r.active~=1,"本阶已激活")
        assert(req.price==t.price and t.price>0,"券价已变更，请重新确认")
        assert(balance(st,coupon.id)>=t.price,"广告券不足")
        grants=M.prizes(t,{t.drop})
        change(st,coupon.id,-t.price)
        r.active=1
    else
        local key=tostring(req.prize)
        local row=t.byId[key]
        assert(row and row.id==req.prize and met(measure(st,row.cond[1]),row),"尚未达到领取条件")
        assert(req.track=="free" or req.track=="paid" and r.active==1,"请先激活本阶超值奖励")
        local flag=req.track=="paid" and 2 or 1
        assert((r[key] or 0)&flag==0,"本档已领取")
        grants=M.prizes(t,row[req.track])
        r[key]=(r[key] or 0)|flag
    end
    a.funds[t.key]=r
    return grants
end
return M
