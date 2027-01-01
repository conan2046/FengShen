-- 以持有记录生成阵容视图。账本物品和旧宠分别保留，不在打开界面时迁移或消耗。
local P=require("hero_companions")
local growth=require("hero_pet_growth")
local M={unlock={5,30,40},names={"主战","助战一","助战二"},species=P.cfg.species,byId={}}
for _,s in ipairs(M.species) do M.byId[s.id]=s end

function M.focus(s)
    return (s.duty==1 and "守御" or "攻伐").. " · "..(#s.halo>0 and "携带光环" or "天赋助战")
end

-- 旧档和任务直发的实例没有随机记录。固定种子补算，不因重登或查看而重抽。
function M.traits(v,record,bonus)
    if not v.ids then growth.fill(v,record) end
    local list={}
    for i,id in ipairs(v.ids) do
        if growth.visible(v,i) then
            for _,a in ipairs(P.traits[id].attrs) do
                local rank=math.min(20,v.ranks[i]+(bonus or 0))
                list[#list+1]={type=a[1],up=a[2]*rank,scale=a[3]*rank,res=a[4],uid=v.uid}
            end
        end
    end
    return list
end

-- 同种只生效一只。卡片的展示顺序不决定提供收集属性的实例。
local function unlocked(v)
    local n=0
    for i in ipairs(v.ids) do if growth.visible(v,i) then n=n+1 end end
    return n
end

local function chooseCopies(view)
    local ties={}
    for _,v in ipairs(view.all) do
        local id=v.s.id
        local best=view.best[id]
        if not best or v.slot or not best.slot and v.bonus[3]>best.bonus[3] then
            view.best[id],ties[id]=v,nil
        elseif not best.slot and v.bonus[3]==best.bonus[3] then
            local t=ties[id] or {count=unlocked(best),first=best}
            local n=unlocked(v)
            if n>t.count then
                view.best[id],t.count,t.draw=v,n,false
            elseif n==t.count then t.draw=true end
            if (v.ids[1] or 0)>(t.first.ids[1] or 0) then t.first=v end
            ties[id]=t
        end
    end
    -- 热更在解锁数量最高的两只并列时，回到同生命加成的整组比首天赋。
    for id,t in pairs(ties) do if t.draw then view.best[id]=t.first end end
end

local function before(a,b)
    if a.slot~=b.slot then return (a.slot or 4)<(b.slot or 4) end
    if a.s.q~=b.s.q then return a.s.q>b.s.q end
    if a.star~=b.star then return a.star>b.star end
    if a.level~=b.level then return a.level>b.level end
    if a.s.item~=b.s.item then return a.s.item<b.s.item end
    return a.copy<b.copy
end

-- 一组仅应用当前等级。前三项走比例字段，最终增减伤走加值字段。
function M.bookAttributes(record)
    local rows={}
    for i,id in ipairs({4,5,6,47,48}) do rows[i]={type=id,up=0,scale=0} end
    for k,lv in pairs(record and record.bookLevels or {}) do
        local level=P.groups[tonumber(k)].levels[tonumber(lv)]
        for i,a in ipairs(rows) do
            local key=i<=3 and "scale" or "up"
            a[key]=a[key]+level[i+3]
        end
    end
    return rows
end

local function eligible(v)
    return not v.slot and not v.pending and v.star==0 and v.level==1 and v.awake==0 and not v.ids[5]
end

function M.upgradeBook(old,st,req,change)
    local record=st.companions
    local view=M.read(old,st)
    local b=assert(view.byGroup[req.id],"图鉴组合无效")
    assert(b.claimed and b.level==req.level and b.next,"请重新确认图鉴等级")
    assert(b.stars>=b.next[1],"组合总星级不足")
    local ids=req.materials
    assert(type(ids)=="table" and #ids==b.next[3],"灵宠材料数量不符")
    local seen={}
    for _,uid in ipairs(ids) do
        local v=view.index[uid]
        assert(v and not seen[uid] and eligible(v) and v.s.q==b.next[2],"灵宠材料已变化")
        seen[uid]=true
    end
    for _,uid in ipairs(ids) do growth.remove(st,record,view.index[uid],change) end
    record.bookLevels=record.bookLevels or {}
    record.bookLevels[tostring(b.g.id)]=b.level+1
end

-- 持有条件和完整阵容共用实例枚举。回调返回 true 时提前结束，无需生成天赋、属性和图鉴。
function M.eachOwned(state,hero,add)
    state=state or {}
    local items=hero and hero.items or {}
    local record=hero and hero.companions
    for _,s in ipairs(M.species) do
        local old=state.pets and state.pets[s.id]
        if old and old.owned and not (record and record.retired and record.retired[s.id]) then
            if add(s,s.id,0,old.level) then return true end
        end
        local count=tonumber(items[tostring(s.item)]) or 0
        for n=1,math.min(count,200) do
            local i=growth.serial(record,s.item,n)
            if add(s,s.item.."_"..i,i,1) then return true end
        end
    end
    return false
end

function M.available(state,hero)
    local tasks=require("hero_main_task")
    if tasks.claimed(hero,1036) or tasks.forecastClaimed(hero,4) then return true end
    if hero.companions and next(hero.companions.claimed or {}) then return true end
    return M.eachOwned(state,hero,function() return true end)
end

function M.hasLevelUp(state,hero)
    local progress=hero.companions and hero.companions.growth
    return M.eachOwned(state,hero,function(s,uid,_,level)
        local saved=progress and progress[uid]
        return growth.canLevel({s=s,level=tonumber(saved and saved.level or level),pending=saved and saved.pending},hero.items)
    end)
end

function M.read(state,hero)
    state=state or {}
    local items=hero and hero.items or {}
    local record=hero and hero.companions
    local view={level=tonumber(hero and hero.actor and hero.actor.level) or 1,
        all={},index={},slots={},active={},extra={},best={},bonus=0,jade=tonumber(items["106"]) or 0,
        record=record,seq=tonumber(hero and hero.sequence and hero.sequence.companions) or 0}
    local function add(s,uid,copy,level)
        local v=growth.fill({uid=uid,s=s,copy=copy,level=level},record)
        view.index[uid]=v
        view.all[#view.all+1]=v
    end
    M.eachOwned(state,hero,add)
    local assigned={}
    for i=1,3 do
        local key=state.formation and state.formation[i] or (i==1 and state.equipped)
        local v=view.index[key]
        if v and (view.level>=M.unlock[i] or i==1 and key==state.equipped) and not assigned[v.s.id] then
            v.slot=i
            view.slots[i]=v
            assigned[v.s.id]=true
        end
    end
    chooseCopies(view)
    table.sort(view.all,before)
    -- 按物种统计可用材料，避免为每张卡分别扫描、排序整个背包。
    local available={}
    for _,v in ipairs(view.all) do
        if growth.starMaterial(v) then available[v.s]=(available[v.s] or 0)+1 end
        if view.best[v.s.id]~=v then view.extra[#view.extra+1]=v
        else
            view.active[#view.active+1]=v
            view.bonus=view.bonus+v.bonus[1]/100
        end
    end
    view.books,view.byGroup={},{}
    local highest,counts={},{}
    for _,v in ipairs(view.all) do
        local others=(available[v.s] or 0)-(growth.starMaterial(v) and 1 or 0)
        v.canLevel=growth.canLevel(v,items)
        if v.canLevel then view.canLevel=true end
        v.canStar=not v.pending and v.star<v.cap and others>0
        if v.canStar then view.canStar=true end
        highest[v.s.item]=math.max(highest[v.s.item] or 0,v.star)
        if eligible(v) then counts[v.s.q]=(counts[v.s.q] or 0)+1 end
    end
    for index,g in ipairs(P.cfg.books) do
        local n=0
        for _,id in ipairs(g.members) do if view.best[P.items[id].id] then n=n+1 end end
        local claimed=record and record.claimed[tostring(g.id)]~=nil
        local ready=n==#g.members and not claimed
        if ready and not view.firstClaim then view.firstClaim=index end
        local level=tonumber(record and record.bookLevels and record.bookLevels[tostring(g.id)]) or 0
        local nextLevel=g.levels[level+1]
        local stars=0
        for _,id in ipairs(g.members) do stars=stars+(highest[id] or 0) end
        local canUpgrade=claimed and nextLevel and stars>=nextLevel[1] and (counts[nextLevel[2]] or 0)>=nextLevel[3]
        local b={g=g,n=n,ready=ready,claimed=claimed,level=level,next=nextLevel,stars=stars,canUpgrade=canUpgrade}
        view.books[#view.books+1]=b
        view.byGroup[g.id]=b
    end
    view.canClaim=view.firstClaim~=nil
    return view
end

function M.bookMaterials(view,b)
    local list={}
    for _,v in ipairs(view.all) do
        if eligible(v) and v.s.q==b.next[2] then list[#list+1]=v end
    end
    table.sort(list,function(a,b)
        if a.s.item~=b.s.item then return a.s.item<b.s.item end
        return a.copy>b.copy
    end)
    return list
end

function M.halo(v)
    local _,_,args=growth.skill(v,4)
    local result={}
    for j,a in ipairs(v.s.halo) do
        local k=v.s.item==6033 and 2 or j
        local amount=math.floor((args[k] or args[1])*10000+.5)
        result[j]={type=a[2],up=a[3]<0 and -amount or amount,uid=v.uid}
    end
    return result,v.s.item==6033 and args[1] or nil
end
-- 角色、主宠和擂台快照共用同一套光环分流。
function M.auras(slots)
    local halo,enemy,drain={},{}
    for i=1,3 do
        local v=slots and slots[i]
        if v then
            local buffs,loss=M.halo(v)
            for _,a in ipairs(buffs) do
                if v.s.item==6018 or v.s.item==6023 then enemy[a.type]=(enemy[a.type] or 0)+a.up
                else halo[#halo+1]=a end
            end
            drain=loss or drain
        end
    end
    return halo,enemy,drain
end

function M.effects(state,hero)
    local view=M.read(state,hero)
    local banner=hero and require("hero_duobao").banner(hero)
    local owned,traits={},{}
    for _,v in ipairs(view.active) do
        for i,amount in ipairs(v.bonus) do
            owned[#owned+1]={type=i+3,scale=amount,uid=v.uid}
        end
    end
    local halo,enemy,drain=M.auras(view.slots)
    for i=1,3 do
        local v=view.slots[i]
        if v then
            for _,a in ipairs(M.traits(v,view.record,banner and banner.talent)) do traits[#traits+1]=a end
        end
    end
    return owned,halo,{main=view.slots[1],traits=traits,halo=halo,enemy=enemy,drain=drain,slots=view.slots,banner=banner}
end

function M.assign(state,hero,slot,uid)
    local view=M.read(state,hero)
    if not M.unlock[slot] or view.level<M.unlock[slot] then return false,"阵位尚未开启" end
    local v=view.index[uid]
    if not v then return false,"灵宠持有状态已变化" end
    local nextSlots={"","",""}
    for i=1,3 do
        local old=view.slots[i]
        if old and i~=slot and old.s==v.s and old~=v then return false,"同种灵宠只能上阵一只" end
        if old then nextSlots[i]=old.uid end
    end
    if v.slot==slot then return false,"已在该阵位" end
    if v.slot then nextSlots[v.slot]=nextSlots[slot] end
    nextSlots[slot]=v.uid
    state.formation=nextSlots
    -- 旧装备字段仅记录已解锁的旧宠，招募实例由 formation 标识。
    if slot==1 or v.slot==1 then
        local main=view.index[nextSlots[1]]
        state.equipped=main and main.copy==0 and main.s.id or ""
    end
    return true
end
return M
