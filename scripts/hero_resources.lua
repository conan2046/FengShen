-- 战斗资源账本。每次生成独立候选值，调用方与角色、掉落、任务一起持久化成功后再发布。
local config=require("hero_resources_config")
local unavailable=require("hero_drop_config").unavailable
local rules=config.rules
---@class HeroResourceLedger
local M={}
local MAX=9007199254740991

---@return integer
local function checked(n)
    assert(type(n)=="number" and n>=0 and n<=MAX and math.tointeger(n),"资源数量超出安全整数范围")
    return (assert(math.tointeger(n)))
end

local function product(a,b)
    if b~=0 then assert(a<=MAX//b,"资源乘积溢出") end
    return a*b
end

local function validDay(day)
    assert(type(day)=="string" and day:match("^%d%d%d%d%-%d%d%-%d%d$"),"无效结算日期")
    local y,m,d=tonumber(day:sub(1,4)),tonumber(day:sub(6,7)),tonumber(day:sub(9))
    local leap=y%4==0 and (y%100~=0 or y%400==0)
    ---@cast m integer
    ---@type table<number, integer>
    local days={31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31}
    assert(y>0 and days[m] and d>0 and d<=days[m],"无效日历日期")
end

local function copy(t)
    local result={}
    for k,v in pairs(t) do result[k]=v end
    return result
end

local function copyTree(t)
    local result={}
    for k,v in pairs(t) do result[k]=type(v)=="table" and copyTree(v) or v end
    return result
end

local itemById=require("hero_config_pages")(config.pages)
local artById=require("hero_item_art_config")
local displayItems={}
local coupon=require("hero_coupon_config")
displayItems[coupon.id]={nameCN="广告券",quality=4,type=2,icon=201,displayDesc="累计在线达标或完整观看激励视频可获得。可兑换永久称号、藏宝阁道具，激活基金超值奖励或解锁每周进阶赏赐。"}
-- 下架的职业道具及无用途奖励只保留旧档余额。
function M.retiredItem(id)
    if unavailable[id] then return true end
    local ranges=config.retired
    local lo,hi=1,#ranges
    while lo<=hi do
        local mid=(lo+hi)//2
        local r=ranges[mid]
        if id<r[1] then hi=mid-1
        elseif id>r[2] then lo=mid+1
        else return true end
    end
    return false
end

function M.item(id)
    if displayItems[id] then return displayItems[id] end
    if type(id)=="number" and id>=301001 and id<=312020 then
        local spec,level,source=require("equipment_icons").GemInfo(id)
        if spec then
            local base=assert(itemById(source),"缺少宝石源物品")
            assert(base.type==8 and (id==source or not itemById(id)),"宝石编号冲突")
            local gem=copy(base)
            gem.icon,gem.gemSlot,gem.gemLevel,gem.gemSource=id,spec.slot,level,source
            gem.name="gem_"..spec.slot.."_"..level
            gem.nameCN=level.."级"..spec.part.."宝石"
            gem.displayDesc=require("hero_gems").effect(id).."\n仅可镶嵌在"..spec.part.."上。"
            displayItems[id]=gem
            return gem
        end
    end
    local item=itemById(id)
    assert(item,"未知源物品")
    if item.type==12 then
        local relic=require("hero_relic_config").items[id]
        if relic then
            item=copy(item)
            item.relicFragment=true
            item.icon="relic:"..id
            item.nameCN=relic.nameCN.."残片"
            item.displayDesc="用于合成"..relic.nameCN.."和升星，五星后转为同品质灵宝精华。"
            displayItems[id]=item
            return item
        end
    end
    if id==453 or id==452 then
        item=copy(item)
        item.nameCN="新春月卡"
        item.icon=artById[id].icon
        item.displayDesc=(id==453 and "在洞府仓库开启" or "获得后立即生效").."，增加 "..require("hero_gift_config").cards[452][2].." 天月卡时长。已有月卡可叠加时长。"
        displayItems[id]=item
        return item
    end
    if id>=80900001 and id<=80903174 then
        local name,desc,icon=require("hero_scrolls").describe(id)
        if name then
            item=copy(item)
            item.nameCN,item.displayDesc,item.icon=name,desc,icon
            displayItems[id]=item
            return item
        end
    end
    if item.type==26 then
        local library=require("hero_library")
        local sage=library.token(id)
        if sage then
            item=copy(item)
            item.nameCN=sage.name.."信物"
            item.icon="image/hero_yuxu/"..library.book(sage)..".png"
            item.displayDesc="集齐 "..sage.unlock[3].." 枚可在藏经楼邀约"..sage.name.."。"
            for _,gift in ipairs(sage.gifts) do
                if gift[1]==id then item.displayDesc=item.displayDesc.."结缘后赠送每枚增加 "..gift[2].." 好感。" end
            end
            if sage.special[1]==36 then item.displayDesc=item.displayDesc.."邀约后每天可领一个红包。" end
            displayItems[id]=item
            return item
        end
    end
    local art=artById[id]
    if not art and (item.type==3 or item.type==22) and item.nameCN=="" then
        local gifts=require("hero_gift_config")
        if gifts.names[id] then
            item=copy(item)
            item.nameCN=gifts.names[id]
            local choice=gifts.items[id].type==2
            item.icon=artById[choice and 139 or 246].icon
            item.displayDesc=choice and "在洞府仓库中选择一项奖励。" or "在洞府仓库中开启，领取对应奖励。"
            displayItems[id]=item
            return item
        end
    end
    if item.type==34 then
        local mount=require("hero_mount").items[id]
        if mount then
            item=copy(item)
            item.nameCN,item.quality,item.mount=mount.nameCN,mount.quality,mount.id
            item.displayDesc="在洞府的仙乘阁激活"..mount.nameCN.."，获得永久收集属性。"
            if id==1611 then item.displayDesc="狩猎绘章每集齐 3 组可领 1 枚。在洞府的仙乘阁激活和升星。" end
            displayItems[id]=item
            return item
        end
    end
    if item.type==7 then
        local s=require("hero_companions").items[id]
        if s then
            item=copy(item)
            item.nameCN,item.pet=s.name,s
            item.displayDesc="可在洞府的灵宠阵位中选择主战或助战。"
            displayItems[id]=item
            return item
        end
    end
    if item.type==6 then
        local name,desc,rune,grade=require("hero_rune").item(id)
        if name then
            item=copy(item)
            item.nameCN,item.displayDesc,item.rune,item.runeGrade=name,desc,rune,grade
            displayItems[id]=item
            return item
        end
    end
    if item.type==9 then
        local spirit=require("hero_spirit").cfg.items[id]
        if spirit then
            item=copy(item)
            item.nameCN,item.quality=spirit.nameCN,spirit.quality
            item.spirit=spirit
            item.displayDesc=require("hero_spirit").description(spirit)
            displayItems[id]=item
            return item
        end
    end
    if art then
        item=copy(item)
        item.nameCN,item.icon,item.displayDesc=art.nameCN,art.icon,art.desc
        if id==116 then item.displayDesc="用于挑战器灵秘境的普通模式。"
        elseif id==2000001 then item.displayDesc="用于挑战器灵秘境的蚀梦模式。"
        elseif id==275 then item.nameCN,item.displayDesc="神器降临积分","在神器降临中累计积分可领取晶刺碎片，领奖不扣积分。"
        elseif id==278 then item.displayDesc="在仓库用100个晶刺碎片可合成1枚天魔晶刺。"
        elseif id==273 then item.displayDesc="在多宝殿用于修炼万灵幡，每修炼十级觉醒一阶。"
        elseif id==248 then
            local floor=require("hero_forge_config").rule[1].floor
            item.displayDesc="通关器灵秘境普通模式第"..floor.."层后，可在秘境商店兑换太古器灵。"
        elseif id==249 then item.nameCN,item.displayDesc="随机太古器灵","随机获得一件器灵秘境普通模式的太古器灵。"
        elseif id==462 then item.displayDesc="在洞府仓库选取一件器灵秘境普通模式的太古器灵，词条随机。"
        elseif id==361 then item.displayDesc="用于挑战归墟深渊中的贪婪深渊。"
        elseif item.type==2 and require("hero_rift_config").gifts[id] then
            local gift=require("hero_rift_config").gifts[id]
            local mode=gift.season==1 and "蚀梦" or "普通"
            local effect=item.displayDesc:gsub("^.-秘境守卫","守卫"):gsub("幽冥","器灵")
                :gsub("（%d+层开始可以使用，","（")
            item.displayDesc="器灵秘境"..mode.."模式第"..gift.level.."层起可用。\n"..effect
        end
        if item.displayDesc then
            if id==360 then item.displayDesc=item.displayDesc:gsub("绝境幽冥","归墟深渊") end
            item.displayDesc=item.displayDesc:gsub("幽冥秘境","器灵秘境")
            item.displayDesc=item.displayDesc:gsub("强化幽冥","强化器灵"):gsub("洗炼幽冥","洗炼器灵")
                :gsub("品质幽冥","品质器灵"):gsub("暗能","器灵"):gsub("威能","器灵")
        end
        displayItems[id]=item
    end
    return item
end

local function duplicate(state)
    local draft=copy(state)
    draft.items=copy(state.items)
    draft.manual=copy(state.manual)
    draft.sequence=copy(state.sequence)
    if state.mail then draft.mail=copy(state.mail) end
    draft.random=copy(state.random or {})
    if state.actor then draft.actor=copy(state.actor) end
    if state.realm then draft.realm=copy(state.realm) end
    if state.powers then draft.powers=copyTree(state.powers) end
    if state.progress then draft.progress=copyTree(state.progress) end
    if state.activity then draft.activity=copyTree(state.activity) end
    if state.gear then draft.gear=copyTree(state.gear) end
    if state.skills then draft.skills=copyTree(state.skills) end
    if state.relic then draft.relic=copyTree(state.relic) end
    if state.couponShop then draft.couponShop=copyTree(state.couponShop) end
    if state.companions then draft.companions=copyTree(state.companions) end
    if state.privilegeCards then draft.privilegeCards=copyTree(state.privilegeCards) end
    return draft
end

function M.fromProfession(job,day)
    local Origin=require("hero_origin")
    Origin.verify(job)
    local actor,items=Origin.create(job)
    local state=M.new(items,day)
    state.actor,state.version=actor,2
    return state
end

-- 新档由外部注入源角色的实际背包。禁止将旧封神物品编号直接传入。
function M.new(items,day,level)
    local state={version=1,killVersion=1,recycleVersion=1,paceVersion=1,items={},expPool=0,crystalPool=0,lastSkillAt=0,earnedXp=0,
        sequence={cast=0,batch=0,recycle=0,reward=0},random={},
        manual={level=level or 0,videoCount=(level or 0)>0 and config.activationVideoCount or 0,
            day=day,spent=0,xp=0,crystals=0,xpRest=0,crystalRest=0}}
    for id,count in pairs(items) do
        M.item(id)
        state.items[tostring(math.tointeger(id))]=checked(count)
    end
    return M.restore(state)
end

-- 保存物品键使用十进制字符串，防止 JSON 将稀疏数字键当数组。
local function validate(state)
    assert(state.killVersion==1,"未知击杀任务版本")
    assert(state.recycleVersion==1,"未知分解任务版本")
    assert(state.paceVersion==1,"未知任务节奏版本")
    if state.couponShop or state.sequence.couponShop then require("hero_coupon_shop").validate(state,validDay) end
    if state.realm then require("hero_realm").validate(state) end
    if state.version==2 then
        require("hero_origin").check(assert(state.actor,"缺少角色进度"))
    else
        assert(state.version==1 and state.actor==nil,"未知战斗资源版本")
    end
    if state.gear then
        require("hero_gear").validate(state)
        if state.gear.spiritGift or state.privilegeCards then require("hero_gifts").validate(state) end
        if state.gear.giftUses then
            for k,n in pairs(state.gear.giftUses) do
                local v=require("hero_gift_config").items[tonumber(k)]
                assert(v and require("hero_gifts").acceptsHistory(v) and k==tostring(v.id) and checked(n)>=0,"礼包使用记录无效")
            end
        end
        if state.gear.arenaWins~=nil then checked(state.gear.arenaWins) end
        if state.gear.duobao then require("hero_duobao").validate(state) end
        require("hero_main_task").validate(state.gear)
        if state.gear.gems or state.gear.gemCycle then require("hero_gems").validate(state) end
        if state.gear.wing then require("hero_wing").validate(state) end
        if state.gear.juling then require("hero_juling").validate(state.gear.juling) end
        if state.gear.mount then require("hero_mount").validate(state) end
        if state.gear.profile then require("hero_profile").validate(state.gear) end
        if state.gear.pasture then require("hero_pasture").validate(state.gear.pasture) end
        if state.gear.invasion then require("hero_invasion").validate(state.gear.invasion) end
        if state.gear.crusade then require("hero_crusade").validate(state.gear.crusade) end
        if state.gear.tower then require("hero_tower").validate(state) end
        if state.gear.yuxu then require("hero_yuxu").validate(state) end
        if state.gear.library then require("hero_library").validate(state) end
        if state.gear.scrolls then require("hero_scrolls").validate(state) end
        if state.gear.abyssFloor then require("hero_abyss").validate(state.gear.abyssFloor) end
        if state.gear.depths then require("hero_depths").validate(state.gear.depths) end
        local drops=state.gear.daily
        if drops then
            validDay(drops.day)
            for id,count in pairs(drops.counts) do
                local key=math.tointeger(tonumber(id))
                assert(key and tostring(key)==id,"战利品编号无效")
                if not M.retiredItem(key) then M.item(key) end
                checked(count)
            end
        end
    else assert(not state.sequence.gear,"装备段缺失") end
    if state.sequence.spirit then checked(state.sequence.spirit) end
    if state.companions or state.sequence.companions then require("hero_companions").validate(state) end
    if state.powers then
        require("hero_special").validate(state.powers,state.actor and state.actor.profession)
        require("hero_spirit").validate(state.powers)
    end
    if state.activity or state.sequence.activity then
        require("hero_activity").validate(state)
    end
    if state.progress then
        assert(state.actor and checked(state.sequence.progress)>0,"进度序号无效")
        require("hero_progress").validate(state.progress,validDay)
    else assert(state.sequence.progress==nil,"进度段缺失") end
    local hasLegacy,materials=false,nil
    for id,n in pairs(state.items) do
        local key=math.tointeger(tonumber(id))
        assert(key and tostring(key)==id,"无效源物品键")
        local item=not M.retiredItem(key) and M.item(key)
        checked(n)
        if n>0 and (key==158 or item and item.relicFragment) then
            materials=materials or {}
            materials[id]=key
        end
        if n>0 and key>=90100001 and key<=90500028 then hasLegacy=true end
    end
    for _,k in ipairs({"lastSkillAt","expPool","crystalPool","earnedXp"}) do checked(state[k]) end
    for _,k in ipairs({"cast","batch","recycle"}) do checked(state.sequence[k]) end
    checked(state.sequence.reward)
    if state.sequence.adCoupon~=nil then checked(state.sequence.adCoupon) end
    if state.sequence.compose~=nil then checked(state.sequence.compose) end
    for stream,seed in pairs(state.random) do
        assert(type(stream)=="string" and stream~="" and checked(seed)>0 and seed<=0xffffffff)
    end
    local m=state.manual
    for _,k in ipairs({"level","spent","xp","crystals","xpRest","crystalRest"}) do checked(m[k]) end
    validDay(m.day)
    assert(m.xpRest<10000 and m.crystalRest<10000)
    assert(m.level==0 or config.manual[m.level],"未知秘典等级")
    if m.videoCount~=nil then
        local count=checked(m.videoCount)
        assert(m.level>0 and count==config.activationVideoCount
            or m.level==0 and count<config.activationVideoCount,"封神秘典观看记录无效")
    end
    if state.skills or state.sequence.skills then require("hero_skill").validate(state) end
    if state.relic or state.sequence.relic then require("hero_relic").validate(state) end
    return hasLegacy,materials
end

local function normalize(restored,hasLegacy,materials)
    -- 只移动旧背包中的余额。原档保持不变，下次保存后不会重复合并。
    if materials then
        local relic=require("hero_relic")
        for key,id in pairs(materials) do
            relic.changeMaterial(restored,id,restored.items[key])
            restored.items[key]=nil
        end
    end
    restored.items["2029"]=nil
    local shop=restored.couponShop
    if shop and shop.weeklyCounts then shop.weeklyCounts["20"]=nil end
    -- 原档没有观看次数字段，已激活的等级和累计收益原样保留。
    local manual=restored.manual
    if manual.videoCount==nil then
        manual.videoCount=manual.level>0 and config.activationVideoCount or 0
    end
    if restored.powers and restored.powers.proficiency==nil then
        require("hero_spirit").restoreTraining(restored.powers)
    end
    if restored.gear and restored.gear.rift then require("hero_rift_marks").restore(restored) end
    if restored.gear then
        require("hero_profile").restore(restored.gear)
        if restored.gear.yuxu then require("hero_yuxu").restore(restored) end
        require("hero_auto").restore(restored.gear)
        local m=restored.gear.mount
        if hasLegacy or m and m.slots and not m.trinkets then require("hero_trinket").migrate(restored) end
    end
    return restored
end

function M.needsTaskMigration(state)
    return state.killVersion==nil or state.recycleVersion==nil or state.paceVersion==nil
end

function M.restore(state)
    if M.needsTaskMigration(state) then return M.restoreDecoded(duplicate(state)) end
    local hasLegacy,materials=validate(state)
    return normalize(duplicate(state),hasLegacy,materials)
end

-- 仅供存档层刚解码出的独立草稿使用。外部传入的状态仍由 restore 隔离。
function M.restoreDecoded(state)
    -- 旧档按原任务完成度只换算一次。先换算再校验，保留可领取和已领凭证。
    if state.killVersion==nil then
        if state.gear then require("hero_main_task").migrateKills(state.gear) end
        local daily=state.progress and state.progress.daily
        if daily then
            for _,key in ipairs({"6002","6003"}) do
                if daily.counts[key] then daily.counts[key]=checked(daily.counts[key])*10 end
            end
        end
        if state.realm then state.realm.kills=checked(state.realm.kills)*10 end
        state.killVersion=1
    end
    if state.recycleVersion==nil then
        if state.gear then require("hero_main_task").migrateRecycle(state.gear) end
        local daily=state.progress and state.progress.daily
        if daily and daily.counts["6004"] then
            local n=checked(daily.counts["6004"])
            assert(n<=20 and (not daily.claimed["6004"] or n==20),"旧每日分解进度无效")
            daily.counts["6004"]=math.min(n,require("hero_progress_config").goals[6004].target)
        end
        state.recycleVersion=1
    end
    if state.paceVersion==nil then
        if state.gear then require("hero_main_task").migratePace(state.gear) end
        if state.realm then require("hero_realm").migratePace(state.realm) end
        state.paceVersion=1
    end
    return normalize(state,validate(state))
end

function M.balance(state,id)
    local item=M.item(id)
    local key=tostring(math.tointeger(id))
    local n=state.items[key] or 0
    local x=state.relic
    if x and id==158 then return tonumber(n)+tonumber(x.sand) end
    if x and item.relicFragment and x.items[key] then return tonumber(n)+tonumber(x.items[key].pieces) end
    return n
end

local function change(state,id,delta)
    if delta>0 and state.gear and id>=90100001 and id<=90500028 and require("hero_trinket").cfg.items[id] then
        return require("hero_trinket").grant(state,id,delta)
    end
    local item=M.item(id)
    if id==158 or item.relicFragment then
        return require("hero_relic").changeMaterial(state,id,delta)
    end
    local key=tostring(math.tointeger(id))
    state.items[key]=checked((state.items[key] or 0)+delta)
    if id==rules.crystalItemId and delta>0 and state.gear then
        require("hero_main_task").record(state.gear,1,delta)
    end
end

-- sequence 是调用方按频道持久化的连续序号。重放不能清掉下一批新积累的池。
local owned={}
local function begin(state,kind,seq,owner)
    local current=state.sequence[kind] or 0
    if checked(seq)<=current then return nil end
    assert(seq==current+1,"结算序号不连续")
    local draft=owner==owned and state or duplicate(state)
    draft.sequence[kind]=seq
    return draft
end

local function refresh(draft,day)
    if draft.progress or (day and draft.gear and require("hero_progress").unlocked(draft)) then
        validDay(day)
        require("hero_progress").ensure(draft,day,change,M.balance)
    end
end

function M.companions(state,seq,request,old)
    local draft=begin(state,"companions",seq)
    if not draft then return state,{duplicate=true} end
    local kind=({buy=13,level=14,star=15})[request.action]
    if kind then
        local daily=draft.progress and draft.progress.daily
        refresh(draft,request.day or daily and daily.day or draft.manual.day)
    end
    local result=require("hero_companions").apply(draft,request,change,old)
    if kind then
        require("hero_main_task").record(draft.gear,kind,1)
        require("hero_progress").event(draft,{type=kind,count=result.levelsGained or 1},old)
    end
    return draft,result
end

function M.relic(state,seq,request)
    local draft=begin(state,"relic",seq)
    if not draft then return state,{duplicate=true} end
    validDay(request.day)
    local relic=require("hero_relic")
    local result=relic.apply(draft,request,change)
    relic.validate(draft)
    return draft,result
end

function M.spirit(state,seq,request)
    local draft=begin(state,"spirit",seq)
    if not draft then return state,{duplicate=true} end
    return draft,require("hero_spirit").apply(draft,request,change)
end

function M.compose(state,seq,request)
    local draft=begin(state,"compose",seq)
    if not draft then return state,{duplicate=true} end
    return draft,require("hero_warehouse").apply(draft,request,change)
end

---@param seq integer
---@param op 'read'|'claim'|'claimAll'|'delete'|'deleteRead'
---@param id string|nil
---@return table,table
function M.mail(state,seq,op,id)
    local draft=begin(state,"mail",seq)
    if not draft then return state,{duplicate=true} end
    return draft,require("hero_mail").apply(draft,op,id,change)
end

local function refreshManual(m,day)
    if day>m.day then
        m.day,m.xp,m.crystals,m.xpRest,m.crystalRest=day,0,0,0,0
    end
end

function M.activity(state,seq,request,bestLayer,pets)
    local draft=begin(state,"activity",seq)
    if not draft then return state,{duplicate=true} end
    validDay(request.day)
    assert(request.day==require("hero_gear_battle").day(),"日期已变更，请重新打开活动")
    refreshManual(draft.manual,request.day)
    return draft,require("hero_activity").apply(draft,request,change,M.balance,bestLayer,pets)
end

function M.recoverCoupon(state,order)
    local draft=begin(state,"couponRecovery",(state.sequence.couponRecovery or 0)+1)
    if order.kind=="shop" then
        return draft,{grants=require("hero_coupon_shop").recover(draft,order,change)}
    end
    assert(order.kind=="encounterExchange")
    local event=require("hero_encounter")
    local grants=event.grants(assert(event.byId[order.item]))
    change(draft,coupon.id,-order.cost)
    for _,g in ipairs(grants) do change(draft,g.itemId,g.count) end
    return draft,{grants=grants}
end

function M.couponShop(state,seq,request,bestLayer)
    local draft=begin(state,"couponShop",seq)
    if not draft then return state,{duplicate=true} end
    validDay(request.day)
    assert(request.day==require("hero_gear_battle").day(),"日期已变更，请重新打开藏宝阁")
    return draft,require("hero_coupon_shop").exchange(draft,request,change,bestLayer)
end

function M.skills(state,seq,request)
    local draft=begin(state,"skills",seq)
    if not draft then return state,{duplicate=true} end
    if request.action=="summon" then
        validDay(request.day)
        refresh(draft,request.day)
    end
    local result=require("hero_skill").apply(draft,request,change)
    if result.action=="summon" and draft.progress then
        require("hero_progress").event(draft,{type=16,count=#result.results,total=draft.skills.summon.total})
    end
    return draft,result
end

function M.progress(state,seq,request,pets)
    local draft=begin(state,"progress",seq)
    if not draft then return state,{duplicate=true} end
    validDay(request.day)
    return draft,require("hero_progress").apply(draft,request,change,M.balance,pets)
end

function M.cast(state,seq,now,grant,multiplier,modifier,day,owner)
    checked(now)
    assert(type(grant)=="boolean")
    local factor=math.max(1,checked(multiplier))
    if modifier==nil then modifier=0 end
    assert(type(modifier)=="number")
    checked(math.abs(modifier+0.0))
    local draft=begin(state,"cast",seq,owner)
    if not draft then return state,{duplicate=true,spent=0} end
    if state.lastSkillAt>0 and now-state.lastSkillAt<rules.commonCooldownMs then
        -- 只记本地请求序号，服务侧资源和冷却不动。
        return draft,{result=2,spent=0}
    end
    draft.lastSkillAt=now
    if not grant then return draft,{result=0,spent=0} end
    local cost=product(rules.costPerSkill,factor)
    if M.balance(state,rules.energyItemId)<cost then return draft,{result=1,spent=0} end
    local gain=checked(product(rules.expEnergy,factor)+modifier)
    draft.expPool=checked(draft.expPool+gain)
    if draft.gear and cost>0 then
        draft.gear.poolFactor=factor>1 and require("hero_auto").enabled(draft.gear) and factor or nil
    end
    draft.crystalPool=checked(draft.crystalPool+product(rules.crystalEnergy,factor))
    change(draft,rules.energyItemId,-cost)
    refresh(draft,day)
    if draft.gear and cost>0 then
        require("hero_realm").record(draft,7,cost)
        require("hero_arrival").record(draft,"stone",cost)
        require("hero_main_task").record(draft.gear,7,cost)
    end
    if draft.progress and cost>0 then require("hero_progress").event(draft,{type=7,count=cost}) end
    if draft.manual.level>0 then draft.manual.spent=checked(draft.manual.spent+cost) end
    return draft,{result=0,spent=cost}
end

local function extra(m,day,base,xp)
    local rule=config.manual[m.level]
    if not rule then return 0 end
    refreshManual(m,day)
    if base==0 then return 0 end
    local rest,key=xp and "xpRest" or "crystalRest",xp and "xp" or "crystals"
    local cap=xp and rule.expLimit or rule.crystalLimit
    local scaled=checked(product(base,xp and rule.exp or rule.crystal)+m[rest])
    local bonus=math.min(scaled//10000,math.max(0,checked(cap)-checked(m[key])))
    m[rest],m[key]=scaled%10000,checked(m[key]+bonus)
    return bonus
end

-- 同一批已确认的死亡同时推进三类任务，不受掉落资格、消耗倍率影响。
local function recordKills(draft,count)
    if draft.progress and draft.progress.daily then
        require("hero_progress").event(draft,{type=8,count=count})
    end
    if draft.gear then
        require("hero_realm").record(draft,8,count)
        require("hero_main_task").record(draft.gear,8,count)
    end
end

-- 调用方确认合法怪物批次或回收命令后各调一次。经验累计量仅对账，角色进度同步更新一次。
local function settlePool(draft,kind,day)
    validDay(day)
    assert(kind=="batch" or kind=="recycle","未支持的结算类型")
    refresh(draft,day)
    local xp=kind=="batch"
    local key=xp and "expPool" or "crystalPool"
    local base=draft[key]
    local bonus=extra(draft.manual,day,base,xp)
    local gained=checked(base+bonus)
    if xp then
        draft.earnedXp=checked(draft.earnedXp+gained)
        if draft.actor then draft.actor=require("hero_origin").gain(draft.actor,gained) end
    else change(draft,rules.crystalItemId,gained) end
    draft[key]=0
    local multiplier
    if xp and draft.gear then multiplier,draft.gear.poolFactor=draft.gear.poolFactor,nil end
    return {base=base,bonus=bonus,gained=gained,multiplier=multiplier}
end

function M.settle(state,kind,seq,day,monsterCount)
    assert(not state.gear,"主线池随击杀或装备操作一起结算")
    local draft=begin(state,kind,seq)
    if not draft then return state,{duplicate=true,gained=0} end
    local result=settlePool(draft,kind,day)
    if kind=="batch" then recordKills(draft,monsterCount) end
    return draft,result
end

-- 器灵 UID 只在当前账号独立实例表内递增，装备及普通背包不共用此编号。
local function grantPower(draft,row,plan,job,ids)
    local spec=assert(plan.power,"缺少器灵结算上下文")
    local special=require("hero_special")
    local id=special.resolve(row.itemId,job)
    local slot=special.power(id).slot
    local level=require("hero_spirit").level(draft,slot)
    if level==0 and spec.slots then level=spec.slots[slot] or 0 end
    assert(checked(row.count)<=10000,"器灵数量超出范围")
    local bag=draft.powers or {nextId=1,list={}}
    for _=1,row.count do
        local uid=bag.nextId
        local instance,seed=special.generate(id,row.level or spec.level,level,uid,spec.createdAt,
            draft.random[plan.stream],plan.mode=="rift" and plan.floor or nil)
        bag.nextId=checked(uid+1)
        bag.list[#bag.list+1]=instance
        ids[#ids+1]=uid
        draft.random[plan.stream]=seed
    end
    draft.powers=bag
    if draft.gear then require("hero_duobao").track(draft) end
    row.itemId=id
end

-- 局内背包只在副本上按击杀和开箱顺序重放，连器灵生成消耗的随机数也保持一致。
-- 由器灵秘境的 gear 事务调用，已校验的自选物品沿用正式入包、独立随机流和容量检查。
function M.grantKeySpirit(draft,id,level,createdAt,stream,count)
    stream=stream or "riftKeyBox"
    draft.random[stream]=draft.random[stream] or draft.random.gear
    local row={itemId=id,count=count or 1,level=level,kind="power"}
    local ids={}
    grantPower(draft,row,{stream=stream,power={level=level,createdAt=createdAt}},draft.actor.profession,ids)
    require("hero_spirit").checkBag(draft)
    return {grants={row},powerIds=ids,riftLevel=level}
end

function M.riftPreview(state,plan)
    local grants=require("hero_rift_loot").roll(M.restore(state),plan,grantPower,true)
    return {grants=grants,riftLevel=plan.floor.powerLevel,powerIds={}}
end

-- 仅供业务层已验资格的收支。装备实例等必须转交专用事务。
-- 业务入口负责提供对应随机流及其首次种子，重放使用已保存状态。
function M.reward(state,seq,plan)
    local draft=begin(state,"reward",seq)
    if not draft then return state,{duplicate=true} end
    assert(type(plan.ids)=="table" and #plan.ids>0,"缺少掉落组")
    local drops=require("hero_drops")
    refresh(draft,plan.day)
    local job=state.actor and state.actor.profession or plan.profession
    assert(not plan.profession or plan.profession==job,"结算职业冲突")
    for _,cost in ipairs(plan.costs or {}) do
        assert(checked(cost.count)>0,"成本无效")
        change(draft,cost.itemId,-cost.count)
    end
    local grants,ids
    if plan.mode=="rift" then
        grants,ids=require("hero_rift_loot").roll(draft,plan,grantPower)
    elseif plan.mode=="random" or plan.mode=="abyss" then
        assert(type(plan.stream)=="string" and plan.stream~="","缺少业务随机流")
        local seed=draft.random[plan.stream] or plan.seed
        grants,draft.random[plan.stream]=drops.randomized(plan.ids,job,seed,plan.season,plan.giftIndex)
    else
        assert(plan.mode=="fixed" and #plan.ids>0,"无效奖励方式")
        grants=drops.fixed(plan.ids,job,plan)
        if plan.firstSpirit then
            assert(#grants==1 and grants[1].count==1 and M.item(grants[1].itemId).type==9,"首件器灵配置异常")
            grants[1].kind="power"
            draft.random[plan.stream]=draft.random[plan.stream] or plan.seed
        end
    end
    ids=ids or {}
    for _,row in ipairs(grants) do
        if row.kind=="power" then
            if plan.mode~="rift" then grantPower(draft,row,plan,job,ids) end
        elseif plan.mode=="abyss" and require("hero_rift_config").marks[row.itemId] then
            require("hero_rift_marks").grant(draft,row,plan.stream)
        elseif row.markIds then
            assert(plan.mode=="rift","铭印结算来源无效")
        else
            assert(not row.kind or row.kind=="item","特殊掉落不能作为普通物品")
            local item=M.item(row.itemId)
            assert(plan.accepts and plan.accepts(row.itemId,item),"业务未支持该物品")
            change(draft,row.itemId,checked(row.count))
            if draft.progress then require("hero_progress").event(draft,{type=6,itemId=row.itemId,count=row.count}) end
        end
    end
    return draft,{grants=grants,powerIds=ids}
end

local function recycleGear(draft,day)
    require("hero_main_task").record(draft.gear,9,1)
    local result=settlePool(draft,"recycle",day)
    if draft.progress and draft.progress.daily then
        local progress=require("hero_progress")
        if result.gained>0 then
            progress.event(draft,{type=6,itemId=rules.crystalItemId,count=result.gained})
        end
        progress.event(draft,{type=9,count=1})
    end
    return result
end

local function advanceWorld(g,now)
    if g.endsAt and checked(now)>=g.endsAt then g.world,g.endsAt=g.world+1,nil end
end

-- 自动处理只接收实例编号，界面坐标不进入事务。每件仍有独立序号、任务与回收结算。
-- 只合并相邻分解，穿戴改变面板后先返回，下一轮按新装备继续比对。
function M.resolveDrops(draft,ids,now,day,pets,before,preview)
    local gear,auto=require("hero_gear"),require("hero_auto")
    local g=draft.gear
    local world=g.world
    local result={consumed=0,actions={}}
    validDay(day)
    local pending={}
    for _,item in ipairs(g.pending) do pending[item.id]=item end
    for i,id in ipairs(ids) do
        local item=pending[id]
        if item then
            local prepared,previewPower
            if type(preview)=="function" then
                if g.world==world then prepared,previewPower=preview(draft,item) end
            elseif i==1 then
                prepared=preview
            end
            local c,panel=gear.compare(draft,id,pets,before,prepared,previewPower)
            local action=auto.decision(g,c.new,c.worn,c.delta)
            if not action then
                result.manual={id=id,delta=c.delta}
                break
            end
            before=c.before
            advanceWorld(g,now)
            begin(draft,"gear",draft.sequence.gear+1,owned)
            local req={id=id,action=action,oldId=c.worn and c.worn.id,now=now}
            if gear.resolve(draft,req,c,pets) then recycleGear(draft,day) end
            pending[id]=nil
            table.insert(result.actions,{index=i,action=action,item=item})
            if action~="dismantle" then
                result.equipped=action
                -- 仅回传给战斗层，存档不包含面板。成功穿戴后无需再合成一次同样的属性。
                result.equippedPanel=panel
                result.consumed=i
                break
            end
        end
        result.consumed=i
    end
    return result
end

-- 独立序号保护重放。未完成保存前不可发布装备、随机状态、奖励或扣费。
function M.gear(state,seq,req,petState,owner)
    local draft=begin(state,"gear",seq,owner)
    if not draft then return state,{duplicate=true} end
    local gear=require("hero_gear")
    local op=req.action
    if op=="init" then
        gear.init(draft,req.seed)
        require("hero_rift").start(draft,draft.manual.day)
        return draft,{}
    end
    local g=assert(draft.gear)
    validDay(req.day)
    if op~="kill" or #req.monsters>0 then advanceWorld(g,req.now) end
    if op=="duobao" then
        return draft,require("hero_duobao").apply(draft,req,change)
    elseif op=="juling" then
        return draft,require("hero_juling").apply(g,req)
    elseif op=="gem" then
        return draft,require("hero_gems").apply(draft,req,change)
    elseif op=="rift" then
        if req.op=="challenge" then refresh(draft,req.day) end
        return require("hero_rift").apply(draft,req,change,petState)
    elseif op=="pasture" then
        return require("hero_pasture").apply(draft,req)
    elseif op=="crusade" then
        return require("hero_crusade").apply(draft,req,change)
    elseif op=="invasion" then
        return require("hero_invasion").apply(draft,req,change)
    elseif op=="tower" then
        return draft,require("hero_tower").apply(draft,req,change)
    elseif op=="yuxu" then
        return draft,require("hero_yuxu").apply(draft,req,change)
    elseif op=="library" then
        if req.op=="cell" or req.op=="gift" then refresh(draft,req.day) end
        return draft,require("hero_library").apply(draft,req,change)
    elseif op=="scrolls" then
        return draft,require("hero_scrolls").apply(draft,req,change)
    elseif op=="profile" then
        return draft,require("hero_profile").apply(g,req,draft,change)
    elseif op=="mount" then
        refresh(draft,req.day)
        return draft,require("hero_mount").apply(draft,req,change)
    elseif op=="wing" then
        refresh(draft,req.day)
        local result=require("hero_wing").apply(draft,req,change)
        require("hero_main_task").record(g,17,result.spent)
        return draft,result
    elseif op=="abyss" then
        return require("hero_abyss").apply(draft,req)
    elseif op=="depths" then
        return require("hero_depths").apply(draft,req,change)
    elseif op=="mainTask" then
        return require("hero_main_task").claim(draft,req,petState)
    elseif op=="autoSettings" then
        return draft,require("hero_auto").settings(g,req)
    elseif op=="autoRead" then
        if req.cost then
            assert(require("hero_auto").unreadCost(g,req.cost),"该消耗档位尚未解锁或已读")
            g.autoCostFlags=(g.autoCostFlags or 0)|(1<<req.cost)
        end
        if req.option then
            local auto=require("hero_auto")
            assert(auto.unread(g,req.option),"自动选项未开放或已读")
            g.autoFlags=(g.autoFlags or 0)|auto.flags[req.option]
        end
        if req.log then g.autoUnread=nil end
        return draft,{}
    elseif op=="autoFail" then
        return draft,require("hero_auto").fail(g,req)
    elseif op=="autoResolve" then
        if require("hero_auto").resolve(draft,req,petState) then return draft,recycleGear(draft,req.day) end
        return draft,{gained=0}
    elseif op=="realmClaim" or op=="realmPromote" then
        refresh(draft,req.day)
        return draft,require("hero_realm").apply(draft,req,change)
    elseif op=="start" then
        local campaign=require("hero_campaign")
        local stage=req.stage or g.cleared+1
        assert(stage==campaign.current(stage,g.cleared),"当前关卡尚未解锁")
        local done=campaign.progress(g,stage)
        local row=campaign.get(stage)
        local first=assert(gear.stage(stage))
        assert(first.chapter==row.chapter and first.sort==row.sort,"首通与房间顺序不符")
        if req.bossRoom then
            assert(req.bossRoom==row.boss and done==campaign.count(stage),"未解锁首领")
            if req.automatic then require("hero_auto").begin(g,stage) end
        end
        if g.jumpTo==stage then g.jumpTo=nil end
        if g.stage~=stage then g.replayRoom=nil end
        g.run,g.seen,g.stage,g.bossRoom=checked(g.run+1),{},stage,req.bossRoom
        return draft,{run=g.run}
    elseif op=="room" then
        local campaign=require("hero_campaign")
        assert(req.run==g.run and g.run>0 and req.stage==g.stage and not g.bossRoom,"普通房间场次不符")
        assert(req.room==campaign.progress(g,g.stage)+1 and req.room<=campaign.count(g.stage),"房间次序错误")
        if g.stage<=g.cleared then g.replayRoom=req.room
        else g.room,g.openingRoomDrop=req.room,nil end
        return draft,{room=req.room}
    elseif op=="upgrade" then
        assert(not req.level or req.level==g.world,"天命等级已变化")
        assert(not g.endsAt and gear.worlds[g.world+1],"无法升级世界")
        local row=gear.worlds[g.world]
        change(draft,row.cost[1],-row.cost[2])
        g.endsAt=checked(checked(req.now)+row.time*1000)
        return draft,{endsAt=g.endsAt}
    elseif op=="worldVideo" then
        assert(g.endsAt and req.level==g.world and req.endsAt==g.endsAt,"升级进度已变化，未扣充能")
        local cfg=require("hero_world_view_config")
        local remaining,nextAt=gear.worldCharges(g,req.now)
        assert(remaining>0,"充能不足")
        g.worldCharge={remaining=remaining-1,nextAt=nextAt>0 and nextAt or checked(req.now+cfg.recoverMinutes*60000)}
        g.endsAt=g.endsAt-cfg.reduceMinutes*60000
        if g.endsAt<=req.now then g.world,g.endsAt=g.world+1,nil end
        return draft,{world=g.world,endsAt=g.endsAt}
    elseif op=="speed" then
        assert(req.level==g.world and g.endsAt,"升级已结束")
        local cfg=require("hero_world_config")
        local count=checked(req.count)
        local unit=cfg.seconds*1000
        local need=(g.endsAt-req.now+unit-1)//unit
        assert(count>0 and count<=need,"加速数量已变化")
        assert(M.balance(draft,cfg.itemId)>=count,M.item(cfg.itemId).nameCN.."不足")
        change(draft,cfg.itemId,-count)
        if count==need then
            g.world,g.endsAt=g.world+1,nil
        else
            g.endsAt=g.endsAt-unit*count
        end
        return draft,{world=g.world,endsAt=g.endsAt}
    elseif op=="world" then
        return draft,{world=g.world}
    elseif op=="kill" then
        assert(not g.bossRoom,"首领房间不结算普通怪掉落")
        local count=#req.monsters
        if req.extraKills then count=count+gear.markExtraKills(g,req) end
        assert(count>0,"空击杀批次")
        -- 只有扩编怪倒下时，不清空经验池、不消耗掉落倍率或随机数。
        if #req.monsters==0 then
            refresh(draft,req.day)
            recordKills(draft,count)
            return draft,{gained=0,items={}}
        end
        local result=settlePool(draft,"batch",req.day)
        gear.kill(draft,req,result)
        recordKills(draft,count)
        for _=1,result.gained>0 and (result.multiplier or 1) or 0 do
            require("hero_campaign_drops").settle(draft,req,change,M.balance)
        end
        if req.delegate and req.delegate.enabled and not require("hero_auto").enabled(g) then
            local keep={}
            for _,item in ipairs(result.items) do
                local spec=gear.item(item.configId)
                if require("equipment").ShouldDismantle(req.delegate,item.level,spec.quality) then
                    local worn=g.worn[spec.slot]
                    gear.resolve(draft,{action="dismantle",id=item.id,oldId=worn and worn.id})
                    local amount=recycleGear(draft,req.day).gained
                    result.autoDismantled=(result.autoDismantled or 0)+1
                    result.crystals=(result.crystals or 0)+amount
                else keep[#keep+1]=item end
            end
            result.items=keep
        end
        return draft,result
    elseif op=="boss" then
        assert(req.run==g.run and g.run>0 and checked(req.stage)==g.stage,"首领场次不符")
        assert(g.bossRoom and req.bossRoom==g.bossRoom,"首领房间不符")
        if not g.seen.boss then
            g.seen.boss=1
            refresh(draft,req.day)
            recordKills(draft,1)
        end
        g.replayRoom=nil
        if g.autoBlocked==req.stage then g.autoBlocked=nil end
        if req.stage<=g.cleared then return draft,{grants={}} end
        assert(req.stage==g.cleared+1,"首通次序错误")
        local row=assert(gear.stage(req.stage),"未配置首通")
        local result
        draft,result=M.reward(draft,draft.sequence.reward+1,{mode="fixed",ids=row.first,
            day=req.day,accepts=function()return true end})
        draft.gear.cleared=req.stage
        draft.gear.room=nil
        if draft.relic then require("hero_relic").credit(draft,2) end
        return draft,result
    end
    if gear.resolve(draft,req,nil,petState) then return draft,recycleGear(draft,req.day) end
    return draft,{gained=0}
end
-- 队列内只操作本次解码的草稿，任一请求失败由外层丢弃整份草稿。
function M.applyCombat(draft,req,pets)
    if req.action=="cast" then
        return M.cast(draft,draft.sequence.cast+1,req.now,true,req.cost or 1,0,req.day,owned)
    end
    return M.gear(draft,draft.sequence.gear+1,req,pets,owned)
end
return M
