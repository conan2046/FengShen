-- 主线引导。监听真实控件的 click，在业务处理完成后再核对结果，不派发合成输入。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Events=require("hero_guide_events")
local Routes=require("hero_guide_routes")
local View=require("hero_guide_view")
local Unlock=require("hero_unlock_fx")
local Loading=require("page_loading")
local M={}
local session
function M.active()
    local layer=session and session.layer
    return layer~=nil and layer.parent~=nil and layer:IsVisible()
end
local function clear(s)
    if not s or not s.layer then return end
    s.node:OffEvent("click",s.click)
    if s.layer.parent then s.layer:Destroy() end
    s.node,s.layer,s.click,s.id,s.place=nil,nil,nil,nil,nil
end
local function newSession(root,main)
    Unlock.hide(session)
    clear(session)
    session={root=root,main=main,elapsed=0,sleep={},age=0}
    return session
end
local function mounted(root,node)
    local p=node
    while p do
        if not p:IsVisible() or p.props.pointerEvents=="none" or (p.props.opacity or 1)<.5 then return end
        if p==root then return node end
        p=p.parent
    end
end
local function visible(node)
    if not node or not node.props.onClick or node.props.disabled or node.props.enabled==false
        or not mounted(session.root,node) then return end
    local r=node:GetAbsoluteLayoutForHitTest()
    if r.w<=0 or r.h<=0 then return end
    local hit=UI.FindWidgetAt(r.x+r.w/2,r.y+r.h/2)
    while hit do
        if hit==node then return node,r end
        if hit.props.onClick then return end
        hit=hit.parent
    end
end
local function first(root,prefix)
    if not root:IsVisible() then return end
    if type(root.id)=="string" and root.id:sub(1,#prefix)==prefix and visible(root) then return root end
    for _,child in ipairs(root.children or {}) do
        local match=first(child,prefix)
        if match then return match end
    end
end
local function find(root,key)
    if key:sub(-1)=="*" then return visible(first(root,key:sub(1,-2))) end
    return visible(root:FindById(key))
end
-- 当前角色独立保存。正数为下一操作在路线中的位置。负数区分完成、略过、升级前就开放。
local DONE,DISMISSED,OLD=-1,-2,-3
local manualLifetime=18
local function record(s,id,value)
    if s.manual and id==s.manual.id then
        if value<0 then s.manual=nil else
            s.manual.step,s.manual.missing,s.manual.expires=value,nil,s.age+manualLifetime
        end
        if Routes.manual[id] or (tonumber(s.main.heroGuide[tostring(id)]) or 1)<0 then return end
    end
    local store,key=s.main.heroGuide,tostring(id)
    local previous=store[key]
    if previous==value then return end
    local mapped=id==101 and value<0
    local prior=store["901"]
    if mapped then store["901"]=value end
    store[key]=value
    if not GD.SaveNow() then
        store[key]=previous
        if mapped then store["901"]=prior end
        s.sleep[id]=s.age+5
        print("[guide] 进度保存失败，保留原步骤",id)
    end
end
local function acknowledge(s,id,status)
    clear(s)
    if s.activityHint==id then s.activityHint=nil end
    if s.newGuide==id then s.newGuide=nil end
    if s.current==id then s.current=nil end
    s.follow=nil
    record(s,id,status)
    s.cooldown=s.age+.65
end
-- 以入口对应的实际宿主判断切页结果，后续步骤只在该宿主下查找。
local pages={tab_skill="shentong",tab_town="town",tab_camp="camp",camp_icon_pet="pet"}
local panels={tab_adventure="adventure_panel",adventure_arena="arena_root",
    arena_challenge="arena_sub",
    adventure_invasion="invasion_page",adventure_abyss="rift_abyss_page",
    adventure_crusade="crusade_page",
    adventure_pasture="pasture_page",adventure_rift="rift_main_page",
    camp_icon_relic="relic_main",camp_icon_gem="hero_gems",camp_icon_power="spirit_main",camp_icon_juling="juling_main",
    camp_icon_mark="rift_marks_page",camp_icon_mount="mount_screen",
    town_icon_library="library",town_icon_palace="yuxu",town_icon_tower="tower_page",town_icon_relic="duobao",
    hero_world="hero_world_overlay",hero_auto="auto_modal",hero_slot_wing="wing_mask"}
local function destination(s,ctx,key)
    local page=pages[key]
    if page then
        if ctx.pageShown==page then return mounted(s.root,ctx.view["page_"..page]) end
    elseif panels[key] then
        return mounted(s.root,s.root:FindById(panels[key]))
    end
end
local function hostFor(s,ctx,row,i)
    for j=i-2,1,-2 do
        local key=row[j]
        if pages[key] or panels[key] then return destination(s,ctx,key) end
    end
    return s.root
end
local function changed(a,b)
    return a.x~=b.x or a.y~=b.y or a.w~=b.w or a.h~=b.h
end
local function attach(s,id,row,i,node,r,line)
    if s.node==node and s.id==id and s.i==i and s.line==line then return end
    clear(s)
    if not s.manual then s.current=id end
    s.node,s.id,s.i,s.line=node,id,i,line
    if id==180 and i>=5 then s.petVisit=true end
    s.bounds,s.base=r,s.root:GetAbsoluteLayout()
    s.since=s.age
    local function dismiss()
        if session==s and s.id==id and s.node==node then acknowledge(s,id,DISMISSED) end
    end
    local manual=id==126 and i==1 and not require("hero_auto").selected(s.st.gear,"equip")
    s.layer,s.place=View.show(s.root,node,line,dismiss,manual and "先手动" or nil)
    -- 输入回调可能在本帧引导更新之后关闭弹窗。绘制和命中时一并隐藏已退场目标的提示。
    local root,isVisible=s.root,s.layer.IsVisible
    function s.layer:IsVisible()
        return isVisible(self) and mounted(root,node)~=nil
    end
    s.click=function()
        if node.id=="camp_jump" then return end
        if s.main~=GD.main or s.id~=id or s.clicked then return end
        s.clicked={id=id,row=row,i=i,manual=s.manual,st=s.main.heroResources,node=node}
    end
    node:OnEvent("click",s.click)
end
local function equipped(st,slot)
    return tonumber(st.skills and st.skills.active and st.skills.active[tostring(slot)])
end
local function lessonSkill(row,i)
    -- 同一装配按钮由多个招式详情复用。按前一步指向的招式核对当前详情与落档结果。
    local id=tonumber(row[i-2]:match("^shentong_(%d+)$"))
    return require("hero_skill").byId[id]
end
local function resolveClick(s,ctx)
    local e=s.clicked
    s.clicked=nil
    if not e or e.manual~=s.manual then return end
    clear(s)
    local key=e.row[e.i]
    local st=s.main.heroResources
    local passiveSlot=Routes.passiveLessons[e.id]
    if passiveSlot and key=="passive_confirm" then
        if s.root:FindById(key) or not (st.skills and st.skills.passive and st.skills.passive[tostring(passiveSlot)]) then return end
    end
    -- 勾选、改次数、保存都由下一次业务快照判定，允许玩家反勾和重选。
    if e.id==1016 or Routes.autoOptions[e.id] and e.i>1 then return end
    if e.id==952 and e.i==5 then return end
    -- 进场后等擂台结算落档。缺票、取消、战斗中断都保留挑战步骤。
    if key=="arena_fight*" then return end
    if e.row.petTask and e.i>=5 then
        -- 详情、材料选择和消耗确认共用一个任务步骤。只有成功写入的业务结果能结束教学。
        local task=e.row.petTask
        local done=task==1668 and next(require("hero_pet_roster").read(s.main.pets,st).slots)
            or tonumber(st.gear.lessonId)==task and (tonumber(st.gear.lessonAmount) or 0)>0
        if done then acknowledge(s,e.id,DONE);return end
        if e.manual then
            e.manual.expires=s.age+manualLifetime
        end
        s.cooldown=s.age+.16
        return
    end
    -- 被拒绝的操作不能使后继引导或完成标志提前出现。
    if key=="skill_equip" then
        local skill=lessonSkill(e.row,e.i)
        if equipped(st,skill.slot)~=skill.id then return end
    end
    if key=="auto_start" and not require("hero_auto").enabled(st.gear) then return end
    if key=="yx_goto" and s.root:FindById("yx_goto") then return end
    if key=="yx_read" and st==e.st then return end
    if key=="yx_library_tab3" and not s.root:FindById("yx_scroll_attr") then return end
    if (key=="spirit_forge" or key=="spirit_train") and not s.root:FindById("spirit_mask") then return end
    if key=="hero_boss_entry" and not (ctx.battle and ctx.battle.heroGear and ctx.battle.heroGear.plan.bossRoom) then return end
    if key=="pet_confirm" and s.root:FindById("pet_confirm") then return end
    if key=="rift_back" and not s.root:FindById("rift_main_page") then return end
    if key=="shentong_back" and ctx.pageShown=="shentong" then return end
    if key=="hero_task" and e.id==109 and (tonumber(st.gear.taskIndex) or 1)==1 then return end
    if (pages[key] or panels[key]) and not destination(s,ctx,key) then return end
    if key=="equipment_recommend_confirm" or key=="hero_world_upgrade" or key=="gem_install"
        or key=="rune_activate" or key=="rune_bind" or key=="spirit_equip" or key=="yx_invite"
        or key=="duobao_upgrade" or key=="yx_visit" or key=="wing_train" then
        if st==e.st then return end
    end
    if (key=="pasture_challenge" or key=="rift_challenge") and s.root:FindById(key)==e.node then return end
    if e.i+2>#e.row then
        acknowledge(s,e.id,DONE)
    else
        record(s,e.id,e.i+2)
        if not e.manual then s.follow=e.id end
        s.cooldown=s.age+.16
    end
end
local function refresh(s,api,day,navigation)
    local st=s.main.heroResources
    local pet=api.CampPetUnlocked()
    if s.st==st and s.pet==pet and s.day==day and s.age<s.nextCheck then return end
    local flags=Events.snapshot(st,pet,day,navigation)
    -- 只指引本次游戏中新开的入口。连续跨档时合并成最新的一条。
    if s.flags then
        for _,id in ipairs(Routes.activityHints) do
            if flags[id] and not s.flags[id] then
                s.activityHint,s.activityUntil=id,nil
            end
        end
    end
    Unlock.observe(s,flags)
    local hunt=st.gear.rift and st.gear.rift.hunt
    if s.st and s.hunt and hunt~=s.hunt and s.root:FindById("rift_hunt_page") then s.hunted=true end
    flags[14]=s.hunted and flags[250]
    s.flags,s.st,s.pet,s.day,s.hunt,s.nextCheck=flags,st,pet,day,hunt,s.age+1
    local g=st.gear
    if type(s.main.heroGuide)~="table" then
        local store={}
        if (tonumber(g.taskIndex) or 1)>1 or (tonumber(g.cleared) or 0)>0 or tonumber(st.actor.level)>1 then
            for id,open in pairs(flags) do
                if open and id~=1016 and not Routes.autoOptions[id] then store[tostring(id)]=OLD end
            end
        end
        s.main.heroGuide=store
    end
    -- 老号已配置过的选项和玩家自行保存的其他选项无需再教。红点已读不等于保存。
    local store,auto=s.main.heroGuide,require("hero_auto")
    if flags[220] then
        local step=tonumber(store["220"]) or 1
        if (tonumber(g.arenaChallenges) or 0)>0 then
            if step>0 and s.age>=(s.sleep[220] or 0) then
                if s.current==220 or s.newGuide==220 then acknowledge(s,220,DONE) else record(s,220,DONE) end
            end
        elseif step==DONE and tonumber(g.lessonId)==1052 then
            -- 旧版进入对手列表就记完成。仅补未参战的 1052，不覆盖略过。
            store["220"]=7
        end
    end
    for id,key in pairs(Routes.autoOptions) do
        local step=tonumber(store[tostring(id)])
        if flags[id] and (not step or step>0) and auto.selected(g,key) then
            if not step and s.current~=id then
                store[tostring(id)]=OLD
            elseif auto.enabled(g) and (key~="boss" or tonumber(g.auto.count)==require("hero_auto_config").count)
                and s.age>=(s.sleep[id] or 0) then
                if s.current==id then acknowledge(s,id,DONE) else record(s,id,DONE) end
            end
        end
    end
end
-- 任务点击只提示当前可用目标。保留原有直达页和未开放提示。
function M.request(id,row,start)
    local s=session
    if not s or s.main~=GD.main or not s.flags then return false end
    if not Routes.manual[id] and not Routes.routes[id] then return false end
    if id==10 and not s.flags[220] or id==6 and not s.flags[230] or id==8 and not s.flags[150] then return false end
    row=row or Routes.manual[id] or Routes.routes[id]
    if not row then return false end
    if not Routes.manual[id] and not s.flags[id] then return false end
    clear(s)
    s.follow=nil
    s.manual={id=id,row=row,step=start or 1,expires=s.age+manualLifetime}
    return true
end
local direct={[1062]=160,[1206]=250,[1207]=270,[1238]=280}
local function needsPromotion(task,st)
    if task.guideKind==4 then return true end
    if task.guideKind~=2 or not task.target then return false end
    local rank=require("hero_origin_config").titles[tonumber(st.actor.title)]
    return rank and tonumber(st.actor.level)>=rank.cap and task.target>rank.cap
end
local function taskRoute(task)
    if session and session.clicked and session.node and session.node.id=="hero_task" then return true end
    if session and needsPromotion(task,session.main.heroResources) then return M.request(2) end
    local id=direct[task.sourceId] or task.guideId
    local tutorial=Routes.tutorials[task.sourceId]
    if tutorial then return M.request(id,tutorial) end
    if id==4 and not (session and visible(session.root:FindById("hero_boss_entry"))) then
        return M.request(4,{"hero_task","先清完本关小怪，再挑战上方首领"})
    end
    if id==1 then
        if session and task.guideKind~=9 and not require("hero_auto").enabled(session.main.heroResources.gear) then
            return M.request(1)
        end
        local line=task.guideKind==9 and "在装备对比中分解不需要的装备" or
            task.guideKind==7 and "继续征战，施放神通会消耗封神石" or
            task.guideKind==2 and "击败敌人积累修为，提升角色等级" or "征战自动施法，击败敌人推进任务"
        return M.request(1,{"hero_task",line})
    end
    if id==160 or id==250 or id==280 then M.request(id,nil,5);return false end
    if id==270 then M.request(id,nil,3);return false end
    return M.request(id)
end
function M.task(task)
    local previous=session and session.manual
    local handled=taskRoute(task)
    if session and session.manual and session.manual~=previous then session.manual.sourceId=task.sourceId end
    return handled
end
function M.realm(kind)
    if kind==3 then return M.request(3) end
    return M.task({guideKind=kind,guideId=kind==5 and 4 or 1})
end
function M.daily(id)
    local t=require("hero_daily_config").tasks[id]
    if not t then return end
    if t.route=="battle" then return M.request(t.guide) end
    if t.route=="skill" and session and session.flags and session.flags[210] then
        return M.request(t.guide,{"rune_draw","查看召唤次数和消耗，再召唤符文"})
    end
    if t.route=="wing" then return M.request(t.guide,{"wing_train","核对材料后培养羽翼"}) end
end
local function eligible(s,id,ctx,api)
    local st=s.st
    if id==109 then
        local row=ctx.view.taskRows and ctx.view.taskRows[1]
        return row and row.item and row.item.task.sourceId==1001 and row.item.complete
    end
    if id==110 then return api.EquipmentUI.ComparingDrop() end
    if id==166 then
        -- 先装配第一组招式并返回征战，之后主动再进神通才介绍方案。
        return tonumber(s.main.heroGuide["150"])==DONE and equipped(st,1) and equipped(st,2)
    end
    if id==901 and s.flags[101] then return false end
    if id==115 then
        if st.gear.endsAt then return (tonumber(st.items[tostring(require("hero_world_config").itemId)]) or 0)>0 end
        local price=require("hero_gear_config").worlds[tonumber(st.gear.world)].cost
        return (tonumber(st.items[tostring(price[1])]) or 0)>=price[2]
    end
    if id==104 then return api.rt and api.rt.state=="combat" end
    if id==369 and not require("hero_duobao").ready(st,1) then return false end
    if id==14 then return s.hunted end
    if id==372 or id==373 or id==374 or id==376 or id==905 or id>=924 and id<=933 then
        local selected=require("hero_duobao_ui").selected()
        if id==374 then return selected==1 end
        if id>=924 then return selected==3 end
        return selected~=nil
    end
    if id==389 then return ctx.pageShown=="shentong" end
    return true
end
-- 长屏没有翻页按钮。仅当建筑落点越过滚动视口且箭头指向它时才提示翻页。
local function campJump(host,key)
    local scroll=mounted(host,host:FindById("camp_scroll"))
    if not scroll then return end
    local jump,r=find(host,"camp_jump")
    if not jump then return end
    local arrow=jump:FindById("camp_arrow")
    local icon=mounted(scroll,scroll:FindById(key))
    if not icon or not arrow or not arrow:IsVisible() then return end
    local view=scroll:GetAbsoluteLayoutForHitTest()
    local target=icon:GetAbsoluteLayoutForHitTest()
    if view.h<=0 or target.w<=0 or target.h<=0 then return end
    local y=target.y+target.h/2
    local up=arrow.props.rotate==180
    if not up and y>=view.y+view.h then return jump,r,"向下查看洞府建筑" end
    if up and y<view.y then return jump,r,"向上查看洞府建筑" end
end
local function locate(s,id,row,i,ctx)
    local st=s.st
    local key=row[i]
    local line=row[i+1]
    if not key then return end
    if key=="hero_boss_entry" and require("hero_compare").pending() then return end
    if (key=="hero_task" or key=="tab_battle" or key=="battle_skill_slot_*" or key=="hero_boss_entry"
        or key=="hero_world" or key=="hero_auto" or key=="hero_advance" or key=="hero_slot_wing")
        and ctx.pageShown~="battle" then return end
    local host=hostFor(s,ctx,row,i)
    if not host or destination(s,ctx,key) then return end
    if (id==310 or id==948) and host:FindById("yx_scroll_attr") then return end
    if key=="invasion_challenge" and not host:FindById(key) then
        -- 天魔到开放日仍有等级门槛，常规首领讨伐无需查看等级。
        key,line="invasion_attributes","点首领查看解锁等级和招式"
    elseif key=="hero_world_upgrade" then
        local price=require("hero_gear_config").worlds[tonumber(st.gear.world)].cost
        if st.gear.endsAt or (tonumber(st.items[tostring(price[1])]) or 0)<price[2] then return end
    elseif key=="hero_world_speed" then
        if (tonumber(st.items[tostring(require("hero_world_config").itemId)]) or 0)==0 then return end
    elseif key=="wing_train" then
        local v=require("hero_wing").view(st)
        if not v or v.have<=0 or v.advance and not v.ready then return end
        -- 总加成弹窗的关闭按钮也叫 wing_confirm，只在进阶详情里找确认按钮。
        local advance=v.advance and mounted(host,host:FindById("wing_advance"))
        if advance then
            host,key,line=advance,"wing_confirm","核对凤息消耗，确认进阶"
        elseif v.advance then
            line="查看羽翼进阶消耗"
        end
    elseif key=="rune_1011" and tonumber(st.actor.level)<require("hero_rune_config").runes[1011].unlock then return
    elseif key=="skill_equip" then
        local skill=lessonSkill(row,i)
        local button=host:FindById(key)
        if not button or button.skillId~=skill.id or equipped(st,skill.slot) then return end
    elseif id==150 and (key=="shentong_1050" or key=="shentong_1010") then
        if equipped(st,key=="shentong_1050" and 2 or 1) then return end
    end
    local node,r=find(host,key)
    if not node and Routes.newSkills[id] and i==3 then
        local tree=host:FindById("shentong_tree")
        local target=tree and tree:FindById(key)
        if target and s.revealed~=target then
            local a,b=target:GetAbsoluteLayoutForHitTest(),tree:GetAbsoluteLayoutForHitTest()
            if a.h>0 and b.h>0 and (a.y<b.y or a.y+a.h>b.y+b.h) then
                local _,y=tree:GetScroll()
                tree:SetScrollDirect(0,math.max(0,y+a.y+a.h/2-b.y-b.h/2))
                s.revealed=target
            end
        end
    end
    if not node and key:sub(1,10)=="camp_icon_" and ctx.pageShown=="camp" then
        return campJump(host,key)
    end
    if not node then return end
    return node,r,line
end
local function petAction(s,id,row,host)
    local key,line,waiting,list=require("pet_ui").GuideAction(row.petTask)
    if waiting then clear(s);return true end
    if not key then return end
    local node,r=find(host,key)
    -- 只在第一次定位时滚到候选卡片，不持续拉回玩家正在拖动的列表。
    if not node and list then
        local card=list:FindById(key)
        if card and s.revealed~=card and mounted(host,list) then
            local a,b=card:GetAbsoluteLayoutForHitTest(),list:GetAbsoluteLayoutForHitTest()
            local offset=a.y+a.h/2-b.y
            if a.h>0 and b.h>0 and (offset<0 or offset>=b.h) then
                local _,y=list:GetScroll()
                list:SetScrollDirect(0,math.max(0,y+offset-b.h/2))
                s.revealed=card
                clear(s)
                return true
            end
        end
    end
    if node then attach(s,id,row,5,node,r,line);return true end
end
local function julingGuide(s,id,row,ctx)
    local state=s.st.gear.juling
    if ctx.pageShown~="camp" and not state then return end
    local host=state and mounted(s.root,require("hero_juling_ui").activePage())
    if not host and ctx.pageShown~="camp" and ctx.pageShown~="battle" then return end
    -- 同一秒内复用库存推算，但一次成功派工或升级要立即刷新。
    local at=require("hero_gear_battle").now()//1000
    if s.farmState~=state or s.farmAt~=at then
        s.farmState,s.farmAt=state,at
        s.farmKey,s.farmLine=Routes.julingTarget(state,at)
    end
    local key,line=s.farmKey,s.farmLine
    if not key then return end
    local node,r
    if host then
        if host:FindById("farm_modal") or host:FindById("juling_info") then return end
        local farm=mounted(host,host:FindById("farm_main"))
        if not farm and key:sub(1,4)=="farm" then
            key,line="juling_tab_farm","先到灵田派遣仆役"
        elseif farm and key:sub(1,7)=="juling_" then
            line=key=="juling_upgrade" and "材料已齐，返回聚灵阵升级" or "返回聚灵阵，提升灵根"
            key="juling_tab_array"
        end
        node,r=find(host,key)
    elseif ctx.pageShown=="camp" then
        -- 首宠上阵后先回征战试用。主动进聚灵阵仍按上面的实际页面教学。
        if s.petVisit then return end
        node,r,line=locate(s,id,row,1,ctx)
        if node and node.id==row[1] and key:sub(1,7)=="juling_" then
            line=key=="juling_upgrade" and "材料已齐，进入聚灵阵升级" or "进入聚灵阵，提升灵根"
        end
    elseif key=="juling_upgrade" and ctx.view.roomProgress and not ctx.view.roomProgress.boss then
        node,r=find(s.root,"tab_camp")
        line="升阵材料已齐，前往洞府"
    end
    if node then attach(s,id,row,1,node,r,line);return true end
end
local function present(s,id,row,step,ctx,minimum)
    if id==1016 then return julingGuide(s,id,row,ctx) end
    if id==952 then
        local host=destination(s,ctx,"camp_icon_mount")
        if host then
            local key,line,last=require("hero_mount_ui").guideAction()
            if not key then return end
            local node,r=find(host,key)
            if node then attach(s,id,row,last and #row-1 or 5,node,r,line);return true end
            return
        end
    end
    local passiveSlot=Routes.passiveLessons[id]
    if passiveSlot then
        local confirm=s.root:FindById("passive_confirm")
        if confirm then
            if confirm.passiveSlot~=passiveSlot then return end
            step=confirm.passiveId and 7 or 5
            local node,r=find(s.root,row[step])
            if step==5 and not (node and node.passiveAvailable) then
                for _,spell in ipairs(require("hero_skill_config").passive) do
                    node,r=find(s.root,"passive_equip_"..spell.id)
                    if node and node.passiveAvailable then
                        attach(s,id,row,step,node,r,"试试"..spell.name.."，也可以选择其他被动神通")
                        return true
                    end
                end
                return
            end
            if node then attach(s,id,row,step,node,r,row[step+1]);return true end
            return
        end
        step=ctx.pageShown=="shentong" and 3 or 1
    end
    local option=Routes.autoOptions[id]
    if option then
        local modal=destination(s,ctx,"hero_auto")
        if modal then
            local key,line=modal:GuideTarget(option)
            if not key then return end
            local node,r=find(modal,key)
            if node then attach(s,id,row,3,node,r,line or row[4]);return true end
            return
        end
        step=1
    end
    if row.petTask then
        if tonumber(s.st.gear.lessonId)~=row.petTask or (tonumber(s.st.gear.lessonAmount) or 0)>0 then return end
        local page=destination(s,ctx,"camp_icon_pet")
        if page then return petAction(s,id,row,page) end
        s.revealed=nil
    end
    -- 重看或读档时可能已经在目标页。只移动提示，不代点或写入进度。
    while step+2<=#row and destination(s,ctx,row[step]) do step=step+2 end
    local palace=id==348 and step>=5 and destination(s,ctx,"town_icon_palace")
    if palace then
        local key=require("hero_yuxu_ui").guideAction()
        if key=="yx_source" then
            local node,r=find(palace,key)
            if node then attach(s,id,row,5,node,r,"缺少长明烛，点此查看获取途径");return true end
            return
        end
        -- 祈愿结果按钮在动画开始时就挂载，等它真正可操作再继续。
        if not key and mounted(s.root,palace:FindById("yx_goto")) then
            clear(s)
            if s.manual then s.manual.expires=s.age+manualLifetime end
            return true
        end
        if not key then return end
        step=key=="yx_read" and 9 or key=="yx_goto" and 7 or 5
    end
    if id==180 and step>=5 and step<11 then
        local pets=require("hero_pet_roster").read(s.main.pets,s.st)
        if #pets.all==0 or pets.slots[1] then step=11 end
    elseif id==210 and step<=11 then
        local runes=require("hero_rune")
        if runes.equipped(s.st,1010)==1011 then step=13
        elseif runes.info(s.st,1011)==0 and not runes.options(s.st,1011) then step=15
        elseif runes.info(s.st,1011)>0 then step=11 end
    end
    -- 重开时从当前可见的前置控件接回，不让隐藏的尾步占住队列。
    for i=step,minimum or 1,-2 do
        local node,r,line=locate(s,id,row,i,ctx)
        if node then
            attach(s,id,row,i,node,r,line)
            return true
        end
    end
end
local function automatic(s,id,ctx,api,minimum)
    -- 掉装或其他弹窗占用时，不能抢先把尚未展示的解锁教学做完。
    for _,pending in ipairs(s.notices) do
        if pending.id==id then return end
    end
    local step=tonumber(s.main.heroGuide[tostring(id)]) or 1
    local row=Routes.routes[id]
    if id==150 then
        -- 升级前已开放的空栏也能补学，保留玩家主动略过和已完成的记录。
        if step==OLD then step=1 end
        if step<=0 then return end
        local core,basic=equipped(s.st,2),equipped(s.st,1)
        if core and basic then
            if ctx.pageShown~="shentong" or s.follow~=id then return end
            step=11
        elseif ctx.pageShown=="battle" then
            step=1
        else
            -- 直接进神通、重登或关掉详情后，从当前空位接续。装配按钮须匹配招式。
            step=core and 9 or 5
        end
    end
    -- 旧档停在首领弹窗的第二步时，改由现有入口接续。
    if step==3 and row[1]=="hero_boss_entry" then step=1 end
    if step<=0 or step%2~=1 or step>#row or not s.flags[id]
        or s.age<(s.sleep[id] or 0) or not eligible(s,id,ctx,api) then return end
    if id==115 and s.st.gear.endsAt then step=5 end
    if minimum and minimum>1 then
        if not destination(s,ctx,row[minimum-2]) then return end
        step=math.max(step,minimum)
    end
    return present(s,id,row,step,ctx,minimum)
end

-- 任务教学仍由当前主线决定，独立解锁的教学不依赖任务游标。
local function focus(s,item,room)
    local task=item and item.task
    if not task or not task.sourceId then return end
    if item.complete then return task.sourceId==1001 and 109 or nil end
    if room and room.boss then return end
    if needsPromotion(task,s.st) then
        local title=tonumber(s.st.actor.title)
        if title==1 or title==2 then
            local base=80000001+title*100
            return s.flags[base+30] and base+30 or base+40
        end
        return
    end
    local id=Routes.main[task.sourceId]
    if room and room.ready then
        -- 能在末房继续施法、杀怪和分解时，不催玩家越过当前任务。
        -- 未开自动的待战房没有下一波，保留推进出口。
        local auto=require("hero_auto")
        local blocked=not auto.enabled(s.st.gear) or not auto.canPay(s.st)
        if room.layer==1 or task.guideKind==5 and room.layer<=task.target then
            return Routes.bosses[room.layer]
        end
        if blocked and (task.guideKind==2 or task.guideKind==7 or task.guideKind==8
            or task.guideKind==9 or task.guideKind==11) then
            -- 例如第二关天命教学已经结束，但消耗任务还差一次施法。
            return id,Routes.bosses[room.layer]
        end
    end
    return id
end
function M.update(api,ctx,dt)
    local s=session
    local root=ctx.view.root
    if not root or not api.rt or not api.UsesHeroGear() then
        Unlock.hide(s)
        clear(s)
        session=nil
        return
    end
    if not s or s.root~=root or s.main~=GD.main or s.store and s.store~=GD.main.heroGuide then
        s=newSession(root,GD.main)
    end
    -- 点击早于页面回调。等待期间撤掉旧手势，保留点击并暂停计时，结束后再核实去向。
    if Loading.active(root) or not ctx.pageShown or not mounted(root,ctx.view["page_"..ctx.pageShown]) then
        Unlock.hide(s)
        clear(s)
        return
    end
    if s.node and not mounted(root,s.node) then clear(s) end
    if s.revealed and not mounted(root,s.revealed) then s.revealed=nil end
    -- 滚动和重排不等下一轮路线扫描。沿用原节点和动画，移出可点区域时撤下提示。
    if s.node and not s.clicked then
        local r,base=s.node:GetAbsoluteLayoutForHitTest(),root:GetAbsoluteLayout()
        if changed(s.bounds,r) or changed(s.base,base) then
            if visible(s.node) then
                s.bounds,s.base=r,base
                s.place(r,base)
            else
                clear(s)
                s.elapsed=s.age
            end
        end
    end
    s.age=s.age+dt
    if not s.clicked and s.age<s.elapsed then return end
    s.elapsed=s.age+.15
    resolveClick(s,ctx)
    -- 自动教学不因等待时间被下一条抢走。手动点任务重看仍有时限。
    if s.id and s.manual and s.age-s.since>=9 then
        s.sleep[s.id]=s.age+60
        clear(s)
        s.manual=nil
    end
    if ctx.pageShown=="shentong" and ctx.view.page_shentong and ctx.view.page_shentong:FindById("rune_results")
        or ctx.view.manualEquipFlight or ctx.dialogs.offlineRewardOverlay or ctx.dialogs.newPlayerGuideOverlay or
        require("hero_reward_ui").isOpen(root) or api.ActivityUI and api.ActivityUI.active()
        or s.age<(s.cooldown or 0) then Unlock.hide(s);clear(s);return end
    refresh(s,api,require("hero_gear_battle").day(),ctx.navigation)
    s.store=s.main.heroGuide
    if s.age<(s.cooldown or 0) then return end
    local room=ctx.pageShown=="battle" and ctx.view.roomProgress
    if room then s.petVisit=nil end
    local row=ctx.view.taskRows and ctx.view.taskRows[1]
    local item=row and row.item
    if api.EquipmentUI and api.EquipmentUI.ComparingDrop() then
        Unlock.hide(s)
        if not automatic(s,110,ctx,api) then clear(s) end
        return
    end
    if s.manual then
        local m=s.manual
        if m.id==4 and room and room.ready then m.row=Routes.manual[4] end
        if m.sourceId and (not item or item.complete or item.task.sourceId~=m.sourceId)
            or s.age>=m.expires or not Routes.manual[m.id] and not s.flags[m.id] then s.manual=nil
        elseif present(s,m.id,m.row,m.step,ctx) then m.missing=nil;return
        else
            m.missing=m.missing or s.age
            if s.age-m.missing<.45 then clear(s);return end
            s.manual=nil
        end
    end
    -- 提示后直接从入口开始教，不要求玩家自己先找到该页。暂时缺少目标时不占住后续教学。
    if not s.newGuide and s.notices[1] then
        if s.waitingNotice~=s.notices[1] then
            s.waitingNotice,s.waitSince=s.notices[1],s.age
        end
        -- 连续回刷可能始终有待选装备。最多礼让三秒，已打开的比较窗仍由上方分支优先处理。
        local ready=s.notice or s.age-s.waitSince>=3
            or not ctx.view.groundLoot and not require("hero_compare").pending()
        if Unlock.tick(s,room and (s.notice or not room.boss) and api.CanShowDrops() and ready) then
            clear(s)
            return
        end
    end
    if s.newGuide then
        if automatic(s,s.newGuide,ctx,api) then s.missingSince=nil;return end
        s.missingSince=s.missingSince or s.age
        if s.age-s.missingSince<.6 then clear(s);return end
        s.newGuide,s.missingSince=nil,nil
    end
    -- 同时满足的入口按数值 ID 排队。正在做的教学优先续接，任务切换后不追过期目标。
    local task,gate
    if room then task,gate=focus(s,item,room) end
    local home=room and not room.boss
    if s.activityHint and s.activityUntil and s.age>=s.activityUntil then
        if s.id==s.activityHint then clear(s) end
        s.activityHint=nil
    end
    if s.activityHint and home and not room.ready and not s.follow and not task
        and api.CanShowDrops() and not require("hero_compare").pending() then
        local id=s.activityHint
        if automatic(s,id,ctx,api) then
            s.activityUntil=s.activityUntil or s.age+5
            return
        end
    end
    local autoPage=home or room and destination(s,ctx,"hero_auto")
    local function candidate(id)
        return s.flags[id] and (id==task or id==gate or Routes.inside[id]
            or id==220 and destination(s,ctx,"adventure_arena")
            or id==190 and (home or destination(s,ctx,"tab_adventure") or destination(s,ctx,"adventure_crusade"))
            or Routes.passiveLessons[id] and (home and not room.ready or ctx.pageShown=="shentong")
            or id==150 and (home or ctx.pageShown=="shentong")
            or Routes.autoOptions[id] and autoPage
            or id==s.follow and (not room or destination(s,ctx,Routes.routes[id][1])))
    end
    local current=s.current
    if current and s.flags[current] then
        if candidate(current) and automatic(s,current,ctx,api,Routes.inside[current]) then return end
        -- 打开日志、说明或下拉框时先隐藏手势，不能转教另一个勾选项。
        if Routes.autoOptions[current] then clear(s);return end
    end
    s.current,s.follow=nil,nil
    for _,id in ipairs(Routes.order) do
        if id~=current and candidate(id) and automatic(s,id,ctx,api,Routes.inside[id]) then return end
    end
    clear(s)
end
return M
