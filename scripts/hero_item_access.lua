-- 来源只读，首通复用掉落解析，不消耗随机数或创建玩法存档。
local stages=require("hero_gear_sources")
local drops=require("hero_drops")
local resources=require("hero_resources")
local rules=require("hero_resources_config").rules
local view=require("hero_reward_view")
local M={}
local rewardsByJob={}

-- 由首通表生成每个组的连续关卡区间，按职业只解析一次每个固定奖励组。
local function nextFirstClear(job,first,id)
    local cache=rewardsByJob[job] or {}
    rewardsByJob[job]=cache
    local best
    for group,spans in pairs(stages) do
        if spans[#spans]>=first then
            local items=cache[group]
            if not items then
                items={}
                for _,grant in ipairs(drops.fixed({group},job)) do
                    if grant.count>0 then items[grant.itemId]=true end
                end
                cache[group]=items
            end
            if items[id] then
                local lo,hi=1,#spans//2
                while lo<hi do
                    local mid=(lo+hi)//2
                    if spans[mid*2]<first then lo=mid+1 else hi=mid end
                end
                local nextStage=math.max(first,spans[lo*2-1])
                if not best or nextStage<best then best=nextStage end
            end
        end
    end
    return best
end

-- 大型副本表只保留正式结算的材料反查结果，避免点击时加载全部关卡和掉落池。
-- 依次对应 hero_rift_loot、hero_abyss、hero_arena、hero_tower、hero_library、
-- hero_invasion、hero_pasture、hero_fund。宝箱内容不冒充直接掉落。
local channels={}
local function channel(page,name,action,ids)
    for _,id in ipairs(ids) do
        local list=channels[id] or {}
        channels[id]=list
        list[#list+1]={name=name,action=action,page=page}
    end
end
channel("power","洞府·器灵","分解器灵",{120,121})
channel("power","洞府·器灵","分解十一品器灵",{1903})
channel("marks","洞府·铭印","分解铭印",{2000006})
channel("marks","洞府·铭印","强化高品质铭印",{375})
channel("powerTrain","洞府·器灵","洗炼或铸造",{374})
channel("summon","符文召唤","金锭购买符卷",{100})
channel("normal","普通秘境","挑战掉落",{105,120,123,238,239,240,242,248})
channel("season","蚀梦秘境","挑战掉落",{105,120,121,123,238,239,240,242,360,361,2000006})
channel("abyss","归墟深渊","首通奖励",{239,240,242,2000006})
channel("greed","贪婪深渊","击破宝箱",{121,242,2000006,2007511,2007512,2009000,2009002,2009003})
channel("normal","普通秘境","免费钥匙",{116})
channel("season","蚀梦秘境","免费钥匙",{2000001})
channel("arena","封神擂台","挑战与排名",{101,105,108,109,111,115})
channel("arena","封神擂台","周榜前50名",{400100,400101,400102,400103})
channel("tower","玲珑塔","通关奖励",{100,101,102,103})
channel("crusade","首领讨伐","挑战今日首领",{103,105,106,107})
channel("invasion","天魔入侵","挑战与战绩",{103,105,106,107})
channel("pasture","灵兽牧场","通关与扫荡",{100,103})
channel("library","藏经楼","探索与回礼",{100,101,102,103,105,106,157,163,164,165,182,184,1604,1690})
channel("library","藏经楼","五阶以上神像",{1694})
channel("library","藏经楼","恢复或补充",{162})
channel("mount","洞府·坐骑","骑装分解",{1601,1602,1603,1606})
channel("palace","玉虚宫","每日免费领取",{184})
channel("palace","玉虚宫","恢复或补充",{183})
channel("petBook","灵宠图鉴","收集组合",{106})
channel("seek","灵宝寻宝","寻宝奖励",{158})
channel("seek","灵宝寻宝","五星残片转化",{159,160,170,202})
channel("story","封神之路","功课奖励",{100,103,105})
channel("challenge","秘境挑战","功课奖励",{103,105,116})
channel("daily","每日功课","领取奖励",{105,126})
channel("fund","成长基金","达标或激活",{100,103,105,106,107,110,111,116,119,121,131,133,134,143,144,145,146,147,148,156,157,158,176,184,207,216,217,240,242,1601,1603,1604,1606,1692,2000001,2000006,2007501,2007502,2007503})

-- 主线任务页的固定奖励按最后一次发放的游标索引，避免在点图标时读取四万行任务。
local lastTask={[100]=131,[10112]=130,[101]=39712,[102]=2,[103]=39711,[106]=32,
    [108]=52,[116]=271,[125]=48,[163]=37,[301002]=357,[6005]=33}
local catalog={}
local function index(job)
    if catalog[job] then return catalog[job] end
    local result={}
    local function add(id,page,name,action)
        local row=result[id] or {}
        result[id]=row
        row[page]=row[page] or {page=page,name=name,action=action}
    end
    local function group(n,page,name,action)
        for _,reward in ipairs(drops.previewGroup(n,job,0)) do
            if not reward.power then add(reward.id,page,name,action) end
        end
    end
    for _,row in ipairs(require("hero_weekly_config").rows) do
        group(row.free,"weekly","每周赏赐","功课积分")
    end
    for _,row in ipairs(require("hero_weekly_config").rows) do
        group(row.advanced,"weekly","每周赏赐","进阶赏赐")
    end
    for _,n in ipairs(require("hero_attendance_config").groups) do group(n,"attendance","签到","累计登录") end
    for _,row in ipairs(require("hero_seven_config").rows) do group(row.group,"seven","七日目标","任务或礼包") end
    for _,row in ipairs(require("hero_arrival_config").rows) do group(row.group,"arrival","神器降临","活动奖励") end
    for _,row in ipairs(require("hero_encounter_config").rows) do
        for _,g in ipairs(drops.previewGroup(row.group,job,0)) do
            if g.id~=row.replace then add(g.id,"encounter","遗物奇遇","任务或礼包") end
        end
    end
    local pool=require("hero_progress_config").draw
    for _,n in ipairs({pool.group,pool.guaranteed}) do group(n,"alchemy","丹炉祈珍","随机获得") end
    for _,row in ipairs(require("hero_duobao_config").relics) do add(row.material,"duobao","多宝殿","天工神心兑换") end
    for _,row in pairs(require("hero_forge_config").shop) do
        if row.randomSpirit==0 then add(row.reward,"riftShop","秘境商店","太古精华兑换") end
    end
    for _,row in pairs(require("hero_rift_config").hunts) do add(row.trophy,"hunt","秘境狩猎","击败对应猎物") end
    catalog[job]=result
    return result
end

-- 每行对应一处实际调用 gameShowAd 的功能。点击仅导航，播放仍须点击玩法自己的按钮。
local videos={
    {"buffs","征战","广告增益"},{"speed","征战","三倍加速"},
    {"summon","符文召唤","免费召唤"},{"pet","灵宠招募","免费刷新"},
    {"manual","封神秘典","看广告激活"},{"alchemy","丹炉祈珍","免费祈珍"},
    {"world","天命等级","减少时间"},{"library","藏经楼","补充寻幽镜"},
    {"palace","玉虚宫","免费领取"},{"pasture","灵兽牧场","增加扫荡"},
    {"invasion","天魔入侵","增加挑战"},{"rift","器灵秘境","免费钥匙"},
    {"riftAuto","器灵秘境","自动挑战"},{"vault","蚀梦秘境","宝阁解锁"},
}
-- 有日限、使用顺序或激活期的入口沿用玩法的当前状态，不触发播放或领奖。
local function videoAction(st,r,day,now)
    local key,label=r[1],r[3]
    local g=st.gear
    local left
    if key=="world" then
        if not g.endsAt or g.endsAt<=now then return "升级中可减时" end
        if require("hero_gear").worldCharges(g,now)==0 then return "等待充能" end
    elseif key=="summon" then
        local d=require("hero_rune").daily(st,day)
        local p=require("hero_rune_config").pool
        left=math.min(p.adTime-d.ad,p.limit-d.used)
    elseif key=="pet" then
        left=require("hero_companions").refreshInfo(st,now//1000).left
    elseif key=="alchemy" then
        local v=require("hero_progress").drawView(st,day)
        left=math.min(v.ads,v.left)
    elseif key=="pasture" then
        local v=require("hero_pasture").view(st,day)
        if not v.passed then return "通关后加扫荡" end
        left=v.adLeft
    elseif key=="invasion" then
        local v=require("hero_invasion").view(st,day)
        if v.used==0 then return "挑战后加次数" end
        if not v.video then return "今日已用完" end
    elseif key=="library" and g.library then
        left=require("hero_library").ads(g.library,now//1000)
    elseif key=="palace" and g.yuxu then
        local rule=require("hero_yuxu").rule
        left=rule.freeLimit-(g.yuxu.day==(now//1000+28800)//86400 and g.yuxu.ads or 0)
    elseif key=="riftAuto" and g.rift and require("hero_rift_auto").remaining(g.rift,now)>0 then
        return "自动已激活"
    elseif key=="rift" and g.rift and g.rift.day==require("hero_rift").dayNumber(day) then
        left=require("hero_rift_config").season[1].adLimit-g.rift.extra-(g.rift.normalUsed or 0)
    end
    if left and left<=0 then return "今日已用完" end
    return label
end
-- 精魄的签到是周期奖励，七日礼包只可兑换一次。静态目录不包含本号的领取状态。
local function essenceActivity(state,item,page)
    if not state.activity then return end
    if page=="attendance" then
        local activity=require("hero_activity")
        for i,row in ipairs(activity.calendar(state)) do
            if row.status~="claimed" then
                for _,grant in ipairs(activity.rewards(state,row)) do
                    if grant.itemId==item.id then
                        local label=({ready="可领",makeup="补签"})[row.status] or "第"..i.."天"
                        item.routes[#item.routes+1]={page=page,name="签到·"..label}
                        return
                    end
                end
            end
        end
    else
        local seven=require("hero_seven")
        if not seven.visible(state) then return end
        for _,row in ipairs(seven.cfg.rows) do
            if row.cost and not seven.claimed(state,row) then
                for _,grant in ipairs(seven.grants(row)) do
                    if grant.itemId==item.id then
                        item.routes[#item.routes+1]={page=page,name="七日礼包",giftDay=row.day,
                            action=row.cost>0 and row.cost.."券兑换" or "免费领取"}
                        return
                    end
                end
            end
        end
    end
end
local function supplement(state,item,bestLayer)
    local id=item.id
    local function add(page,name,action,video)
        item.routes[#item.routes+1]={page=page,name=name,action=action,video=video}
    end
    if id==require("hero_coupon_config").id then
        item.description="看完一次激励视频得"..require("data").global.adCouponPerWatch..
            "张广告券。\n在线达标也可领券，每天最多 7 张。"
        add("online","在线奖励","累计在线领取")
        local clock=require("hero_gear_battle")
        local day,now=clock.day(),clock.now()
        for _,r in ipairs(videos) do
            if r[1]~="manual" or tonumber(state.manual and state.manual.level or 0)==0 then
                add(r[1],r[2],videoAction(state,r,day,now),true)
            end
        end
        return
    end
    if lastTask[id] and (tonumber(state.gear.taskIndex) or 1)<=lastTask[id] then
        item.routes[#item.routes+1]={page="battle",name="主线任务",action="完成任务领奖",stage=true}
    end
    local bag=require("hero_warehouse")
    local day=require("hero_gear_battle").day()
    local gift=bag.findGift and bag.findGift(state,id,day)
    if gift then
        item.routes[#item.routes+1]={page="gift",name="仓库礼包",action="查看可用礼包",gift=gift}
    end
    local library=require("hero_library")
    if library.token(id) and id==library.shrineToken(state) then
        add("library","藏经楼","神像参悟领取")
    end
    if item.rune then add("summon","符文召唤",item.runeGrade==0 and "重复符文转化" or "随机召唤") end
    if item.pet and require("hero_companions").eligible[id] then add("pet","灵宠招募","招募同名灵宠") end
    if id>=301001 and id<=312020 then
        local level=id%1000
        if level>1 then add("equipmentGems","装备宝石","低级宝石合成") end
        if level<=4 then add("normal","普通秘境","挑战掉落") end
        if level<=3 or level==5 or level==6 then add("season","蚀梦秘境","挑战掉落") end
    end
    if id==1610 and not (state.gear.mount and state.gear.mount.claimed==1) then
        add("mount","洞府·坐骑","首次领取")
    end
    if id==1611 then
        local album=require("hero_scrolls")
        local _,_,nextRow=album.huntStatus(state)
        add("huntRewards","狩猎绘章",nextRow and "每集齐3组领取" or "已全部领取")
    end
    if bag.recipe(id) then add("compose","仓库","前往合成") end
    for _,row in ipairs(channels[id] or {}) do
        if row.page~="fund" or require("hero_activity").fund then add(row.page,row.name,row.action) end
    end
    local extra=index(state.actor.profession)[id] or {}
    for _,page in ipairs({"riftShop","hunt","duobao","alchemy","weekly","attendance","seven","arrival","encounter"}) do
        local row=extra[page]
        if row and id==107 and (page=="attendance" or page=="seven") then
            essenceActivity(state,item,page)
        elseif row and (page~="seven" or require("hero_seven").visible(state))
            and (page~="arrival" or require("hero_arrival").visible(state))
            and (page~="encounter" or require("hero_encounter").visible(state)) then add(row.page,row.name,row.action) end
    end
    -- 每日免费礼包会随领取变化，不能放入按职业共用的静态来源缓存。
    local shop=require("hero_coupon_shop")
    local row=shop.forItem(state,id,day,bestLayer)
    if row then
        add("treasure",row.giftGroup and "藏宝阁·限购礼包" or "藏宝阁",row.numerator==0 and "每日免费" or "广告券兑换")
    end
    if shop.goldForItem(id) then
        item.routes[#item.routes+1]={page="treasure",name="藏宝阁·金锭",action="金锭购买",shopGold=true}
    end
end

-- 缺石时把当下可以免费领取的来源放在挑战和兑换前面。
local function energyRewards(state,list)
    if not state.activity or not require("hero_progress").activityUnlocked(state) then return end
    local activity=require("hero_activity")
    local ready=false
    for _,row in ipairs(activity.calendar(state)) do
        if row.status=="ready" then
            for _,v in ipairs(activity.rewards(state,row)) do
                if v.itemId==rules.energyItemId then ready=true;break end
            end
        end
        if ready then break end
    end
    if require("hero_online").view(state.activity).red then
        table.insert(list,1,{name="在线奖励·可领",action="领取封神石",page="online"})
    end
    if not ready then return end
    for i,row in ipairs(list) do
        if row.page=="attendance" then
            row.name="签到·可领"
            table.insert(list,1,table.remove(list,i))
            return
        end
    end
end

local function hasQuota(row)
    return row.limit and row.total<row.limit
end
function M.essenceAvailable(state)
    for _,row in ipairs(require("hero_campaign_drops").preview(state,require("hero_gear_battle").day())) do
        if row.id==107 then return hasQuota(row) end
    end
    return false
end

function M.get(state,id,bestLayer)
    local item=view.describe(id)
    item.amount=resources.balance(state,id)
    item.routes={}
    local g=state.gear
    if g then
        supplement(state,item,bestLayer)
        if id==rules.energyItemId then energyRewards(state,item.routes) end
        if id==require("hero_coupon_config").id then return item end
        if id==rules.crystalItemId then
            item.routes[#item.routes+1]={name="主线战斗",action="装备分解",page="pendingGear"}
        end
        local stage=nextFirstClear(state.actor.profession,g.cleared+1,id)
        if stage then
            item.routes[#item.routes+1]={name="主线战斗",action=require("hero_campaign").label(stage).." 首通",page="battle",stage=stage}
        end
        for _,drop in ipairs(require("hero_campaign_drops_config").items) do
            if id==drop.id then
                local day=require("hero_gear_battle").day()
                for _,row in ipairs(require("hero_campaign_drops").preview(state,day)) do
                    if row.id==id then
                        local hint=row.limit and ("今日 "..row.total.."/"..row.limit) or (require("hero_campaign").label(row.stage).." 起")
                        local route={name="主线额外掉落",action=hint,page="battle",stage=row.stage}
                        if id==107 then
                            -- 首宠开放早于首领。只推荐今天还能打到精魄的主线。
                            route.essenceDrop=true
                            if hasQuota(row) then
                                local first=item.routes[1]
                                table.insert(item.routes,first and first.page=="crusade" and 2 or 1,route)
                            end
                        else
                            item.routes[#item.routes+1]=route
                        end
                        break
                    end
                end
                break
            end
        end
    end
    return item
end
return M
