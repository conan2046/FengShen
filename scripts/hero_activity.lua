-- 功能预告按功能编号永久记录。七日签到按本号首次开放日起算，第三期循环。
local features=require("hero_forecast_config")
local sign=require("hero_attendance_config")
local skill=require("hero_skill_config")
local resources=require("hero_resources_config")
local progress=require("hero_progress")
local drops=require("hero_drops")
local date=require("hero_weekly").dayIndex
local Seven=require("hero_seven")
local Arrival=require("hero_arrival")
local Encounter=require("hero_encounter")
local Online=require("hero_online")
local M={sign=sign,fund=require("hero_fund")}

-- 预告读取入口条件，次数、材料、能否立即挑战不影响功能开放。兼容界面字符串档与领奖数字草稿。
local stages={arena="hero_arena",wing="hero_wing",pasture="hero_pasture",
    crusade="hero_crusade",rift="hero_rift",gem="hero_gems"}
local function tasks(st,target)
    local left=require("hero_main_task").remaining(st,target)
    return left==0,"再完成 "..left.." 条","主线任务","battle"
end
local function riftTask(st,page)
    if page=="normal" then return false,"器灵秘境","参与后回征战领奖",page end
    local rift=require("hero_rift")
    if not rift.unlocked(st) then
        local _,stage=rift.lockHint(st)
        return false,stage,"解锁器灵秘境","battle"
    end
    return false,"征战","领取秘境任务奖励","battle"
end
local function gate(st,row,bestLayer,today,petState)
    local key=row.gate
    local day=today or st.manual.day
    if key=="level" or key=="plan" or key=="peak" then
        local target=key=="peak" and skill.peak or skill.level
        return tonumber(st.actor.level)>=target,"角色 "..target.." 级","开启","battle"
    elseif key=="artifactTask" then
        local open,left,wait=Arrival.gate(st)
        if wait then
            return false,"第 "..skill.artifactDays.." 天",left>0 and "主线还差 "..left.." 条" or "开启",left>0 and "battle" or nil
        end
        if open then return true end
        return tasks(st,skill.artifactTask)
    elseif key=="runeTask" then
        local left=require("hero_rune").tasksRemaining(st)
        return left==0,"再完成 "..left.." 条","主线任务","battle"
    elseif key=="juling" then
        local array=require("hero_juling")
        return array.unlocked(st.gear),"通关征战",require("hero_campaign").label(array.unlockStage),"battle"
    elseif key=="tower" then
        local tower=require("hero_tower")
        return tower.unlocked(st,today),"注册第 "..tower.cfg.days.." 天","开启"
    elseif key=="pet" or key=="petBook" then
        local pets=require("pets")
        if not pets.Unlocked(bestLayer) then return false,"主线达到",require("hero_campaign").label(pets.config.unlockLayer),"battle" end
        if not require("hero_pet_roster").available(petState,st) then
            return false,"通关 2-3","领取主线首宠","battle"
        end
        if key=="pet" then return true end
        local claimed=st.companions and st.companions.claimed
        return claimed~=nil and next(claimed)~=nil,"领取任意一组","灵宠图鉴奖励","petBook"
    elseif stages[key] then
        local api=require(stages[key])
        local open=api.open or api.unlocked -- 宝石的 unlocked 判断单个孔位
        if open(st) then return true end
        local _,hint=(api.lockHint or api.hint)(st)
        if hint=="领取任务奖励" then return false,"已通关","请领取主线奖励","battle" end
        return false,hint,"并领取主线奖励","battle"
    elseif key=="library" or key=="yuxu" or key=="scrolls" then
        local api=require(key=="yuxu" and "hero_yuxu" or "hero_library")
        local days,count=api.rule.days,api.rule.tasks
        if key=="scrolls" then
            if require("hero_scrolls").availability(st,day)>0 then return true end
            days,count=api.rule.scrollDay,api.rule.scrollTasks
        elseif api.unlocked(st,day) then return true end
        local _,wait,left=require("hero_main_task").calendarGate(st,day,days,count)
        if wait>0 then return false,"第 "..days.." 天",left>0 and "主线还差 "..left.." 条" or "开启",left>0 and "battle" or nil end
        return tasks(st,count)
    elseif key=="mount" then
        local mount=require("hero_mount")
        if mount.open(st,day) then return true end
        local rule=mount.cfg.rules
        local age=st.gear.rift and require("hero_rift").seasonAge(st,day) or 0
        if age>=rule.days then return tasks(st,rule.tasks) end
        local left=require("hero_main_task").remaining(st,rule.tasks)
        return false,"第 "..rule.days.." 天",left>0 and "主线还差 "..left.." 条" or "开启",left>0 and "battle" or nil
    elseif key=="relic" then
        local relic=require("hero_relic")
        local title,hint,left=relic.lock(st)
        if not title then return true end
        return false,title,hint,left>0 and "battle" or nil
    elseif key=="spirit" or key=="forge" or key=="spiritMastery" then
        if key=="spirit" then
            local page=require("hero_rift").entryTask(st)
            if page then return riftTask(st,page) end
            if require("hero_spirit").open(st) then return true end
            return false,"金吒达到",skill.level.." 级","battle"
        end
        local forge=require("hero_forge")
        local mastery=key=="spiritMastery"
        local hint,reason=forge.hint(st,day,mastery)
        if not hint then
            if require("hero_spirit").open(st) then return true end
            return false,"请先解锁","器灵",require("hero_rift").entryTask(st) or "battle"
        end
        if reason=="day" then
            if mastery then
                local needFloor=(tonumber(st.gear.rift and st.gear.rift.normal) or 0)<forge.rule.needFloor
                return false,"器灵秘境","第"..forge.rule.skillDay.."天·普通"..forge.rule.needFloor.."层",needFloor and "normal" or nil
            end
            return false,"第 "..forge.rule.castDay.." 天","分解装备并领奖",
                not require("hero_main_task").claimed(st,forge.rule.task) and "battle" or nil
        end
        if reason=="floor" then return false,"器灵秘境","普通通关"..forge.rule.needFloor.."层","normal" end
        return false,"完成分解装备","主线并领奖","battle"
    elseif key=="mark" or key=="abyss" or key=="markMastery" then
        local rift=require("hero_rift")
        local open,hint,page,reason=rift.seasonOpen(st,day)
        if not open then
            if reason=="floor" then return false,"器灵秘境","普通通关"..rift.seasonFloor.."层",page end
            if page then return riftTask(st,page) end
            return false,hint,""
        end
        if key=="markMastery" and not require("hero_rift_marks").masteryOpen(st) then
            return false,"完成分解装备","主线并领奖","battle"
        end
        return true
    end
    error("未知预告条件 "..tostring(key))
end

-- 助手与预告共用开放条件，已领过预告奖励的功能也要按当前状态检查。
function M.featureGate(st,id,bestLayer,day,pets)
    return gate(st,assert(features[id]),bestLayer,day,pets)
end

-- 未开放的预告也算未领，新增配置后旧档会重新显示入口。
function M.forecastVisible(st)
    local claimed=st.activity and st.activity.forecast or {}
    for id in pairs(features) do
        if not claimed[tostring(id)] then return true end
    end
    return false
end

function M.forecast(st,bestLayer,pets)
    local rows={}
    local claimed=st.activity and st.activity.forecast or {}
    for id,row in pairs(features) do
        local taken=claimed[tostring(id)]
        local open,first,second,page
        if not taken then open,first,second,page=gate(st,row,bestLayer,nil,pets) end
        local rank=taken and 3 or open and 1 or 2
        rows[#rows+1]={id=id,rank=rank,config=row,first=first,second=second,page=rank==2 and page or nil}
    end
    table.sort(rows,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        if a.config.order==b.config.order then return a.id<b.id end
        return a.config.order<b.config.order
    end)
    return rows
end

local function bit(i) return 1<<(i-1) end
local function cycle(a,n) return (n-tonumber(a.start))//sign.days end
local function day(a,n) return (n-tonumber(a.start))%sign.days+1 end

function M.validate(st)
    local a=st.activity
    assert(a and st.actor and st.gear and math.tointeger(st.sequence.activity or 0)>0,"活动记录缺失")
    for _,key in ipairs({"start","last","seen","claimed"}) do
        local n=a[key]
        assert(type(n)=="number" and math.tointeger(n) and n>=0 and n<=3652058,"签到记录无效")
    end
    local today=day(a,a.last)
    assert(a.start<=a.last and a.seen<bit(today+1) and a.seen&bit(today)~=0 and
        a.claimed&a.seen==a.claimed,"签到日期或凭证无效")
    Seven.validate(a)
    Arrival.validate(st)
    Encounter.validate(st)
    Online.validate(a)
    if a.funds then require("hero_fund").validate(a) end
    for key,v in pairs(a.forecast) do
        local id=tonumber(key)
        assert(tostring(id)==key and features[id] and v==1,"预告领取凭证无效")
    end
end

function M.needsSync(st,today)
    return not st.activity or not st.activity.seven or Arrival.needsSync(st) or date(today)~=tonumber(st.activity.last)
end

function M.calendar(st)
    local a=st.activity
    local now=tonumber(a.last)
    local index=cycle(a,now)
    local period=math.min(index+1,sign.periods)
    local today=day(a,now)
    local rows={}
    for i=1,sign.days do
        local state=i>today and "future" or tonumber(a.claimed)&bit(i)~=0 and "claimed"
            or tonumber(a.seen)&bit(i)~=0 and "ready" or "makeup"
        rows[i]={status=state,group=sign.groups[(period-1)*sign.days+i]}
    end
    return rows,today,index
end

function M.rewards(st,row)
    return drops.fixed({row.group},tonumber(st.actor.profession),{season=0})
end

function M.canRepair(st)
    return tonumber(st.items[tostring(sign.itemId)] or 0)>=sign.cost
end

function M.red(st,bestLayer,pets)
    local a=st.activity
    if not a then return false,false end
    local hasSign=tonumber(a.claimed)~=tonumber(a.seen) or
        (tonumber(a.seen)~=bit(day(a,tonumber(a.last))+1)-1 and M.canRepair(st))
    for id,row in pairs(features) do
        if not a.forecast[tostring(id)] and gate(st,row,bestLayer,nil,pets) then return true,hasSign end
    end
    return false,hasSign
end

function M.manualVisible(m)
    return tonumber(m.level)<#resources.manual
end

function M.manualReady(m)
    local level=tonumber(m.level)
    return level>0 and M.manualVisible(m) and tonumber(m.spent)>=resources.manual[level].need
end

-- 两次观看各自落盘。升级只检查实际累计消耗，不能跳档或再次扣封神石。
local function manualApply(m,req)
    if req.kind=="manualVideo" then
        local goal=resources.activationVideoCount
        local count=m.videoCount or 0
        assert(m.level==0 and count<goal and req.expectedCount==count,"秘典观看进度已变化")
        m.videoCount=count+1
        if m.videoCount==goal then m.level=1 end
    else
        assert(req.target==m.level+1 and M.manualReady(m),"秘典尚未达到升级条件")
        m.level=req.target
    end
    return {level=m.level,videoCount=m.videoCount}
end

function M.apply(st,req,change,balance,bestLayer,pets)
    assert(progress.activityUnlocked(st),"活动尚未开放")
    local n=date(req.day)
    local a=st.activity
    if req.kind=="login" then
        if not a then
            a={start=n,last=n,seen=0,claimed=0,forecast={}}
            st.activity=a
            Arrival.sync(st)
        end
        assert(n>=a.last,"设备日期早于签到记录")
        Online.clock(a,n,req.elapsed)
        Seven.login(a,n)
        Encounter.login(a,n)
        if cycle(a,n)~=cycle(a,a.last) then a.seen,a.claimed=0,0 end
        a.last=n
        Arrival.sync(st)
        a.seen=a.seen|bit(day(a,n))
        return {}
    end
    assert(a and n==a.last,"活动日期已变化，请重新打开")
    if req.kind=="onlineTime" then
        Online.clock(a,n,assert(req.elapsed))
        return {}
    end
    if req.kind=="manualVideo" or req.kind=="manualUpgrade" then
        return manualApply(st.manual,req)
    end
    local grants
    if req.kind=="onlineClaim" or req.kind=="onlineCarry" then
        -- 其他奖励不等联网。券由服务端根据在线时间及本日领取位结算。
        local coupon=require("hero_coupon_rules").id
        grants={}
        for _,g in ipairs(Online.claim(a,req)) do
            if g.itemId~=coupon then grants[#grants+1]=g end
        end
        if req.kind=="onlineCarry" then
            st.sequence.couponCarry=(st.sequence.couponCarry or 0)+1
        end
    elseif req.kind=="fundClaim" or req.kind=="fundActivate" then
        grants=require("hero_fund").apply(st,req,change,balance)
    elseif req.kind=="sevenClaim" or req.kind=="sevenAll" or req.kind=="sevenExchange" then
        grants=Seven.apply(st,req,change,pets)
    elseif req.kind=="arrivalClaim" or req.kind=="arrivalAll" or req.kind=="arrivalExchange" then
        grants=Arrival.apply(st,req,change)
    elseif req.kind=="encounterClaim" or req.kind=="encounterAll" or req.kind=="encounterExchange" then
        grants=Encounter.apply(st,req,change)
    elseif req.kind=="forecast" then
        local row=assert(features[req.id],"未知预告")
        local key=tostring(math.tointeger(req.id))
        assert(not a.forecast[key] and gate(st,row,bestLayer,req.day,pets),"尚未开启或已领取")
        a.forecast[key]=1
        grants={{itemId=row.itemId,count=row.count}}
    else
        local rows,_,index=M.calendar(st)
        local row=assert(rows[req.index],"签到日序无效")
        assert(req.cycle==index and (req.kind=="sign" and row.status=="ready"
            or req.kind=="makeup" and row.status=="makeup"),"签到状态已变化")
        if req.kind=="makeup" then
            assert(balance(st,sign.itemId)>=sign.cost,"金锭不足")
            change(st,sign.itemId,-sign.cost)
        end
        grants=M.rewards(st,row)
        a.claimed=a.claimed|bit(req.index)
        a.seen=a.seen|bit(req.index)
    end
    for _,g in ipairs(grants) do
        change(st,g.itemId,g.count)
        progress.event(st,{type=6,itemId=g.itemId,count=g.count})
    end
    return {grants=grants}
end
return M
