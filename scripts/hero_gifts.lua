-- 使用只接收箱号、库存快照和份数。掉落、成本、实例与累计次数由同一份事务草稿产生。
local C=require("hero_gift_config")
local R=require("hero_resources")
local D=require("hero_drops")
local W=require("hero_warehouse_config")
local M={}
local function allowed(v)
    if not v then return nil,"道具没有礼包配置" end
    if R.retiredItem(v.id) then return nil,"该物品已下架" end
    if W.hidden[v.id] then return nil,"图鉴收集物" end
    if v.itemType~=3 and v.itemType~=22 then return nil,"请从对应玩法使用" end
    return v
end
function M.entry(id) return allowed(C.items[id]) end

local function special(v)
    if v.personalizationdroptype[1]~=1 then return "需结算试炼专属掉落" end
    if v.reGuarantee>0 then return "需结算周年活动追加保底" end
    if #v.professions>0 then
        local ok=false
        for _,id in ipairs(v.professions) do if id==2 then ok=true end end
        if not ok then return "不适用于当前职业" end
    end
end

-- 固定掉落的第 4 列、随机掉落的第 5 列只在 kind=3 时表示指定等级。
function M.preview(id)
    local v,reason=M.entry(id)
    if not v then return nil,reason end
    local g=D.group(v.content)
    local info={cfg=v,rows={},choice=v.type==2,limit=math.min(C.limit,v.usemaxnum>0 and v.usemaxnum or C.limit),
        blocked=special(v),fixed=0,random=0}
    if not g then
        info.blocked=info.blocked or "当前活动奖励未开放"
        return info
    end
    local src=g.fallingContent>0 and D.content(g.fallingContent) or g
    for i,list in ipairs({src.commonFixedFalling,src.fixedFalling,src.commonRandomFalling,src.randomFalling}) do
        local rand=i>2
        local pos=rand and 3 or 2
        for _,r in ipairs(list) do
            local key=r[pos]
            local item=R.item(key)
            local row={itemId=key,count=r[pos+1],level=r[1]==3 and r[pos+2] or nil,random=rand}
            if C.confirm[id] and C.confirm[id][1]==12 and not require("hero_rift_config").huntCards[key] then
                info.blocked="对应绘章活动未开放"
            elseif item.type==9 then
                row.kind="power"
                if id==462 then
                    local entry=require("hero_forge_config").pool[key]
                    assert(entry and entry.level==row.level,"太古自选池不一致")
                end
            elseif item.type==5 and not require("hero_gear").item(key) then info.blocked="旧版装备套装暂未开放"
            elseif item.type==33 then info.blocked="月卡期限奖励暂未开放"
            elseif R.retiredItem(key) then info.blocked="礼包包含已下架物品" end
            info.rows[#info.rows+1]=row
            if rand then info.random=info.random+1 else info.fixed=info.fixed+1 end
        end
    end
    if #info.rows==0 then info.blocked=info.blocked or "没有适用的奖励" end
    return info
end

function M.remaining(st,v)
    if v.guarantee>0 then
        local used=st.gear and st.gear.giftUses or {}
        return v.guarantee-(tonumber(used[tostring(v.id)]) or 0)%v.guarantee
    end
end

function M.reason(st,info,day)
    if info.blocked then return info.blocked end
    local r=st.gear and st.gear.rift
    if not r then return "请先进入征战" end
    if r.active then return "请先完成当前秘境对局" end
    local age=require("hero_rift").dayNumber(day)-tonumber(r.first)+1
    if age<info.cfg.openDay then return "第"..info.cfg.openDay.."天开放，还需 "..(info.cfg.openDay-age).." 天" end
end

function M.space(st)
    local _,bag=require("hero_spirit").index(st)
    return require("hero_spirit").bagCapacity-#bag,require("hero_spirit").bagCapacity
end

local function valid(n,max)
    assert(math.type(n)=="integer" and n>=1 and n<=max,"开启数量无效")
    return n
end
local function selection(info,req)
    if not info.choice then
        assert(not req.amounts,"随机与固定礼包不可指定奖励")
        return valid(req.count,info.limit)
    end
    assert(type(req.amounts)=="table" and not req.count,"请选择奖励")
    local total,rest=0,{}
    for id,n in pairs(req.amounts) do
        rest[id]=valid(n,info.limit)
        total=total+n
    end
    local chosen={}
    for _,row in ipairs(info.rows) do
        local n=rest[row.itemId]
        if n then
            chosen[#chosen+1]={itemId=row.itemId,count=row.count*n,level=row.level}
            rest[row.itemId]=nil
        end
    end
    assert(not next(rest),"不在当前自选范围")
    return valid(total,info.limit),chosen
end

local function collect(st,info,n,chosen)
    local v=info.cfg
    local awards,merged={},{}
    local function add(row,times)
        local key=row.itemId
        local count=row.count*times
        local a=merged[key]
        if a and a.level==row.level then a.count=a.count+count
        else
            a={itemId=key,count=count,level=row.level}
            merged[key]=a
            awards[#awards+1]=a
        end
    end
    if chosen then for _,row in ipairs(chosen) do add(row,1) end
    elseif info.random==0 then for _,row in ipairs(info.rows) do add(row,n) end
    else
        local left=M.remaining(st,v)
        for _=1,n do
            if left==1 then
                -- 热更描述按 totalUsedNum % guarantee 计数，提前命中不重置。
                add({itemId=v.guaranteeitem,count=1},1)
                left=v.guarantee
            else
                local rolled
                rolled,st.random.gift=D.randomized({v.content},st.actor.profession,st.random.gift,1)
                assert(#rolled>0,"该礼包未配置有效奖励")
                for _,row in ipairs(rolled) do add(row,1) end
                if left then left=left-1 end
            end
        end
        if left then
            local uses=st.gear.giftUses or {}
            st.gear.giftUses=uses
            local k=tostring(v.id)
            uses[k]=(uses[k] or 0)+n
        end
    end
    return awards
end

local function deliver(st,out,row,change,now,day)
    local id,n=row.itemId,row.count
    local item=R.item(id)
    if item.type==5 then
        local gear=require("hero_gear")
        local rng=require("hero_random")(st.random.gift)
        local g=st.gear
        for _=1,n do
            g.pending[#g.pending+1]=gear.build(id,row.level,rng,g.nextId)
            g.nextId=g.nextId+1
        end
        st.random.gift=rng.state
    elseif item.type==9 then
        local r=st.gear.rift
        local lv=row.level or require("hero_rift_config").floors[math.max(1,r.normal)].powerLevel
        local award=R.grantKeySpirit(st,id,lv,now,"gift",n)
        local factor=C.items[out.giftId].PersonalizationDropFactor
        if factor[1]==0 then
            local rng=require("hero_random")(st.random.gift)
            local list=st.powers.list
            for i=#list-n+1,#list do require("hero_forge").gift(list[i],factor,rng) end
            st.random.gift=rng.state
        end
        out.riftLevel=lv
        for _,uid in ipairs(award.powerIds) do out.powerIds[#out.powerIds+1]=uid end
        row.kind,row.level="power",lv
    elseif item.type==25 then
        require("hero_rift_marks").grant(st,row,"gift")
        out.riftLevel=out.riftLevel or 1
    elseif item.type==35 then
        local t=require("hero_trinket")
        local _,used=t.bag(st)
        assert(used+n<=t.limit,"骑装背包已满，请先分解")
        t.grant(st,id,n,day)
    elseif item.type==7 then
        require("hero_companions").gift(st,id,n,change)
    else
        assert(n<=item.ownnum-R.balance(st,id),item.nameCN.."持有量已达上限")
        change(st,id,n)
    end
    if st.progress then require("hero_progress").event(st,{type=6,itemId=id,count=n}) end
    if item.stacking==1 and not row.markIds and row.kind~="power" then
        for _=1,n do out.grants[#out.grants+1]={itemId=id,count=1} end
    else out.grants[#out.grants+1]=row end
end

function M.apply(st,req,change)
    local info=assert(M.preview(req.id))
    local reason=M.reason(st,info,req.day)
    assert(not reason,reason)
    local v=info.cfg
    local held=R.balance(st,v.id)
    assert(held==req.held,"库存已变化，请重新打开")
    local n,chosen=selection(info,req)
    assert(n<=held,"礼包数量不足")
    local spent={[v.id]=n}
    for _,pair in ipairs(v.consumeitem) do
        local key=pair[1]
        spent[key]=(spent[key] or 0)+n*pair[2]
        assert(R.balance(st,key)>=spent[key],R.item(key).nameCN.."不足")
    end
    for key,cost in pairs(spent) do change(st,key,-cost) end
    st.random.gift=st.random.gift or assert(st.random.gear,"请先进入征战")
    local rows=collect(st,info,n,chosen)
    local out={spent=spent,grants={},powerIds={},giftId=v.id}
    for _,row in ipairs(rows) do deliver(st,out,row,change,req.now,req.day) end
    assert(#out.grants>0,"未找到奖励")
    return out
end
return M
