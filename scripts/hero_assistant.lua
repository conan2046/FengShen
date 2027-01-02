-- 只在 hero_resource_save.read 返回的数字副本上投影进度。推荐只提供入口，所有操作由原页面确认。
local Activity=require("hero_activity")
local Tasks=require("hero_main_task")
local Rift=require("hero_rift")
local Forge=require("hero_forge")
local Skills=require("hero_skill")
local topics=require("hero_assistant_topics")
local M={groups={"征战","神通","洞府","历练","主城","活动"}}
function M.available(st)
    return st and st.gear and Tasks.remaining(st,require("hero_gift_config").assistant)==0
end
local function count(t)
    local n=0
    for _ in pairs(t or {}) do n=n+1 end
    return n
end
local function balance(st,id) return st.items[tostring(id)] or 0 end

function M.status(st,day,now)
    local v=Rift.view(st,day,false,now)
    local ranks=Rift.cfg.energy
    local floor,rank=v.nextFloor,v.rank
    local target=math.max(rank,floor and floor.rank or 0)
    local goal,base=ranks[target].required,ranks[rank].required
    local need=math.max(0,goal-v.energy)
    local step=ranks[rank+1] and ranks[rank+1].required-base or 0
    local blocked=need>0 and v.reason=="需要秘境灵韵"..target.."级"
    local name=v.normal and "器灵秘境·普通" or "器灵秘境·蚀梦"
    local title=name..(floor and "  ·  第 "..(v.cleared+1).." 层" or "")
    local summary=blocked and "秘境灵韵还差 "..need.." 点" or v.reason or "本层等级条件已满足"
    local detail=blocked and "目标 "..target.." 级，挑战前请核对门票。" or
        (need>0 and "本层还需 "..need.." 点秘境灵韵。" or "已通关 "..v.cleared.." 层，当前第 "..v.age.." 天。")
    return {title=title,summary=summary,detail=detail,need=need,target=target,goal=goal,rank=rank,points=v.energy,
        step=step,progress=v.energy-base,age=v.age,normal=v.r.normal,mode=v.normal and "normal" or "season",
        blocked=blocked,cleared=v.cleared,amount=v.amount,reason=v.reason}
end

-- 受限项仍可阅读。前置入口必须也已开放，不能将未开放的玩法推荐为可操作项。
local function gates(v)
    local st,day=v.st,v.day
    local function lock(key,reason,prerequisite)
        local row=v.byKey[key]
        row.lock,row.pre=reason,prerequisite
    end
    local conditions={}
    for _,t in ipairs(topics) do
        local r={topic=t,key=t.key}
        v.byKey[t.key],v.rows[t.index]=r,r
        local f=t.feature
        if f then
            if not conditions[f] then conditions[f]=table.pack(Activity.featureGate(st,f,v.bestLayer,day,v.pets)) end
            local ok,a,b,pre=table.unpack(conditions[f])
            if not ok then
                local sep=(b=="" or b=="主线任务" or b=="开启") and "" or " · "
                lock(t.key,a..sep..b,pre)
            end
        end
    end
    for _,key in ipairs({"forge","train"}) do
        local reason,why=Forge.hint(st,day,key=="train")
        if why=="day" then lock(key,reason)
        elseif why=="floor" then lock(key,"普通秘境还差 "..(Forge.rule.needFloor-v.rift.normal).." 层","normal")
        elseif reason then lock(key,"请领装配器灵后的装备任务奖励","battle") end
    end
    if not v.byKey.riftShop.lock and v.rift.normal<Forge.rule.floor then
        lock("riftShop","普通秘境还差 "..(Forge.rule.floor-v.rift.normal).." 层","normal")
    end
    local remaining=Tasks.remaining(st,require("hero_recommend_config").tasks)
    local why=require("hero_recommend").lock(st)
    if why then lock("recommend",remaining>0 and "再领 "..remaining.." 条主线奖励" or why,"battle") end
    local tower=require("hero_tower")
    if not tower.unlocked(st) then lock("tower",tower.hint(),"battle") end
    local array=require("hero_juling")
    if not array.unlocked(st.gear) then
        lock("juling",array.lockHint(),"battle")
        lock("farm",array.lockHint(),"battle")
    end
    local left=require("hero_coupon_shop").remaining(st)
    if left>0 then lock("treasure","再领 "..left.." 条主线奖励","battle") end
    local progress=require("hero_progress")
    if not progress.unlocked(st) then lock("daily","每日功课尚未开放","battle") end
    local fundLeft=Tasks.remaining(st,Activity.fund.cfg.gate)
    if fundLeft>0 then lock("fund","再领 "..fundLeft.." 条主线任务奖励","battle") end
    if not Activity.manualVisible(st.manual) then lock("manual","已满级") end
    if not progress.drawUnlocked(st) then lock("alchemy",progress.drawLock(st)) end
    if not require("hero_seven").visible(st) then
        if st.activity and st.activity.seven then lock("seven","奖励已领完")
        else lock("seven","七日目标尚未开放","battle") end
    end
    local arrival=require("hero_arrival")
    if not arrival.visible(st) then
        local age=st.activity and st.activity.last-st.activity.start+1 or 0
        if age<Skills.cfg.artifactDays then lock("arrival","活动第 "..Skills.cfg.artifactDays.." 天开启")
        elseif Tasks.remaining(st,Skills.cfg.artifactTask)>0 then lock("arrival","请先领取主线任务奖励","battle")
        else lock("arrival","当前没有可参与的目标") end
    end
    if not require("hero_encounter").visible(st) then
        lock("encounter",require("hero_relic").lockText(st),"battle")
    end
    for _,row in ipairs(v.rows) do
        if row.pre and (not v.byKey[row.pre] or v.byKey[row.pre].lock) then row.pre="battle" end
    end
end

-- 分值只决定展示顺序。每项保留最急的一条原因，同级按问答编号稳定排序。
local function note(v,key,detail,priority)
    local row=v.byKey[key]
    if row.lock or row.priority and (not priority or priority>=row.priority) then return end
    row.detail,row.priority=detail,priority
end
local function open(v,key) return not v.byKey[key].lock end
local function mainline(v)
    local st,g=v.st,v.st.gear
    local a=st.actor
    local realm=require("hero_realm").view(st)
    local task=Tasks.visible(st,v.pets)[1]
    v.task=task
    local title=realm.rank.name.."  "..a.level.." 级"
    local n=0
    for _,goal in ipairs(realm.tasks) do if goal.claimed then n=n+1 end end
    local cap=realm.next and a.level>=realm.rank.cap
    if realm.canUpgrade and cap then note(v,"advance","任务已领完，可晋升"..realm.next.name,2)
    elseif realm.remind then note(v,"advance","有进阶奖励待领，已领 "..n.."/3",cap and 3 or 16)
    elseif cap then note(v,"advance","已达等级上限，已领 "..n.."/3",4)
    else note(v,"advance",realm.next and "本境界等级上限 "..realm.rank.cap or "已到最高境界") end
    local cleared=tonumber(g.cleared)>0 and "已通关 "..require("hero_campaign").label(g.cleared) or "尚未通关"
    note(v,"battle","主线"..cleared)
    v.title="主线征战  ·  "..cleared
    v.summary=task and task.task.description or "主线任务已全部完成"
    v.detail=task and (task.complete and "任务已完成，回征战点击左下角领奖。" or "完成任务后，回征战点击左下角领奖。") or "可继续检查阵容与养成进度。"
    v.left=title
    v.right=task and (task.complete and "可领取奖励" or "当前主线任务") or "任务已完成"
    v.current,v.total=task and task.current or 1,task and task.total or 1
    local worlds=require("hero_gear").worlds
    local level=g.world
    if g.endsAt then
        local seconds=math.max(0,(g.endsAt-v.now+999)//1000)
        note(v,"world",seconds>0 and "提升中，剩余 "..((seconds+59)//60).." 分钟" or "天命提升已到时",seconds==0 and 17 or nil)
    elseif worlds[level+1] then
        local cost=worlds[level].cost
        local have=balance(st,cost[1])
        note(v,"world",have>=cost[2] and "可提升至 "..(level+1).." 级" or "还差 "..(cost[2]-have).." 灵晶",have>=cost[2] and 21 or nil)
    else note(v,"world","天命等级已满") end
    local pending=#g.pending
    local empty={}
    for _,slot in ipairs(require("hero_spirit").slots) do
        if not g.worn[slot] then empty[slot]=true end
    end
    local fill=0
    for _,item in ipairs(g.pending) do
        local slot=require("hero_gear").item(item.configId).slot
        if empty[slot] then empty[slot]=nil;fill=fill+1 end
    end
    if fill>0 then note(v,"pendingGear","可补齐 "..fill.." 个空位",6)
    else note(v,"pendingGear","待处理装备 "..pending.." 件",pending>0 and 30 or nil) end
    local auto=require("hero_auto")
    local enabled=auto.enabled(g)
    local low=enabled and not auto.canPay(st)
    note(v,"auto",low and "封神石不足，检查消耗档位" or enabled and "自动征战已开启" or "自动征战未开启",low and 19 or nil)
    local profile=require("hero_profile")
    note(v,"profile","已收集称号 "..profile.view(g).title.count.." / "..#profile.config.title)
    local w=require("hero_wing").view(st)
    if w then
        local item=w.advance and "凤息" or "天羽"
        note(v,"wing",w.need>0 and item.." "..w.have.." / "..w.need or "羽翼已满级",w.ready and 24 or nil)
    end
    local gems=require("hero_gems")
    if open(v,"equipmentGems") then
        note(v,"equipmentGems","已镶嵌 "..gems.equipped(st).." 颗宝石")
        for _,s in ipairs(gems.slots) do
            local pos=gems.suggest(st,s)
            if pos then
                local vacant=gems.current(st,s,pos)==0
                note(v,"equipmentGems",s.part.."第 "..pos.." 孔可"..(vacant and "镶嵌" or "换高级宝石"),vacant and 9 or 20)
            end
        end
        if gems.red(st) then note(v,"equipmentGems","有同类宝石可合成",32) end
    end
end

local function skills(v)
    local st=v.st
    local s=Skills.read(st)
    local Rune=require("hero_rune")
    local active,passive={},0
    for _,skill in ipairs(Skills.cfg.active) do
        if s.level>=skill.level then
            active[skill.slot]=true
            if s.runeOpen and s.active[tostring(skill.slot)]==skill.id then
                for _,id in ipairs(skill.variants) do
                    local better,up,asc=Rune.options(st,id)
                    if Rune.info(st,id)>0 and not Rune.equipped(st,skill.id) then
                        note(v,"rune",skill.name.."有符文可装配",11)
                    elseif better or up or asc then
                        note(v,"rune",skill.name.."的符文可培养",22)
                    end
                end
            end
        end
    end
    local empty=count(active)-count(s.active)
    note(v,"skill",empty>0 and "还有 "..empty.." 个主动位空着" or "已装配 "..count(s.active).." 个主动神通",empty>0 and 7 or nil)
    for i=1,4 do if Skills.slot(st,i) then passive=passive+1 end end
    local unlocked=0
    for _,p in ipairs(Skills.cfg.passive) do if s.level>=p.level then unlocked=unlocked+1 end end
    local free=math.min(passive,unlocked)-count(s.passive)
    local _,_,need,lv=Skills.slot(st,4)
    note(v,"passive",free>0 and "还有 "..free.." 个被动位空着" or need and "第四位需开天印 "..need.." 级" or
        s.level<lv and "第四位需角色 "..lv.." 级" or "已装配 "..passive.." 个被动神通",free>0 and 8 or nil)
    note(v,"peak","未分配悟道点 "..s.left.." / "..s.total,s.left>0 and 10 or nil)
    note(v,"plans","已保存 "..count(st.skills and st.skills.plans and st.skills.plans.list).." / 3 套方案")
    note(v,"recommend","可对比常规、蚀梦方案")
    if not s.runeOpen then return end
    note(v,"rune","点选神通查看对应符文")
    local today=Rune.daily(st,v.day)
    local left=math.max(0,math.min(Rune.cfg.pool.free-today.free,Rune.cfg.pool.limit-today.used))
    note(v,"summon","今日免费召唤剩余 "..left.." 次",left>0 and 40 or nil)
    local n=0
    for i in ipairs(Skills.cfg.groups) do if require("hero_synergy").dot(st,i) then n=n+1 end end
    note(v,"resonance",n>0 and "有 "..n.." 组共鸣可培养" or "暂无可提升的分组",n>0 and 25 or nil)
end

local function petsCheck(v)
    if not open(v,"petTrain") then return end
    local st=v.st
    local roster=require("hero_pet_roster")
    local view=roster.read(v.pets,st)
    local active,limit=count(view.slots),0
    for i,level in ipairs(roster.unlock) do
        if view.level>=level then limit=limit+1 end
        local p=view.slots[i]
        if p and not p.pending then
            if p.canLevel then note(v,"petGrowth",p.s.name.."可升级",18) end
            if p.canStar then note(v,"petGrowth",p.s.name.."可升星",17) end
        elseif p then note(v,"petGrowth",p.s.name.."有洗练结果待选",15) end
    end
    local available=count(view.best)>active and active<limit
    note(v,"petTrain","已上阵 "..active.." / "..limit.."，持有 "..count(view.best).." 种",available and 5 or nil)
    note(v,"pet","持有引魂玉 "..view.jade)
    note(v,"petGrowth","当前持有 "..#view.all.." 只灵宠")
    local upgrades=0
    for _,b in ipairs(view.books) do if b.canUpgrade then upgrades=upgrades+1 end end
    local canUpgrade=Activity.featureGate(st,153,v.bestLayer,v.day,v.pets)
    note(v,"petBook",view.canClaim and "有图鉴组合奖励待领" or not canUpgrade and "领取首组奖励后开放升级" or "可升级的组合 "..upgrades.." 组",
        view.canClaim and 15 or upgrades>0 and 26 or nil)
end

local function camp(v)
    local st,day=v.st,v.day
    local g=st.gear
    local J=require("hero_juling")
    if g.juling then
        local at=v.now//1000
        local j=J.view(g.juling,at)
        note(v,"farm","木材 "..j.wood.."  灵草 "..j.herb.."  玄铁 "..j.iron)
        note(v,"juling","聚灵阵 "..j.level.." 级，灵气 "..j.qi)
        if J.ready(g.juling,at) then note(v,"juling","升阵所需材料已备齐",28) end
        for i,root in ipairs(J.cfg.roots) do
            local lv=J.rank(j,i)
            if lv<j.level and j.qi>=J.cfg.ranks[lv].cost then note(v,"juling",root.element.."灵根可提升至 "..(lv+1).." 阶",23) end
        end
    else
        note(v,"juling","可开启聚灵阵，培养灵根",34)
        note(v,"farm","可在灵田安排仆役生产")
    end
    note(v,"warehouse","器灵背包剩余 "..require("hero_gifts").space(st).." 格")
    if require("hero_warehouse").red(st) then note(v,"warehouse","有材料可合成",43) end
    if open(v,"mount") then
        local Mnt=require("hero_mount")
        local m=Mnt.view(st,true)
        note(v,"mount","当前喂养等级 "..m.row.display)
        if Mnt.feedReady(st,m) then note(v,"mount",m.next.core>0 and "突破材料已备齐" or "有材料可喂养坐骑",27) end
        for id in pairs(Mnt.items) do
            if Mnt.ready(st,m,id) then note(v,"mount","有坐骑可领取或升星",22) end
        end
        local slots=0
        for _,level in ipairs(Mnt.slotLevels) do if m.level>=level then slots=slots+1 end end
        local box=Mnt.boxReady(st)
        note(v,"trinket",box and "有骑装匣可鉴定" or "已开放骑装位 "..slots.." / 4",box and 33 or nil)
    end
    if open(v,"relic") then
        local Relic=require("hero_relic")
        local x,left,hammers,ads,capacity=Relic.view(st,day)
        left=math.min(capacity,left+ads+hammers)
        local d=Relic.dots(x,st)
        local detail=d.story and "有典故可提升" or d[2] and "有灵宝可激活" or d[3] and "有灵宝可升星" or d[4] and "有灵宝可升级"
        note(v,"relic",detail or "剩余寻宝次数 "..left,detail and 20 or left>0 and 41 or nil)
    end
end

local function rift(v)
    local st,s=v.st,v.rift
    local r=st.gear.rift
    note(v,"guide","灵韵 "..s.rank.." 级，"..(s.need>0 and "还差 "..s.need.." 点" or "共 "..s.points.." 点"))
    note(v,"normal","普通秘境已通关 "..r.normal.." 层")
    note(v,"season","蚀梦已通关 "..r.cleared.." 层")
    note(v,"riftShop","持有太古精华 "..balance(st,Forge.rule.token))
    local remaining=require("hero_rift_auto").remaining(r,v.now)
    note(v,"riftAuto",remaining>0 and "有效期剩余 "..((remaining+59)//60).." 分钟" or "自动挑战未生效")
    if open(v,"power") then
        local Spirit=require("hero_spirit")
        local worn,bag=Spirit.index(st)
        local vacant,better,forge=0,0,false
        local seen={}
        local function points(p)
            local def=p and Rift.cfg.spirits[p.id]
            return def and def.power+Forge.energy(p) or 0
        end
        for _,p in ipairs(bag) do
            if not worn[p.type] and not seen[p.type] then vacant=vacant+1;seen[p.type]=true end
            better=math.max(better,points(p)-points(worn[p.type]))
        end
        local owned=st.powers or {}
        for _,p in ipairs(owned.list or {}) do
            local price=Forge.nextCost(p)
            if price and balance(st,242)>=price then forge=true;break end
        end
        note(v,"power","已装配 "..count(worn).." / 12 件器灵")
        note(v,"refine","背包内有 "..#bag.." 件器灵")
        note(v,"forge","持有百炼铁 "..balance(st,242))
        local _,need=Forge.masteryPlan(owned,false)
        local have=owned.proficiency or 0
        note(v,"train","熟练度 "..have.." / "..need)
        if owned.pending then note(v,"refine","有洗炼结果待选择",5)
        else
            if vacant>0 then note(v,"power","可补齐 "..vacant.." 个器灵空位",12) end
            if better>0 then note(v,"power","换装最高可加 "..better.." 灵韵",s.need>0 and 5 or 19) end
            if select(2,Spirit.plan(st))>0 then note(v,"power","器灵槽位可强化",23) end
            if forge then note(v,"forge","百炼铁足够提升铸造等级",27) end
            if have>=need then note(v,"train","熟练度 "..have.." / "..need,25) end
        end
    end
    if not open(v,"marks") then return end
    local Marks=require("hero_rift_marks")
    local eligible=0
    for _,m in ipairs(r.marks or {}) do
        local slot=Rift.cfg.marks[m.id].slot
        if Marks.equipped(r,m) and not Marks.full(m) then
            local _,price=Marks.upgradePlan(m,r.quickMark==1)
            if balance(st,Marks.level(m).cost[1])>=price then note(v,"marks","已装配的铭印可强化",s.need>0 and 6 or 21) end
        elseif r.cleared>=Rift.cfg.capacity[1].unlock[slot+1] and not (r.markSlots or {})[tostring(slot)] then
            note(v,"marks","有铭印可填入空槽",11)
        end
        if Marks.eligible(r,m) then eligible=eligible+1 end
    end
    note(v,"marks","已装配 "..count(r.markSlots).." 枚铭印")
    note(v,"rebuild","可选满级神话铭印 "..eligible.." 枚")
    local have=balance(st,require("hero_marks_config").rule[1].exp)
    local _,need=Marks.masteryPlan(r,0)
    note(v,"markMastery","熟练度 "..have.." / "..need,have>=need and 25 or nil)
    note(v,"abyss","进入归墟查看挑战目标")
    note(v,"vault","本周进度可在宝阁查看")
    note(v,"hunt","当前蚀梦进度 "..r.cleared.." 层")
end

local function town(v)
    local st,day=v.st,v.day
    if open(v,"library") then
        local L=require("hero_library")
        note(v,"library","持有寻幽镜 "..balance(st,L.rule.mirror))
        local p=st.gear.library
        local ready=0
        for _,sage in ipairs(L.cfg.sages) do
            if not (p and p.friends[tostring(sage.id)]) and L.canInvite(st,sage) then ready=ready+1 end
        end
        note(v,"sage","可邀约仙师 "..ready.." 位",ready>0 and 30 or nil)
    end
    if open(v,"scrolls") then
        local Scroll=require("hero_scrolls")
        local opened=Scroll.availability(st,day)
        local nextVolume=Scroll.cfg.volumes[opened+1]
        local n=0
        for key,amount in pairs(st.items) do
            local c=Scroll.byItem[tonumber(key)]
            if c and c.volume<=opened and amount>=c.cost and not Scroll.active(st,c) then n=n+1 end
        end
        local info="已开 "..opened.." 卷"..(nextVolume and "，第 "..nextVolume.openDay.." 天开下卷" or "")
        note(v,"scrolls",n>0 and "有 "..n.." 张绘章可激活" or info,n>0 and 14 or nil)
    end
    if open(v,"palace") then
        local y=require("hero_yuxu")
        local b=y.view(st,v.now//1000)
        note(v,"palace","空位 "..b.empty.." 个，长明烛 "..b.candles)
        for _,slot in ipairs(b.grid) do
            if slot.open and slot.book then
                if slot.book.read>=slot.book.need then note(v,"palace","有古籍已完成研读",15)
                elseif slot.energy>=y.cfg.localRule[1].progressStep then note(v,"palace","精力足够继续研读",31) end
            end
        end
        if b.empty>0 and b.candles>=y.rule.cost then note(v,"palace","有空位，长明烛可用于祈愿",36) end
    end
    if open(v,"duobao") then
        local hall=require("hero_duobao")
        local _,parts,array=hall.dots(st)
        note(v,"duobao","开天印 "..hall.level(st,1).." 级")
        for i,name in ipairs({"开天印","万灵幡","天机玉简"}) do
            if hall.ready(st,i) then
                note(v,"duobao",name..(hall.level(st,i)<0 and "可激活" or "可提升等级"),24)
            end
        end
        note(v,"parts",parts and "金身部件可铸造或升星" or "查看各部件星级与神石",parts and 29 or nil)
        if array and not parts then
            local row=v.byKey.parts
            row.arrayReady,row.priority=true,29
        end
    end
    if open(v,"tower") then
        local tower=require("hero_tower").view(st)
        note(v,"tower",tower.free>0 and "有 "..tower.free.." 点天赋未分配" or "已通过 "..tower.p.cleared.." 层",
            tower.free>0 and not tower.done and 35 or nil)
    end
    note(v,"treasure","主城 · 藏宝阁")
end

local function activities(v)
    local st,day=v.st,v.day
    local progress=require("hero_progress")
    local arena=require("hero_arena")
    if open(v,"arena") then
        local rules=require("hero_arena_config").rule
        local days=st.activity and st.activity.last-st.activity.start+1
        local info=not Tasks.claimed(st,rules.sweepTask) and "扫荡还需领取主线任务奖励"
            or arena.quick(st,days) and "三倍已开放，扫荡按对手判断" or "活动第 "..rules.quickDays.." 天开放三倍"
        note(v,"arena",info)
    end
    note(v,"pasture","已通关 "..(st.gear.pasture and st.gear.pasture.passed or 0).." 层")
    note(v,"invasion","历练 · 天魔入侵")
    if open(v,"alchemy") then
        local d=progress.drawView(st,day)
        note(v,"alchemy","免费 "..d.free.." 次，保底还差 "..d.pity.." 次",d.free>0 and d.left>0 and 42 or nil)
    end
    local n=#progress.ready(st,2,v.pets)+#progress.ready(st,6)
    note(v,"daily","今日可领 "..n.." 项",n>0 and 46 or nil)
    local m=st.manual
    note(v,"manual",m.level==0 and "秘典尚未激活" or "当前 "..m.level.." 级",Activity.manualReady(m) and 26 or nil)
    local fund=Activity.fund.red(st,day)
    note(v,"fund",fund and "有已达标的奖励待领" or "暂无已达标的奖励",fund and 47 or nil)
    for _,key in ipairs({"seven","arrival","encounter"}) do
        if open(v,key) then
            local red=require("hero_"..key).red(st,v.pets)
            note(v,key,red and "有已达标的奖励待领" or "查看当前目标",red and 48 or nil)
        end
    end
    local online=require("hero_online").view(st.activity)
    note(v,"online","今日累计 "..(online.ms//60000).." 分钟",online.red and 46 or nil)
    if st.activity then
        local rows,today=Activity.calendar(st)
        local ready=rows[today].status=="ready"
        note(v,"attendance",ready and "今日签到奖励待领" or "本期第 "..today.." 天",ready and 45 or nil)
    end
end

local byTask={[4]="advance",[9]="pendingGear",[10]="pasture",[11]="pendingGear",[12]="petTrain",[13]="pet",
    [14]="petGrowth",[15]="petGrowth",[17]="wing",[18]="wing",[27]="arena",[28]="normal",[29]="power",[30]="equipmentGems"}
function M.inspect(st,pets,bestLayer,day,now)
    local v={st=st,pets=pets,bestLayer=bestLayer,day=day,now=now,byKey={},rows={},suggestions={}}
    v.rift=M.status(st,day,now)
    gates(v)
    mainline(v)
    skills(v)
    petsCheck(v)
    camp(v)
    rift(v)
    town(v)
    activities(v)
    local t=v.task
    if t and not t.complete then
        local key=byTask[t.task.guideKind]
        if key=="pendingGear" and #st.gear.pending==0 then
            note(v,"battle","继续击怪获得待选装备",1)
        elseif key then note(v,key,t.task.description,1) end
    end
    for _,row in ipairs(v.rows) do
        if row.priority then v.suggestions[#v.suggestions+1]=row end
    end
    table.sort(v.suggestions,function(a,b)
        if a.priority~=b.priority then return a.priority<b.priority end
        return a.topic.index<b.topic.index
    end)
    return v
end
return M
