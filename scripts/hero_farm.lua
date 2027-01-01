-- 灵田与聚灵阵共用余额。主循环、离线补算和操作前结算共用同一时间锚点。
local C=require("hero_farm_config")
local F={cfg=C,keys={"food","wood","herb","iron"},names=C.names,goods=C.goods,maxWorkers=0}
for _,rows in ipairs(C) do F.maxWorkers=F.maxWorkers+rows[#rows].slots end
function F.init(s,now)
    s.farmAt,s.food,s.workers=now,C.initialFood,C.initialWorkers
    for i in ipairs(F.keys) do
        s["field"..i],s["men"..i]=1,0
    end
end
function F.row(s,i) return C[i][s["field"..i]] end
function F.idle(s) return s.workers-s.men1-s.men2-s.men3-s.men4 end
function F.demand(s)
    return s.men2*C.eat[2]+s.men3*C.eat[3]+s.men4*C.eat[4]
end
function F.check(s,integer,legacyLimits)
    integer(s.farmAt,1,9007199254740)
    integer(s.workers,1,F.maxWorkers)
    for i,k in ipairs(F.keys) do
        integer(s["field"..i],1,#C[i])
        local r=F.row(s,i)
        integer(s["men"..i],0,r.slots)
        integer(s[k],0,math.max(r.cap,legacyLimits[i-1] or 0))
    end
    integer(F.idle(s),0,s.workers)
    assert(F.demand(s)<=F.row(s,1).cap,"请先升级兽场")
end
-- 每段终止于某个仓库即将装满或装满。最后一批只为实际新增的材料耗粮。
local function batch(s,remaining)
    local use,n=0,remaining
    for i=2,4 do
        local free=F.row(s,i).cap-s[F.keys[i]]
        local men=s["men"..i]
        if free>0 and men>0 then
            use=use+math.min(men,free)*C.eat[i]
            n=math.min(n,math.max(1,free//men))
        end
    end
    return use,n
end
function F.cost(s) return (batch(s,1)) end
-- 满仓不耗粮。只有本轮兽场产粮加上库存足以供应全部材料场时才开工。
function F.shortage(s)
    local need=F.cost(s)
    return s.food+s.men1<need,need
end
function F.advance(s,now)
    local left=math.max(0,(now-s.farmAt)//C.tick)
    s.farmAt=s.farmAt+left*C.tick
    local cap,gain=F.row(s,1).cap,s.men1
    while left>0 do
        local use,n=batch(s,left)
        local elapsed=left
        if use==0 then
            s.food=math.min(cap,s.food+left*gain)
            break
        elseif use<=gain then
            elapsed=n
        else
            n=math.min(n,(s.food+left*gain)//use)
            if n*use<=s.food+n*gain then elapsed=n
            elseif gain>0 then elapsed=(n*use-s.food+gain-1)//gain end
        end
        if n==0 then
            s.food=math.min(cap,s.food+left*gain)
            break
        end
        s.food=math.min(cap,s.food+elapsed*gain-n*use)
        for i=2,4 do
            local k=F.keys[i]
            s[k]=s[k]+math.min(math.max(0,F.row(s,i).cap-s[k]),n*s["men"..i])
        end
        left=left-elapsed
    end
end
function F.apply(s,req)
    if req.op=="hire" then
        assert(s.workers==req.count and s.workers<F.maxWorkers,"仆役人数已变化或已达上限")
        assert(s.food>=C.hire,"食物不足")
        s.food,s.workers=s.food-C.hire,s.workers+1
        return
    end
    local i=req.index
    assert(F.keys[i],"无效的灵田")
    local field,men="field"..i,"men"..i
    local r=F.row(s,i)
    if req.op=="assign" then
        local d=req.delta
        assert((d==1 or d==-1) and s[men]==req.count,"人数已变化")
        assert(s[men]+d>=0 and s[men]+d<=r.slots and F.idle(s)>=d,"无法调配仆役")
        s[men]=s[men]+d
        assert(F.demand(s)<=F.row(s,1).cap,"请先升级兽场")
    else
        assert(req.op=="field" and req.rank==s[field] and C[i][s[field]+1],"设施已达上限或等级变化")
        assert(s.wood>=r.cost,"木材不足")
        s.wood,s[field]=s.wood-r.cost,s[field]+1
    end
end
return F
