-- 培养进度以实例为键，数值表与资源账本分离。只在资源草稿上扣发。
local C=require("hero_pet_growth_config")
local random=require("hero_random")
local M={cfg=C}
local function poly(a,n,offset)
    local j=offset or 1
    return ((a[j]*n+a[j+1])*n+a[j+2])*n+a[j+3]
end
local function numbers(a)
    local t={}
    for i,v in ipairs(a or {}) do t[i]=assert(tonumber(v)) end
    return t
end
-- 第一次删除前沿用旧序号。删除后只移动槽位，保留实例号，后续直发也不会复用旧号。
function M.serial(p,id,index)
    local seq=p and p.order and p.order[tostring(id)]
    if not seq then return index end
    return tonumber(seq.ids[index]) or tonumber(seq.last)+index-#seq.ids
end
function M.fill(v,p)
    local state=p and p.growth and p.growth[v.uid] or {}
    v.level=tonumber(state.level or v.level)
    v.star=tonumber(state.star) or 0
    v.awake=tonumber(state.awake) or 0
    v.floorLevel=tonumber(state.floorLevel) or (v.copy==0 and v.level or 1)
    v.pending=state.pending and numbers(state.pending)
    v.ids=numbers(state.ids or p and p.talents[v.uid] or
        require("hero_companions").talents(v.s,random(v.s.item*65537+v.copy)))
    v.ranks=numbers(state.ranks)
    for i in ipairs(v.ids) do v.ranks[i]=v.ranks[i] or 1 end
    v.bonus={}
    local a=C.awake[v.s.item*100+v.awake]
    for i,g in ipairs(v.s.growth) do
        v.bonus[i]=poly(g,v.level)+poly(g,v.star,5)+(a and a.attrs[i][3] or 0)
    end
    v.cap,v.step,v.aura=C.rules.starLimit,1,1
    for j=1,v.awake do
        local t=C.awake[v.s.item*100+j]
        v.cap,v.step,v.aura=math.max(v.cap,t.cap),math.max(v.step,t.step),math.max(v.aura,t.aura)
    end
    return v
end
function M.visible(v,i)
    return v.ids[i] and v.ids[i]~=0 and (i<=4 or v.awake>=C.rules.openLevels[i-4])
end
function M.awakeStatus(v,view)
    local row=C.awake[v.s.item*100+v.awake+1]
    if not row then return end
    for _,limit in ipairs(row.limits) do
        local current=v.star
        if limit[1]~=0 then
            current=0
            for _,u in ipairs(view.all) do
                if u.awake>=limit[3] then current=current+1 end
            end
        end
        if current<limit[2] then return row,limit,current end
    end
    return row
end
function M.skill(v,slot)
    local key=v.s.skills[slot]
    if key==0 then return end
    local row=assert(C.skills[key*10+(slot==3 and v.step or 1)])
    local level=slot==4 and v.aura or 1
    local thresholds=slot==1 and C.rules.passiveLevels or slot==3 and C.rules.activeLevels or {}
    for i,n in ipairs(thresholds) do if v.level>=n then level=i end end
    local args={}
    for i,a in ipairs(row.args) do args[i]=poly(a,level)/10000 end
    return row,level,args
end
function M.skillText(skill,args)
    return (skill.brief:gsub("{(%d+)}",function(k)
        local i=tonumber(k)
        return skill.args[i][5]==1 and ("%g%%"):format(args[i]*100) or ("%g"):format(args[i])
    end))
end
function M.cost(v,n,available)
    local item,total=0,0
    n=math.min(n,#C.levels-v.level)
    for i=v.level,v.level+n-1 do
        local cost=C.levels[i].costs[v.s.q]
        assert(item==0 or item==cost[1])
        if available and total+cost[2]>available and i>v.level then return item,total,i-v.level end
        item,total=cost[1],total+cost[2]
    end
    return item,total,n
end
function M.canLevel(v,items)
    if v.pending then return false end
    local item,cost,steps=M.cost(v,1)
    return steps>0 and (tonumber(items[tostring(item)]) or 0)>=cost
end
function M.refund(v,reset,st)
    local s=C.species[v.s.item]
    local rate=reset and s.resetRatio or s.releaseRatio
    local rows,index={},{}
    local function add(cost)
        local id,num=table.unpack(cost)
        if not index[id] then
            index[id]={id,0,rate[id==110 and 2 or 1]}
            rows[#rows+1]=index[id]
        end
        index[id][2]=index[id][2]+num
    end
    -- 旧版等级使用另一种资源，不将未支出的升级费兑换成新币。
    for j=v.floorLevel,v.level-1 do add(C.levels[j].costs[v.s.q]) end
    if not reset then add(s.price) end
    for j=1,v.awake do add(C.awake[v.s.item*100+j].cost) end
    for _,r in ipairs(rows) do r[2]=(r[2]*r[3]+9999)//10000 end
    if not reset and st then
        local bonus=require("hero_library").privilege(st,17)
        local buy=v.s.price
        if bonus>0 and buy and buy[1]==106 then
            local n=buy[2]*bonus//10000
            if n>0 then rows[#rows+1]={buy[1],n,bonus} end
        end
    end
    return rows,s.resetCost[1],poly(s.resetCost,v.awake,2)
end
function M.starMaterial(u)
    return not u.slot and not u.pending
end
function M.materials(view,v)
    local list={}
    for _,u in ipairs(view.all) do
        if u.s==v.s and u~=v and M.starMaterial(u) then list[#list+1]=u end
    end
    table.sort(list,function(a,b)
        if a.awake~=b.awake then return a.awake<b.awake end
        if a.star~=b.star then return a.star<b.star end
        if a.level~=b.level then return a.level<b.level end
        return a.copy>b.copy
    end)
    return list
end
function M.remove(st,p,v,change)
    assert(not v.slot and not v.pending,"上阵或待确认洗练的灵宠无法消耗")
    if v.copy==0 then
        p.retired=p.retired or {}
        p.retired[v.s.id]=1
    else
        local id=v.s.item
        local k=tostring(id)
        local n=st.items[k]
        local seq,found={ids={},last=M.serial(p,id,n)},false
        for i=1,n do
            local serial=M.serial(p,id,i)
            if serial==v.copy then found=true else seq.ids[#seq.ids+1]=serial end
        end
        assert(found,"灵宠已变化")
        p.order=p.order or {}
        p.order[k]=seq
        change(st,id,-1)
    end
    p.talents[v.uid],p.growth[v.uid]=nil,nil
end
local function draw(rng,list,exclude)
    local used={}
    for i,id in ipairs(list) do if i~=exclude then used[id]=true end end
    return require("hero_companions").pickTalent(rng,used)
end
-- 首次开放槽位才需要选择。取消、重开和重置不刷新候选或重抽已有天赋。
function M.choices(v,row)
    if row.slot<=0 or (v.ids[row.slot] or 0)>0 then return end
    local seed=(v.s.item*65537+v.copy*257+row.stage)%0xffffffff+1
    local rng,list,result=random(seed),numbers(v.ids),{}
    for i=1,C.rules.awakeChoices do
        result[i]=draw(rng,list)
        list[#list+1]=result[i]
    end
    return result
end
local function improve(v,rng)
    local candidates={}
    for i=1,4 do
        if not v.ids[i] or v.ids[i]==0 then
            v.ids[i],v.ranks[i]=draw(rng,v.ids),1
            return i
        end
        if v.ranks[i]<C.rules.talentMax then candidates[#candidates+1]=i end
    end
    if #candidates>0 then
        local i=candidates[1+rng:nextInt(#candidates)]
        v.ranks[i]=v.ranks[i]+1
        return i
    end
end
function M.apply(st,req,old,change,rng,out)
    local p=st.companions
    local view=require("hero_pet_roster").read(old,st)
    local v=assert(view.index[req.uid],"灵宠已变化")
    local op=req.action
    p.growth=p.growth or {}
    local function spend(id,n)
        assert((st.items[tostring(id)] or 0)>=n,"培养材料不足")
        change(st,id,-n)
    end
    local function give(rows)
        out.refunds=rows
        for _,r in ipairs(rows) do change(st,r[1],r[2]) end
    end
    assert(not v.pending or op=="keep" or op=="discard","请先处理洗练结果")
    if op=="level" then
        assert(req.count==1 or req.count==10,"升级次数无效")
        local first=M.cost(v,1)
        local id,total,n=M.cost(v,req.count,st.items[tostring(first)] or 0)
        assert(n>0,"灵宠已满级")
        spend(id,total)
        v.level=v.level+n
        out.levelsGained=n
        require("hero_encounter").record(st,"pet",n,req.day)
    elseif op=="star" then
        local u=assert(view.index[req.material],"请选择同名灵宠")
        assert(v~=u and u.s==v.s and v.star<v.cap,"升星条件未满足")
        assert((u.awake==0 and v.star+1+u.star<=v.cap) or req.confirm,"请确认觉醒材料和溢出星级")
        local target=math.min(v.cap,v.star+1+u.star)
        out.changed={}
        for j=v.star+1,target do
            assert(C.stars[j].copies==1,"升星材料配置有误")
            local i=improve(v,rng)
            if i then out.changed[i]=1 end
        end
        v.star=target
        M.remove(st,p,u,change)
        give(M.refund(u,false,st))
    elseif op=="wash" then
        assert(v.star>=C.rules.washStar,"灵宠星级不足")
        local count,free=0,{}
        for i,on in pairs(req.locks or {}) do
            assert(math.type(i)=="integer" and on==true and M.visible(v,i),"锁定位置无效")
            count=count+1
        end
        for i=1,8 do
            if M.visible(v,i) and not (req.locks or {})[i] then free[#free+1]=i end
        end
        assert(#free>0,"请至少保留一个未锁天赋")
        spend(table.unpack(C.wash[count+1].cost))
        v.pending=numbers(v.ids)
        for _,i in ipairs(free) do v.pending[i]=0 end
        for _,i in ipairs(free) do v.pending[i]=draw(rng,v.pending,i) end
    elseif op=="keep" or op=="discard" then
        assert(v.pending,"没有待确认结果")
        if op=="keep" then v.ids=v.pending end
        v.pending=nil
    elseif op=="reset" then
        assert(v.level>1 or v.awake>0,"已是初始状态")
        local rows,id,n=M.refund(v,true)
        if v.awake>0 then
            local day=tonumber(os.date("!%Y%m%d",os.time()+28800))
            if p.resetDay~=day then p.resetDay,p.resetCount=day,0 end
            assert(p.resetCount<C.rules.resetLimit,"今日觉醒重置次数已用完")
            p.resetCount=p.resetCount+1
        end
        spend(id,n)
        give(rows)
        v.floorLevel,v.level,v.awake=1,1,0
    elseif op=="release" then
        M.remove(st,p,v,change)
        give(M.refund(v,false,st))
        return
    elseif op=="awaken" then
        local row,limit=M.awakeStatus(v,view)
        assert(row,"没有可觉醒的阶数")
        assert(not req.stage or req.stage==row.stage,"觉醒阶数已变化")
        if limit then error(limit[1]==0 and "灵宠星级不足" or "达到指定觉醒阶数的灵宠不足") end
        local choices=M.choices(v,row)
        if choices then
            local valid=false
            for _,id in ipairs(choices) do if req.choice==id then valid=true end end
            assert(valid,"请选择觉醒天赋")
        end
        spend(table.unpack(row.cost))
        v.awake=row.stage
        if choices then
            for i=#v.ids+1,row.slot-1 do v.ids[i],v.ranks[i]=0,0 end
            v.ids[row.slot],v.ranks[row.slot]=req.choice,1
        end
    else error("未知灵宠操作") end
    p.growth[v.uid]={level=v.level,star=v.star,awake=v.awake,ids=v.ids,ranks=v.ranks,
        pending=v.pending,floorLevel=v.floorLevel}
end
function M.validate(st)
    local p=st.companions
    for k,o in pairs(p.order or {}) do
        assert(#o.ids<=(st.items[k] or 0) and C.species[tonumber(k)] and o.last>0,"灵宠序号损坏")
        local n=0
        for _,i in ipairs(o.ids) do assert(i>n and i<=o.last,"灵宠序号重复");n=i end
    end
    for uid,v in pairs(p.growth or {}) do
        local id=tonumber(uid:match("^(%d+)_")) or (require("hero_pet_roster").byId[uid] or {}).item
        assert(C.species[id] and C.levels[v.level] and v.floorLevel>=1 and v.floorLevel<=v.level and
            v.star>=0 and v.star<=#C.stars and (v.awake==0 or C.awake[id*100+v.awake]) and
            #v.ids==#v.ranks and #v.ids<=8 and (not v.pending or #v.pending==#v.ids),"培养记录无效")
        for _,list in ipairs({v.ids,v.pending}) do
            local seen={}
            for i,t in ipairs(list) do
                if t~=0 then
                    assert(C.traits[t] and not seen[t] and v.ranks[i]>=1 and v.ranks[i]<=C.rules.talentMax,"天赋记录无效")
                    seen[t]=true
                end
            end
        end
    end
end
return M
