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
    if v.personalizationdroptype[1]~=1 and v.personalizationdroptype[1]~=0 then return "未知试炼掉落规则" end
    if #v.professions>0 then
        local ok=false
        for _,id in ipairs(v.professions) do if id==2 then ok=true end end
        if not ok then return "不适用于当前职业" end
    end
end

-- 固定掉落的第 4 列、随机掉落的第 5 列只在 kind=3 时表示指定等级。
function M.tracksUses(v)
    -- 试炼金箱取消保底后仍按前 20 次和后续次数切换掉落组。
    return v.guarantee>0 or v.personalizationdroptype[1]==0
end
-- 曾有外观保底的三种旧箱只读回历史次数，不再计数或触发保底。
function M.acceptsHistory(v)
    return M.tracksUses(v) or C.legacyUses[v.id]
end
local function used(st,v)
    local counts=st and st.gear and st.gear.giftUses
    return tonumber(counts and counts[tostring(v.id)]) or 0
end
local function pool(v,n)
    local p=v.personalizationdroptype
    if p[1]==0 and n>=p[2] and n<=p[3] then return p[4] end
    return v.content
end
function M.preview(id,st)
    local v,reason=M.entry(id)
    if not v then return nil,reason end
    local pack=id>=80900001 and id<=80903174 and require("hero_scrolls").cfg.packs[id]
    local nextUse=used(st,v)+1
    local g=D.group(pack and pack.group or pool(v,nextUse))
    local info={cfg=v,rows={},choice=v.type==2,limit=math.min(C.limit,v.usemaxnum>0 and v.usemaxnum or C.limit),
        blocked=special(v),fixed=0,random=0}
    if pack then info.volume=pack.volume;info.limit=math.min(info.limit,100) end
    if id==210015 then info.batch=true;info.limit=1 end
    if v.personalizationdroptype[1]==0 then
        -- 预览、抽取和实际开箱次数使用同一组，跨池时分两批确认。
        local last=v.personalizationdroptype[3]
        if nextUse<=last then info.limit=math.min(info.limit,last-nextUse+1) end
    end
    if not g then
        info.blocked=info.blocked or "当前活动奖励未开放"
        return info
    end
    local src=g.fallingContent>0 and D.content(g.fallingContent) or g
    for i,list in ipairs({src.commonFixedFalling,src.fixedFalling,src.commonRandomFalling,src.randomFalling}) do
        local rand=i>2
        local pos=rand and 3 or 2
        for _,r in ipairs(list) do
            local key=C.gear[r[pos]] or r[pos]
            local item=R.item(key)
            local row={itemId=key,count=r[pos+1],level=r[1]==3 and r[pos+2] or nil,random=rand}
            if pack then
                local card=require("hero_scrolls").byItem[key]
                assert(card and card.volume==pack.volume,"绘卷包与图集不符")
            elseif C.confirm[id] and C.confirm[id][1]==12 and not require("hero_rift_config").huntCards[key] then
                info.blocked="对应绘章活动未开放"
            elseif item.type==9 then
                row.kind="power"
                if id==462 then
                    local entry=require("hero_forge_config").pool[key]
                    assert(entry and entry.level==row.level,"太古自选池不一致")
                end
            elseif item.type==5 and not require("hero_gear").item(key) then info.blocked="缺少装备配置"
            elseif item.type==33 then
                local card=assert(C.cards[key],"缺少期限奖励")
                info.days=card[2]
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
        local n=used(st,v)
        if v.reGuarantee>0 and n>=v.guarantee then
            return v.reGuarantee-(n-v.guarantee)%v.reGuarantee,v.reGuaranteeItem
        end
        return v.guarantee-n%v.guarantee,v.guaranteeitem
    end
end

function M.reason(st,info,day)
    if info.blocked then return info.blocked end
    local r=st.gear and st.gear.rift
    if not r then return "请先进入征战" end
    if r.active then return "请先完成当前秘境对局" end
    if info.volume then
        local scrolls=require("hero_scrolls")
        if info.volume>scrolls.availability(st,day) then return scrolls.lockText(info.volume) end
    end
    local age=require("hero_rift").dayNumber(day)-tonumber(r.first)+1
    if age<info.cfg.openDay then return "第"..info.cfg.openDay.."天开放，还需 "..(info.cfg.openDay-age).." 天" end
end

-- 只在领完时扣整箱。批次游标、首批等级、发奖和随机流随同一次 compose 保存。
function M.batch(st,info)
    local cursor=st.gear.spiritGift
    local offset=cursor and cursor.offset or 0
    local free=M.space(st)
    return offset,math.min(free,#info.rows-offset)
end
function M.validate(st)
    local cursor=st.gear.spiritGift
    if cursor then
        local info=assert(M.preview(210015))
        assert(R.balance(st,210015)>0 and math.type(cursor.offset)=="integer" and cursor.offset>0
            and cursor.offset<#info.rows and math.type(cursor.level)=="integer" and cursor.level>0,"整套器灵领取记录无效")
    end
    for _,card in ipairs(st.privilegeCards or {}) do
        assert(math.type(card.id)=="integer" and math.type(card.expireTime)=="integer" and card.expireTime>=0,"特权有效期无效")
    end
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
        local left,target=M.remaining(st,v)
        local start=used(st,v)
        for i=1,n do
            if left==1 then
                -- 热更描述按 totalUsedNum % guarantee 计数，提前命中不重置。
                add({itemId=target,count=1},1)
                left=v.reGuarantee>0 and v.reGuarantee or v.guarantee
                if v.reGuarantee>0 then target=v.reGuaranteeItem end
            else
                local rolled
                rolled,st.random.gift=D.randomized({pool(v,start+i)},st.actor.profession,st.random.gift,1)
                assert(#rolled>0,"该礼包未配置有效奖励")
                for _,row in ipairs(rolled) do add(row,1) end
                if left then left=left-1 end
            end
        end
        if M.tracksUses(v) then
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
        for i,uid in ipairs(award.powerIds) do
            out.powerIds[#out.powerIds+1]=uid
            if st.powers.list[#st.powers.list-n+i].mutation then
                out.starred=out.starred or {}
                out.starred[uid]=true
            end
        end
        row.kind,row.level="power",lv
    elseif item.type==33 then
        local card,days=table.unpack(assert(C.cards[id]))
        local nowSec=now//1000
        local cards=st.privilegeCards or {}
        local existing
        for _,c in ipairs(cards) do if c.id==card then existing=c;break end end
        assert(not existing or existing.expireTime~=0,"已永久生效，无需续期")
        if not existing then existing={id=card,expireTime=nowSec};cards[#cards+1]=existing end
        existing.expireTime=math.max(nowSec,existing.expireTime)+days*n*86400
        st.privilegeCards=cards
        out.cardDays,out.expires=days*n,existing.expireTime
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
    local info=assert(M.preview(req.id,st))
    local reason=M.reason(st,info,req.day)
    assert(not reason,reason)
    local v=info.cfg
    local held=R.balance(st,v.id)
    assert(held==req.held,"库存已变化，请重新打开")
    local n,chosen=selection(info,req)
    assert(n<=held,"礼包数量不足")
    if info.volume then
        local out=require("hero_scrolls").apply(st,{op="open",id=v.id,day=req.day,count=n},change)
        out.spent,out.giftId={[v.id]=n},v.id
        return out
    end
    local spent={[v.id]=n}
    if info.batch then
        local offset,take=M.batch(st,info)
        assert(take>0,"器灵背包已满，请先分解")
        assert((req.offset or 0)==offset and (not req.take or req.take==take),"领取进度已变化，请重新打开")
        local cursor=st.gear.spiritGift or {level=require("hero_rift_config").floors[math.max(1,st.gear.rift.normal)].powerLevel}
        chosen={}
        for i=offset+1,offset+take do
            local row=info.rows[i]
            assert(row.kind=="power" and row.count==1,"整套器灵配置无效")
            row.level=cursor.level
            chosen[#chosen+1]=row
        end
        cursor.offset=offset+take
        if cursor.offset<#info.rows then
            st.gear.spiritGift=cursor
            spent[v.id]=nil
        else st.gear.spiritGift=nil end
    end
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
