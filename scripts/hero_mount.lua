-- 造型只用于显示，持有和骑乘均以道具 ID 存档。旧档的御剑不提供收集属性。
local cfg=require("hero_mount_config")
local M={cfg=cfg,items={}}
for _,v in pairs(cfg.looks) do
    if v.item>0 then M.items[v.item]=v end
end

function M.open(st,day)
    if not (st and st.gear and st.gear.rift) then return false,"主线尚未开启" end
    local age=require("hero_rift").seasonAge(st,day)
    local left=require("hero_main_task").remaining(st,cfg.rules.tasks)
    if age<cfg.rules.days or left>0 then
        local hints={}
        if age<cfg.rules.days then hints[1]="第"..cfg.rules.days.."天开放（当前第"..age.."天）" end
        if left>0 then hints[#hints+1]="还需完成"..left.."个主线任务" end
        return false,table.concat(hints,"，")
    end
    return true
end

function M.count(st,item)
    return tonumber(st.items[tostring(item)]) or 0
end

function M.riding(st)
    local m=st and st.gear and st.gear.mount
    local v=m and M.items[tonumber(m.riding)]
    return v and v.id or 11
end

-- mountLevel.gear 对应的喂养等级。槽位按共享喂养进度开放。
M.slotLevels={0,3,5,7}

function M.view(st,skipSlots)
    local m=st.gear.mount or {}
    local level=tonumber(m.level) or 0
    local v={level=level,exp=tonumber(m.exp) or 0,row=cfg.levels[level],next=cfg.levels[level+1],
        riding=tonumber(m.riding) or 0,stars={},up=0,down=0,claimed=tonumber(m.claimed)==1,quick=m.quickFeed==1}
    v.slots={}
    for key,id in pairs(not skipSlots and m.trinkets and m.slots or {}) do
        v.slots[tonumber(key)]=require("hero_trinket").row(m.trinkets[tostring(id)])
    end
    for key,s in pairs(m.stars or {}) do
        local item,n=tonumber(key),tonumber(s)
        local a=cfg.stars[item][n]
        v.stars[item]=n
        v.up,v.down=v.up+a.finalUp,v.down+a.finalDown
    end
    return v
end

function M.validate(st)
    local m=st.gear.mount
    assert(m.claimed==nil or m.claimed==1,"坐骑领取标记无效")
    assert(m.quickFeed==nil or m.quickFeed==1,"一键喂养设置无效")
    local row=assert(cfg.levels[m.level],"无效喂养等级")
    local n=cfg.levels[row.level+1]
    assert(math.tointeger(m.exp) and m.exp>=0 and
        (not n and m.exp==0 or n and (n.core>0 and m.exp<cfg.levels[row.level+2].exp or m.exp<n.exp)),"无效坐骑经验")
    for key,star in pairs(m.stars) do
        local id=tonumber(key)
        assert(key==tostring(id) and cfg.stars[id] and cfg.stars[id][star],"无效坐骑星级")
    end
    assert(m.riding==0 or m.stars[tostring(m.riding)],"尚未激活坐骑")
    if m.trinkets then require("hero_trinket").validate(m,M.slotLevels)
    else
        for key,id in pairs(m.slots or {}) do
            local slot=assert(require("hero_trinket").cfg.items[id]).slot
            assert(key==tostring(slot) and m.level>=M.slotLevels[slot],"旧档骑装位置无效")
        end
    end
end

function M.attributes(st,arena)
    if not st.gear.mount then return end
    local v=M.view(st,true)
    local a={{type=47,up=v.up},{type=48,up=v.down},{type=175,up=v.row.pveUp},{type=176,up=v.row.pveDown}}
    if arena then
        a[5],a[6]={type=60,up=v.row.arenaUp},{type=61,up=v.row.arenaDown}
    end
    local m=st.gear.mount
    if m.trinkets and next(m.slots or {}) then
        return a,require("hero_trinket").attributes(m,arena,a)
    end
    if v.riding>0 and require("hero_trinket_config").mounts[v.riding] then
        return a,require("hero_trinket").attributes({riding=v.riding,slots={}},arena,a)
    end
    return a
end

M.trinketCapacity=400
function M.trinkets(st,part)
    return require("hero_trinket").bag(st,part)
end

function M.nextStar(v,item)
    return cfg.stars[item] and cfg.stars[item][(v.stars[item] or -1)+1]
end

function M.canClaim(v,item)
    return not v.claimed and not v.stars[item] and M.items[item] and M.items[item].id==11
end

function M.ready(st,v,item)
    local n=M.nextStar(v,item)
    return M.canClaim(v,item) or n~=nil and M.count(st,item)>=n.cost
end

function M.feedReady(st,v)
    if not v.next then return false end
    if v.next.core>0 then return M.count(st,1604)>=v.next.core end
    for id in pairs(cfg.food) do if M.count(st,id)>0 then return true end end
    return false
end

function M.boxReady(st)
    for id=1690,1694 do
        if M.count(st,id)>0 then
            local n=0
            for _ in pairs(st.gear.mount and st.gear.mount.trinkets or {}) do n=n+1 end
            return n<M.trinketCapacity
        end
    end
    return false
end

function M.red(st,day)
    if not M.open(st,day) then return false end
    -- 首页红点读的是编码快照，不能按已解码的实例表读取技能。
    local v=M.view(st,true)
    for id in pairs(M.items) do if M.ready(st,v,id) then return true end end
    return M.feedReady(st,v) or M.boxReady(st)
end

function M.untilBreak(level)
    for i=level+1,#cfg.levels do
        if cfg.levels[i].core>0 then return i-level-1 end
    end
end

-- 一键只按当前一级的缺口取整。单份材料多出的经验沿用原结算。
function M.plan(st,v,id,batch)
    if not v.next then return end
    local level,exp=v.level,v.exp
    if v.next.core>0 then return {item=1604,count=v.next.core,level=level+1,exp=exp} end
    local gain=assert(cfg.food[id],"不支持的喂养材料")
    local limit=1
    if batch then
        local need=v.next.exp-exp
        limit=math.min(math.max(1,M.count(st,id)),(need+gain-1)//gain)
    end
    exp=exp+gain*limit
    while cfg.levels[level+1] do
        local n=cfg.levels[level+1]
        if n.core>0 or exp<n.exp then break end
        level,exp=level+1,exp-n.exp
    end
    return {item=id,count=limit,level=level,exp=level==#cfg.levels and 0 or exp}
end

function M.apply(st,req,change)
    assert(M.open(st,req.day))
    local v=M.view(st)
    local m=st.gear.mount or {level=0,exp=0,stars={},riding=0}
    local id=req.item
    local result={op=req.op,item=id,spent=0}
    if req.op=="claim" then
        assert(M.canClaim(v,id),"首只坐骑已领取")
        local grants=require("hero_drops").fixed({cfg.rules.drop},st.actor.profession)
        assert(#grants==1 and grants[1].itemId==id and grants[1].count==1,"坐骑开放奖励配置异常")
        change(st,id,grants[1].count)
        m.claimed,result.grants=1,grants
    elseif req.op=="quickFeed" then
        assert(type(req.enabled)=="boolean","一键喂养设置无效")
        m.quickFeed=req.enabled and 1 or nil
    elseif req.op=="feed" then
        assert(v.level==req.level and v.exp==req.exp,"喂养进度已变化")
        local p=assert(M.plan(st,v,id,req.batch),"坐骑已满级")
        assert(id==p.item and req.count==p.count,"喂养消耗已变化")
        assert(M.count(st,id)>=p.count,"喂养材料不足")
        change(st,id,-p.count)
        m.level,m.exp,result.spent=p.level,p.exp,p.count
    elseif req.op=="star" then
        local n=assert(M.nextStar(v,id),"无法激活或已满星")
        assert(req.target==n.star,"星级已变化")
        assert(M.count(st,id)>=n.cost,"坐骑本体不足")
        change(st,id,-n.cost)
        m.stars[tostring(id)],result.spent=n.star,n.cost
    elseif req.op=="ride" then
        assert(id==0 or v.stars[id],"请先激活坐骑")
        assert(id~=m.riding,"已在乘骑")
        m.riding=id
    else require("hero_trinket").apply(st,m,req,change,result,M.slotLevels) end
    st.gear.mount=m
    return result
end
return M
