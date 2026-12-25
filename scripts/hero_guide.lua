-- 主线引导。监听真实控件的 click，在业务处理完成后再核对结果，不派发合成输入。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Events=require("hero_guide_events")
local Routes=require("hero_guide_routes")
local View=require("hero_guide_view")
local M={}
local session
function M.active()
    return session~=nil and session.layer~=nil and session.layer.parent~=nil
end
local function clear(s)
    if not s or not s.layer then return end
    s.node:OffEvent("click",s.click)
    if s.layer.parent then s.layer:Destroy() end
    s.node,s.layer,s.click,s.id=nil,nil,nil,nil
end
local function newSession(root,main)
    clear(session)
    session={root=root,main=main,elapsed=0,sleep={},age=0}
    return session
end
local function visible(node)
    if not node or not node.props.onClick or node.props.disabled or node.props.enabled==false
        or node.props.pointerEvents=="none" or (node.props.opacity or 1)<.5 then return end
    local p=node
    while p do
        if not p:IsVisible() or p.props.pointerEvents=="none" then return end
        p=p.parent
    end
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
local function record(s,id,value)
    if s.manual and id==s.manual.id then
        if value<0 then s.manual=nil else s.manual.step=value end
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
    record(s,id,status)
    s.cooldown=s.age+.65
end
local function attach(s,id,row,i,node,r,line)
    if s.node==node and s.id==id and s.i==i and s.line==line
        and math.abs(s.x-r.x)<1 and math.abs(s.y-r.y)<1 and s.w==r.w and s.h==r.h then return end
    clear(s)
    s.node,s.id,s.i,s.line,s.x,s.y,s.w,s.h=node,id,i,line,r.x,r.y,r.w,r.h
    s.since=s.age
    local function dismiss()
        if session==s and s.id==id and s.node==node then acknowledge(s,id,DISMISSED) end
    end
    s.layer=View.show(s.root,node,line,dismiss)
    s.click=function()
        if node.id=="camp_jump" then return end
        if s.main~=GD.main or s.id~=id or s.clicked then return end
        s.clicked={id=id,row=row,i=i,manual=s.manual,st=s.main.heroResources,node=node}
    end
    node:OnEvent("click",s.click)
end
local function resolveClick(s,ctx)
    local e=s.clicked
    s.clicked=nil
    if not e or e.manual~=s.manual then return end
    clear(s)
    local key=e.row[e.i]
    local st=s.main.heroResources
    -- 被拒绝的操作不能使后继引导或完成标志提前出现。
    if key=="skill_equip" and tonumber(st.skills and st.skills.active and st.skills.active["2"])~=1050 then return end
    if key=="auto_start" and not require("hero_auto").enabled(st.gear) then return end
    if key=="yx_goto" and s.root:FindById("yx_goto") then return end
    if key=="yx_read" and st==e.st then return end
    if key=="hero_boss_entry" and not (ctx.battle and ctx.battle.heroGear and ctx.battle.heroGear.plan.bossRoom) then return end
    if key=="pet_confirm" and s.root:FindById("pet_confirm") then return end
    if key=="rift_back" and not s.root:FindById("rift_main_page") then return end
    if key=="shentong_back" and ctx.pageShown=="shentong" then return end
    if key=="hero_task" and e.id==109 and (tonumber(st.gear.taskIndex) or 1)==1 then return end
    if key=="tab_skill" and ctx.pageShown~="shentong" then return end
    if key=="tab_town" and ctx.pageShown~="town" then return end
    if key=="tab_camp" and ctx.pageShown~="camp" then return end
    if key=="tab_adventure" and not s.root:FindById("adventure_panel") then return end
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
        s.cooldown=s.age+.16
    end
end
local function refresh(s,api,day,navigation)
    local st=s.main.heroResources
    local pet=api.CampPetUnlocked()
    if s.st==st and s.pet==pet and s.day==day and s.age<s.nextCheck then return end
    local flags=Events.snapshot(st,pet,day,navigation)
    local hunt=st.gear.rift and st.gear.rift.hunt
    if s.st and s.hunt and hunt~=s.hunt and s.root:FindById("rift_hunt_page") then s.hunted=true end
    flags[14]=s.hunted and flags[250]
    s.flags,s.st,s.pet,s.day,s.hunt,s.nextCheck=flags,st,pet,day,hunt,s.age+1
    local g=st.gear
    if type(s.main.heroGuide)~="table" then
        local store={}
        if (tonumber(g.taskIndex) or 1)>1 or (tonumber(g.cleared) or 0)>0 or tonumber(st.actor.level)>1 then
            for id,open in pairs(flags) do if open then store[tostring(id)]=OLD end end
        end
        s.main.heroGuide=store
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
    s.manual={id=id,row=row,step=start or 1,expires=s.age+18}
    return true
end
local direct={[1062]=160,[1206]=250,[1207]=270,[1238]=280}
function M.task(task)
    if session and session.clicked and session.node and session.node.id=="hero_task" then return true end
    local id=direct[task.sourceId] or task.guideId
    if id==4 and not (session and visible(session.root:FindById("hero_boss_entry"))) then
        return M.request(1,{"hero_task","先清完本关小怪，再挑战上方首领"})
    end
    if id==1 then
        local line=task.guideKind==9 and "在装备对比中分解不需要的装备" or
            task.guideKind==2 and "击败敌人积累修为，提升角色等级" or "征战自动施法，击败敌人推进任务"
        return M.request(1,{"hero_task",line})
    end
    if id==160 or id==250 or id==280 then M.request(id,nil,5);return false end
    if id==270 then M.request(id,nil,3);return false end
    return M.request(id)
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
    if t.route=="bag" then
        return M.request(1,{"bag_equipment","点开多余的装备，可分解获得灵晶"})
    end
end
local function eligible(s,id,ctx,api)
    local st=s.st
    if id==109 then
        local row=ctx.view.taskRows and ctx.view.taskRows[1]
        return row and row.item and row.item.task.sourceId==1001 and row.item.complete
    end
    if id==110 then return api.EquipmentUI.ComparingDrop() end
    if id==901 and s.flags[101] then return false end
    if id==115 then
        if st.gear.endsAt then return (tonumber(st.items[tostring(require("hero_world_config").itemId)]) or 0)>0 end
        local price=require("hero_gear_config").worlds[tonumber(st.gear.world)].cost
        return (tonumber(st.items[tostring(price[1])]) or 0)>=price[2]
    end
    if id==104 then return api.rt and api.rt.state=="combat" end
    if id==14 then return s.hunted end
    if id==372 or id==373 or id==374 or id==376 or id==905 or id>=924 and id<=933 then
        local selected=require("hero_duobao_ui").selected()
        if id==374 then return selected==1 end
        if id>=924 then return selected==3 end
        return selected~=nil
    end
    if id==389 then return ctx.pageShown=="shentong" end
    if id==150 and tonumber(st.skills and st.skills.active and st.skills.active["2"])==1050 then
        return ctx.pageShown=="shentong"
    end
    return true
end
local function locate(s,id,row,i,ctx)
    local st=s.st
    local key=row[i]
    local line=row[i+1]
    if not key then return end
    if key=="hero_boss_entry" and require("hero_compare").pending() then return end
    if (key=="hero_task" or key=="battle_skill_slot_*" or key=="hero_boss_entry"
        or key=="hero_world" or key=="hero_auto" or key=="hero_advance" or key=="hero_slot_wing")
        and ctx.pageShown~="battle" then return end
    if key=="tab_camp" and ctx.pageShown=="camp" or key=="tab_town" and ctx.pageShown=="town"
        or key=="tab_skill" and ctx.pageShown=="shentong" then return end
    if key=="hero_world_upgrade" then
        local price=require("hero_gear_config").worlds[tonumber(st.gear.world)].cost
        if st.gear.endsAt or (tonumber(st.items[tostring(price[1])]) or 0)<price[2] then return end
    elseif key=="hero_world_speed" then
        if (tonumber(st.items[tostring(require("hero_world_config").itemId)]) or 0)==0 then return end
    elseif key=="wing_train" then
        local v=require("hero_wing").view(st)
        if not v or not v.ready then return end
    elseif key=="rune_1011" and tonumber(st.actor.level)<require("hero_rune_config").runes[1011].unlock then return
    elseif key=="skill_equip" and tonumber(st.skills and st.skills.active and st.skills.active["2"])==1050 then return
    end
    if key=="bag_equipment" then
        local list=s.root:FindById("bag_list")
        if not list or ctx.pageShown~="bag" then return end
        local function equipment(p)
            if p.entry_ and p.entry_.hero and p.entry_.kind=="equipment" then return visible(p) end
            for _,child in ipairs(p.children or {}) do
                local item,bounds=equipment(child)
                if item then return item,bounds end
            end
        end
        local item,bounds=equipment(list)
        return item,bounds,line
    end
    local node,r=find(s.root,key)
    if not node and key:sub(1,10)=="camp_icon_" and ctx.pageShown=="camp" then
        local target=s.root:FindById(key)
        if target and target:GetAbsoluteLayoutForHitTest().y>s.root:GetAbsoluteLayout().h*.8 then
            node,r=find(s.root,"camp_jump")
            line="向下查看洞府建筑"
        end
    end
    if not node then return end
    return node,r,line
end
local function present(s,id,row,step,ctx)
    if id==348 and step>=5 and s.root:FindById("yuxu") then
        local key=require("hero_yuxu_ui").guideAction()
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
    for i=step,1,-2 do
        local node,r,line=locate(s,id,row,i,ctx)
        if node then
            attach(s,id,row,i,node,r,line)
            return true
        end
    end
end
function M.update(api,ctx,dt)
    local s=session
    local root=ctx.view.root
    if not root or not api.rt or not api.UsesHeroGear() then
        clear(s)
        session=nil
        return
    end
    if not s or s.root~=root or s.main~=GD.main or s.store and s.store~=GD.main.heroGuide then
        s=newSession(root,GD.main)
    end
    s.age=s.age+dt
    if not s.clicked and s.age<s.elapsed then return end
    s.elapsed=s.age+.15
    resolveClick(s,ctx)
    if s.id and s.age-s.since>=9 then
        s.sleep[s.id]=s.age+60
        clear(s)
        s.manual=nil
    end
    if ctx.pageShown=="shentong" and ctx.view.page_shentong and ctx.view.page_shentong:FindById("rune_results")
        or ctx.dialogs.offlineRewardOverlay or ctx.dialogs.newPlayerGuideOverlay or
        require("hero_reward_ui").isOpen(root) or api.ActivityUI and api.ActivityUI.active()
        or s.age<(s.cooldown or 0) then clear(s);return end
    refresh(s,api,require("hero_gear_battle").day(),ctx.navigation)
    s.store=s.main.heroGuide
    if s.manual then
        local m=s.manual
        if s.age>=m.expires or not Routes.manual[m.id] and not s.flags[m.id] then s.manual=nil
        elseif present(s,m.id,m.row,m.step,ctx) then m.missing=nil;return
        else
            m.missing=m.missing or s.age
            if s.age-m.missing<.45 then clear(s);return end
            s.manual=nil
        end
    end
    local store=s.main.heroGuide
    for _,id in ipairs(Routes.order) do
        local step=tonumber(store[tostring(id)]) or 1
        -- 旧档停在首领弹窗的第二步时，改由现有入口接续。
        if step==3 and Routes.routes[id][1]=="hero_boss_entry" then step=1 end
        if step>0 and step%2==1 and step<=#Routes.routes[id] and s.flags[id]
            and s.age>=(s.sleep[id] or 0) and eligible(s,id,ctx,api) then
            local row=Routes.routes[id]
            if id==115 and s.st.gear.endsAt then step=5 end
            if id==150 and tonumber(s.st.skills and s.st.skills.active and s.st.skills.active["2"])==1050 then step=7 end
            if present(s,id,row,step,ctx) then return end
        end
    end
    clear(s)
end
return M
