-- 宠物页面；美术路径与试运行数值集中在 pet_config.lua。
local UI = require('urhox-libs/UI')
local UIInput = require('urhox-libs/UI/Core/Input')
local Theme = require('urhox-libs/UI/Core/Theme')
local GD = require('gamedata')
local Pets = require('pets')
local page = require("hero_fullscreen")
local roster=require("hero_pet_roster")
local screen=require("hero_pet_ui")
local entry=require("hero_recruit_entry")
local geo=require("gameui_layout")
local M = {selected='mouse'}
-- 展示顺序与设计稿一致；解锁仍按 pet_config 的层数判定。
local displayOrder={'fox','turtle','deer','falcon','rhino','beast','mouse'}
function M.StopEntry()
    entry.stop(M.roster)
    if M.roster then screen.leave(M.roster) end
end
function M.OnShown()
    M.StopEntry()
    local state=M.testState or (GD.main and GD.main.pets)
    M.inTraining=false
    M.roster.tab,M.roster.offset,M.roster.list,M.roster.mask=1,0,nil,nil
    M.roster.bookOffset=0
    M.visibleOrder={}
    local equipped=state and state.equipped
    if equipped and Pets.byId[equipped] then
        M.visibleOrder[1]=equipped
        M.selected=equipped
    elseif state and (not state.pets[M.selected] or not state.pets[M.selected].owned) then
        for _,id in ipairs(displayOrder) do
            if state.pets[id] and state.pets[id].owned then M.selected=id; break end
        end
    end
    for _,owned in ipairs({true,false}) do
        for _,id in ipairs(displayOrder) do
            if id~=equipped and state and state.pets[id] and state.pets[id].owned==owned then
                M.visibleOrder[#M.visibleOrder+1]=id
            end
        end
    end
    M.portraitScrollX=0
    M.Refresh()
    if M.guideStep==1 then M.Guide(2) end
end

-- 主线教学只返回当前界面的真实目标。选择、消耗和二次确认仍由玩家操作。
function M.GuideAction(id,picked)
    local c=M.roster
    if not c or not c.view or M.inTraining or M.testState or c.busy then return end
    if c.entry then return nil,nil,true end
    local view=c.view
    local growth=require("hero_pet_growth")
    local function levelReady(v)
        local item,cost,count=growth.cost(v,1)
        return count>0 and not v.pending and (tonumber(GD.main.heroResources.items[tostring(item)]) or 0)>=cost
    end
    if c.mask then
        if id==1668 and c.mask.id=="pet_dismiss" then
            if picked then return "pet_confirm","确认将这只灵宠上阵" end
            return "pet_pick_*","选择要上阵的灵宠"
        end
        local d=c.mask.petDetail
        if not d or id<1670 then return end
        if d.modal then
            if id~=1671 then return end
            if d.modal:FindById("star_confirm") then
                return "star_confirm","材料会永久消耗，核对后再确认"
            end
            return "material_*","选择未上阵的同名灵宠作为材料"
        end
        if id==1670 then
            if d.tab~=1 then return "detail_tab_1","切回升级页" end
            if levelReady(d.v) then return "detail_upgrade","核对精魄消耗，给灵宠升级" end
            return "detail_close","无法升级，请换一只灵宠"
        end
        if not d.v.canStar then return "detail_close","返回选择有同名材料的灵宠" end
        if d.tab~=2 then return "detail_tab_2","切换到升星页" end
        if not d.material then return "detail_material","点此选择同名材料" end
        return "detail_star","升星会消耗所选灵宠，请核对"
    end
    local recruit=id==1669 or #view.all==0 or id==1671 and not view.canStar
    if recruit then
        if c.tab~=2 then
            return "pet_tab_2",id==1671 and "缺少可用同名材料，可前往招募" or "进入灵宠招募"
        end
        local pool=require("hero_companions")
        for i,offer in ipairs(view.record and view.record.offers or {}) do
            local species=pool.items[tonumber(offer.item)]
            if tonumber(offer.bought)==0 and view.jade>=species.price[2]
                and (id~=1671 or view.best[species.id]) then
                return "pet_buy_"..i,"核对引魂玉消耗，点击价格招募"
            end
        end
        return
    end
    if c.tab~=1 then return "pet_tab_1","返回灵宠列表" end
    if id==1668 then return "pet_slot_1","点选主战位，安排灵宠出战" end
    for _,v in ipairs(view.all) do
        if id==1670 and levelReady(v) or id==1671 and v.canStar then
            return "pet_card_"..v.uid,id==1670 and "点开灵宠详情，准备升级" or "点开有同名材料的灵宠",false,c.list
        end
    end
end
function M.BeginTest()
    M.testState=Pets.NewState()
    Pets.ActivateByLayer(M.testState,850)
    Pets.Equip(M.testState,'mouse')
    M.testState.essence=10000
    M.selected='mouse'
end
function M.EndTest() M.testState=nil end
local ink = {65,46,29,255}
local green = {42,145,26,255}
local function label(text, size, color)
    return UI.Label{text=text,fontSize=size or 22,fontColor=color or ink,fontWeight='bold',whiteSpace='nowrap',flexShrink=0}
end
local function put(parent, child, x, y, w, h)
    child:SetStyle{position='absolute',left=x,top=y,width=w,height=h}; parent:AddChild(child); return child
end
local function description(id, level, effect)
    local rate = (effect or Pets.Effect(id, level)) * 100
    local independent=M.options and M.options.isRealtime and M.options.isRealtime() and GD.Equipment.enabled
    if independent then
        if id=='turtle' then return string.format('反击值提高 %.1f%%。\n玄冰盾施放时的护盾量提高 %.1f%%。',rate,rate) end
        if id=='deer' then return string.format('回春咒、噬魂与玄品及以上的轮回，其直接治疗量提高 %.1f%%。',rate) end
        if id=='falcon' then return string.format('连击值提高 %.1f%%。\n剑刃风暴的速度伤害系数提高 %.1f%%。',rate,rate) end
        if id=='fox' then return string.format('装备会心诀时，该技能提供的暴击值提高 %.1f%%。',rate) end
        if id=='beast' then return string.format('破军印的破甲比例提高 %.1f%%。',rate) end
        if id=='rhino' then return string.format('巨力破的生命伤害系数提高 %.1f%%。',rate) end
        return string.format('本层通关或失败时，按本层击杀怪物数的 %.1f%% 获得属性点。',rate)
    end
    if id=='turtle' then return string.format('反击值提高 %.1f%%。\n玄冰盾施放时的护盾量提高 %.1f%%。',rate,rate) end
    if id=='deer' then return string.format('吸血值提高 %.1f%%。\n回春咒、噬魂与玄品及以上的轮回，其直接治疗量提高 %.1f%%。',rate,rate) end
    if id=='falcon' then return string.format('速度和连击值提高 %.1f%%。\n剑刃风暴的速度伤害系数提高 %.1f%%。',rate,rate) end
    if id=='fox' then return string.format('暴击值和闪避值提高 %.1f%%。\n装备会心诀时，该技能提供的暴击值提高 %.1f%%。',rate,rate) end
    if id=='beast' then return string.format('攻击值提高 %.1f%%。\n破军印的破甲比例提高 %.1f%%。',rate,rate) end
    if id=='rhino' then return string.format('生命提高 %.1f%%。\n巨力破的生命伤害系数提高 %.1f%%。',rate,rate) end
    local defenseRate = Pets.AttributeEffect(id, level) * 100
    return string.format('防御值提高 %.1f%%。\n本层通关或失败时，按本层击杀怪物数的 %.1f%% 获得属性点。',defenseRate,rate)
end
M.Description=description
local function activeDescription(id,level)
    if not M.options or not M.options.isRealtime or not M.options.isRealtime() or not GD.Equipment.enabled then return '' end
    local cfg=require('realtime_progression_config')
    local def;for _,row in ipairs(cfg.pets) do if row.id==id then def=row;break end end
    if not def then return '\n即时制：当前仅提供原有被动效果。' end
    local rules={};for _,row in ipairs(cfg.petRules) do rules[row.key]=row.value end
    local progress=math.max(0,math.min(1,((level or 1)-1)/math.max(1,rules.attackGrowthMaxLevel-1)))
    local attack=(rules.startAttackBp+(rules.endAttackBp-rules.startAttackBp)*progress)/rules.endAttackBp*100
    local action=def.effect=='enemyDefenseDown' and ('使敌人防御降低'..(def.skillValueBp/100)..'%')
        or def.effect=='extraPetAttack' and ('追加一次'..(def.skillValueBp/100)..'%伤害的攻击')
        or def.effect=='playerMaxHpShield' and ('为主角提供最大生命'..(def.skillValueBp/100)..'%的护盾')
        or def.effect=='playerMaxHpHeal' and ('治疗主角，基础治疗量为主角最大生命的'..(def.skillValueBp/100)..'%')
        or def.effect=='doublePetAttack' and ('连续攻击两次，每次伤害系数为'..(def.skillValueBp/100)..'%')
        or def.effect=='petMaxHpHeal' and ('恢复自身最大生命的'..(def.skillValueBp/100)..'%')
        or def.effect=='enemyAttackDown' and ('使敌人攻击降低'..(def.skillValueBp/100)..'%')
        or '施放主动技能'
    return string.format('\n即时制：宠物使用独立生命、攻击和防御。\n每%.1f秒攻击，当前攻击成长为满级的%.1f%%。\n倒地%.1f秒后复活。\n有目标时每%.1f秒%s。',
        def.attackIntervalSecBp/10000,attack,rules.reviveDelaySecBp/10000,def.skillIntervalSecBp/10000,action)
end
M.ActiveDescription=activeDescription
function M.Build(options)
    M.StopEntry()
    M.options=options
    -- 主界面按 720 宽布局。保留完整遮罩高度，底栏、图鉴和招募共用安全底边。
    local height=options.sh/1.5
    local bottom=height-geo.bottomInset/1.5
    local top=math.max(0,geo.sysTopInset/1.5-8)
    local helpX=659
    if geo.menuBottomInset>0 then
        local left=geo.menuLeftInset and (geo.menuLeftInset-geo.OX)/1.5 or 520
        helpX=math.min(helpX,left-55)
        if helpX<240 then
            helpX=659
            top=math.max(top,geo.menuBottomInset/1.5)
        end
    end
    M.page=page.mount(UI.Panel{id="pet_fullscreen",position="absolute",left=0,top=0,width=1080,
        height=options.sh,onClick=function()end})
    M.home=UI.Panel{position="absolute",left=0,top=0,width=1080,height=options.sh}
    M.page:AddChild(M.home)
    M.training=UI.Panel{position="absolute",left=0,top=0,width=1080,height=options.sh,visible=false}
    M.page:AddChild(M.training)
    page.title(M.training,"pet",top)
    page.back(M.training,options,"pet_train_back",function()
        M.CancelUpgradeHold()
        M.inTraining=false
        M.Refresh()
    end,bottom-46)
    M.preview=UI.Panel{position="absolute",left=0,top=0,width=1080,height=855,pointerEvents="none"}
    M.training:AddChild(M.preview)
    -- 培养页头像紧接云台，操作按钮仍跟随页底，扩展中间的效果说明区。
    local start=math.min(options.pageTop,1000)
    options.page:SetStyle{top=start,height=options.pageTop+geo.PAGE_H-start}
    M.training:AddChild(options.page)
    local ctx={root=M.home,opt=options,height=height,bottom=bottom,top=top,helpX=helpX,
        refresh=function()M.Refresh()end}
    local destroy=M.home.Destroy
    function M.home:Destroy()
        entry.stop(ctx)
        screen.leave(ctx)
        destroy(self)
    end
    ctx.trade=function(req)
        if M.testState then return false,"演示模式下无法结算" end
        local ok,result=GD.ChangeHeroResources("companions",ctx.view.seq+1,req)
        if not ok then return false,tostring(result):match("([^:]+)$") end
        if result.duplicate then return false,"灵宠数据已更新" end
        if result.grants then require("hero_reward_ui").enqueue(options.root,true,result) end
        if result.item then options.notify("获得灵宠 · "..require("hero_companions").items[result.item].name,"success") end
        options.changed(false,true,"companions")
        return true,result
    end
    ctx.train=function(id)
        M.selected=id
        M.inTraining=true
        M.Refresh()
    end
    ctx.assign=function(slot,uid)
        local ok,why
        if M.testState then
            ok,why=roster.assign(M.testState,GD.main.heroResources,slot,uid)
        else
            ok,why=GD.ChangePet("formation",{slot=slot,uid=uid})
        end
        if ok then
            M.options.changed(M.testState~=nil,false,"formation")
            M.options.notify("灵宠阵容已更新","success")
        end
        return ok,why
    end
    M.roster=ctx
    M.content=UI.Panel{position='absolute',left=46,right=46,top=24,bottom=22}
    options.page:AddChild(M.content)
    M.details=UI.Panel{position='absolute',left=0,right=0,top=0,bottom=0,pointerEvents='box-none'}
    M.content:AddChild(M.details)
    return M.page
end

-- 保留字号与数值高亮；按实际宽度换行，由外层效果区滚动。
local function effectLines(text, width)
    local fontSize,lineHeight=20,38
    local face=Theme.FontFace('sans','bold')
    ---@type {text:string,numeric:boolean,width:number}[][]
    local rows={{}}
    local rowWidth=0
    local pos=1
    while pos<=#text do
        local numericToken=text:sub(pos):match('^(%d+%.?%d*%%?)')
        local following=utf8.offset(text,2,pos) or (#text+1)
        local ch=numericToken or text:sub(pos,following-1)
        if ch=='\n' then
            rows[#rows+1]={};rowWidth=0
        else
            local w=UI.MeasureTextWidth(ch,Theme.FontSize(fontSize),face)
            if rowWidth>0 and rowWidth+w>width then rows[#rows+1]={};rowWidth=0 end
            local row=rows[#rows]
            row[#row+1]={text=ch,numeric=numericToken~=nil,width=w}
            rowWidth=rowWidth+w
        end
        pos=pos+#ch
    end
    local box=UI.Panel{width=width,height=#rows*lineHeight,flexDirection='column',flexShrink=0}
    for _,tokens in ipairs(rows) do
        local row=UI.Row{width=width,height=lineHeight,gap=0,flexShrink=0}
        for _,token in ipairs(tokens) do
            row:AddChild(UI.Label{text=token.text,width=token.width,height=lineHeight,fontSize=fontSize,fontFamily='sans',fontWeight='bold',
                fontColor=token.numeric and green or ink,flexShrink=0,padding=0})
        end
        box:AddChild(row)
    end
    return box
end

function M.CancelUpgradeHold()
    M.upgradeHold=nil
end
function M.Refresh(preserveActions)
    if not M.content then return end
    if not M.inTraining and (M.roster.mask or M.roster.entry) then return end
    if not preserveActions then
        M.CancelUpgradeHold()
        if M.actions then M.actions:Destroy();M.actions=nil end
    end
    M.details:ClearChildren()
    local state=M.testState or (GD.main and GD.main.pets)
    if not state then return end
    M.home:SetVisible(not M.inTraining)
    M.training:SetVisible(M.inTraining==true)
    if not M.inTraining then
        M.roster.view=roster.read(state,GD.main.heroResources)
        screen.show(M.roster)
        return
    end
    local order=M.visibleOrder or displayOrder
    local petScroll=UI.ScrollView{id='pet_portrait_scroll',position='absolute',left=0,right=0,top=0,height=156,
        scrollX=true,scrollY=false,showScrollbar=false,bounces=false,
        onScroll=function(_,x) M.portraitScrollX=x end}
    M.options.setupScroll(petScroll)
    M.details:AddChild(petScroll)
    local row=UI.Row{width=#order*140+(#order-1)*4,height=156,gap=4,alignItems='center',flexShrink=0}
    petScroll:AddChild(row)
    petScroll:SetScrollDirect(M.portraitScrollX or 0,0)
    for _, id in ipairs(order) do
        local def=Pets.byId[id]; local p=state.pets[id]
        local card=UI.Panel{id='pet_card_'..id,width=140,height=140,backgroundImage='image/SkillSlot_Empty.png',backgroundFit='fill',flexShrink=0,
            imageTint=not p.owned and {130,130,130,255} or nil}
        if def.icon~='' then put(card,UI.Panel{backgroundImage=roster.byId[id].art,backgroundFit='contain',pointerEvents='none',
            imageTint=not p.owned and {125,125,125,255} or nil},3,3,134,134)
        else put(card,label(def.name,18,{255,245,214,255}),8,20,96,30) end
        if not p.owned then
            put(card,UI.Panel{backgroundColor={95,95,95,165},pointerEvents='none'},3,3,134,134)
        end
        if p.owned then
            local badge=UI.Panel{backgroundColor={24,27,27,220},borderRadius=3,pointerEvents='none'}
            put(card,badge,38,102,94,32)
            local level=label('Lv.'..p.level,16,{255,255,255,255})
            level:SetStyle{textAlign='center',lineHeight=1,pointerEvents='none'};put(card,level,42,102,86,32)
        end
        if M.selected==id then
            put(card,require('ui_atlas_images').selectionFrame(),0,0,140,140)
        end
        if state.equipped==id then
            local active=UI.Panel{backgroundColor={48,162,29,255},borderWidth=1,borderColor={212,255,157,255},borderRadius=3,rotate=-32,
                justifyContent='center',alignItems='center',pointerEvents='none'}
            active:AddChild(label('已上阵',12,{255,255,255,255}));put(card,active,-4,9,70,25)
        end
        card.props.onClick=function()
            if not p.owned then
                M.options.notify('主线到达第'..def.unlockLayer..'层解锁'..def.name)
                return
            end
            M.selected=id; M.Refresh()
        end
        M.options.bindPressFeedback(card);row:AddChild(card)
    end
    local def=Pets.byId[M.selected]; local p=state.pets[M.selected]
    M.preview:ClearChildren()
    local sprite=roster.byId[def.id]
    local w,h=sprite.w*1.5,sprite.h*1.5
    put(M.preview,UI.Panel{backgroundImage=sprite.art,backgroundFit="contain",pointerEvents="none",
        imageTint=not p.owned and {140,140,140,255} or nil},540-w/2,675-h,w,h)
    local status=not p.owned and "未解锁" or state.equipped==def.id and "已上阵" or "未上阵"
    page.plate(M.preview,360,484,124,38,"#2A594F","#343B30")
    page.text(M.preview,status,360,484,110,36,20,"#FFF9E7")
    page.text(M.preview,def.name,360,525,240,40,24)
    local effectBackground=UI.Panel{position='absolute',left=0,right=0,top=172,bottom=242,pointerEvents='none',
        backgroundImage='image/evolution/Button_PickerItem_Normal.png',backgroundFit='sliced',
        backgroundSlice={12,12,12,12}}
    M.details:AddChild(effectBackground)
    local scroll=UI.ScrollView{id='pet_effect_scroll',position='absolute',left=0,right=0,top=172,bottom=242,scrollY=true,scrollX=false,showScrollbar=false}
    M.options.setupScroll(scroll);M.details:AddChild(scroll)
    local body=UI.Panel{width='100%',flexDirection='column',padding=22,gap=12};scroll:AddChild(body)
    local function heading(text)
        local h=UI.Panel{width=165,height=40,backgroundImage='image/evolution/Badge_Unlocked_Default.png',
            backgroundFit='fill',justifyContent='center',alignItems='center',
            flexShrink=0,pointerEvents='none'}
        h:AddChild(label(text,20,ink));return h
    end
    body:AddChild(heading('当前效果'))
    local current=effectLines(description(def.id,p.level)..activeDescription(def.id,p.level),840);body:AddChild(current)
    body:AddChild(UI.Panel{height=1,width='100%',backgroundColor={174,150,112,255},flexShrink=0})
    body:AddChild(heading('下级效果'))
    local nextEffect=effectLines(p.level>=Pets.config.maxLevel and '已满级' or (description(def.id,p.level+1)..activeDescription(def.id,p.level+1)),840);body:AddChild(nextEffect)
    body:SetStyle{height=math.max(300,22*2+40*2+current.props.height+nextEffect.props.height+12*4+1)}
    local cost=Pets.UpgradeCost(p.level)
    local essence=UI.Panel{position='absolute',left=0,right=0,bottom=134,height=66,
        backgroundImage='image/Panel_Attr_RowBg_904.png',backgroundFit='fill',justifyContent='center',alignItems='center'}
    local material=UI.Row{position='absolute',left=20,right=20,top=0,bottom=0,gap=9.43,alignItems='center',justifyContent='center'}
    local function materialLabel(text,color)
        local w=UI.MeasureTextWidth(text,Theme.FontSize(27.11),Theme.FontFace('sans','bold'))+4
        local result=label(text,27.11,color);result:SetStyle{width=w,height=51.86,lineHeight=1};return result
    end
    local title=materialLabel('升级消耗  |',ink)
    local item=assert(GD.cfg.items[Pets.config.upgradeItemId], '宠物升级材料未配置') --[[@as any]]
    local name=materialLabel(item.name,ink)
    local held=materialLabel(GD.fmtNum(state.essence),cost and state.essence<cost and {204,48,38,255} or green)
    local needed=materialLabel('/ '..(cost and GD.fmtNum(cost) or '已满级'),ink)
    material:AddChild(title)
    material:AddChild(UI.Panel{width=51.86,height=51.86,backgroundImage=item.icon,backgroundFit='contain',flexShrink=0})
    material:AddChild(name);material:AddChild(held);material:AddChild(needed);essence:AddChild(material);M.details:AddChild(essence)
    if preserveActions and M.actions then return end
    local buttons=UI.Row{position='absolute',left=0,right=0,bottom=0,height=120,gap=14,justifyContent='space-around',alignItems='center'}
    local function button(id, text, fn, highlighted)
        local b
        if highlighted then
            b=UI.Panel{id='pet_action_'..id,width=290,height=87.5,justifyContent='center',alignItems='center'}
            local caption=UI.Label{text=text,fontSize=28,fontWeight='bold',pointerEvents='none'}
            b:AddChild(caption)
            require("hero_scroll_skin").paint(b,false,false,caption)
        else
            local iconName=id=='rebirth' and 'rebirth' or (state.equipped==def.id and 'unequip' or 'equip')
            b=UI.Panel{id='pet_action_'..id,width=120,height=120,flexDirection='column',gap=0,
                justifyContent='center',alignItems='center'}
            b:AddChild(UI.Panel{width=88,height=88,backgroundImage='image/pet-ui-icons/'..iconName..'.png',
                backgroundFit='contain',flexShrink=0,pointerEvents='none'})
            b:AddChild(UI.Label{text=text,height=30,fontSize=25,fontWeight='bold',fontColor={255,237,175,255},
                textStroke={width=2,color={69,38,17,255}},textAlign='center',pointerEvents='none',flexShrink=0})
        end
        b.props.onClick=fn
        M.options.bindPressFeedback(b);buttons:AddChild(b)
        return b
    end
    local function action(kind, repeated)
        local ok,msg
        if M.testState then
            local fn=({equip=Pets.Equip,unequip=Pets.Unequip,upgrade=Pets.Upgrade,rebirth=Pets.Rebirth})[kind]
            ok,msg=fn(M.testState,M.selected)
        else ok,msg=GD.ChangePet(kind,M.selected) end
        if not ok then M.options.notify(msg) else M.options.changed(M.testState~=nil,repeated,kind); M.Refresh(repeated) end
        return ok
    end
    button('equip',state.equipped==def.id and '下阵' or '上阵',function()
        action(state.equipped==def.id and 'unequip' or 'equip')
    end)
    local upgrade=button('upgrade','升级',function()
        if M.suppressUpgradeClick then M.suppressUpgradeClick=false;return end
        action('upgrade')
    end,true)
    upgrade.props.onPointerDown=function(event)
        if event:IsPrimaryAction() and not M.upgradeHold then
            M.suppressUpgradeClick=false
            M.upgradeHold={pointerId=event.pointerId,elapsed=0,repeated=false,selected=M.selected}
        end
    end
    upgrade.props.onPointerUp=function(event)
        local hold=M.upgradeHold
        if hold and hold.pointerId==event.pointerId then
            M.suppressUpgradeClick=hold.repeated
            M.CancelUpgradeHold()
        end
    end
    upgrade.props.onPointerCancel=function(event)
        if M.upgradeHold and M.upgradeHold.pointerId==event.pointerId then
            M.suppressUpgradeClick=M.upgradeHold.repeated;M.CancelUpgradeHold()
        end
    end
    upgrade.props.onPointerLeave=function(event)
        if M.upgradeHold and M.upgradeHold.pointerId==event.pointerId then
            M.suppressUpgradeClick=M.upgradeHold.repeated;M.CancelUpgradeHold()
        end
    end
    M.upgradeAction=function()return action('upgrade',true)end
    button('rebirth','重生',function()M.options.confirm('宠物重生','返还该宠物全部升级消耗的基础精华，并恢复 1 级。',function()action('rebirth')end)end)
    M.actions=buttons;M.content:AddChild(buttons)
end

function M.Tick(dt,visible)
    local hold=M.upgradeHold
    if not hold then return end
    if not visible or hold.selected~=M.selected or not UIInput.GetPointer(hold.pointerId) then
        M.CancelUpgradeHold();return
    end
    if hold.finished then return end
    hold.elapsed=hold.elapsed+dt
    if hold.elapsed<1 then return end
    hold.repeated=true
    hold.elapsed=0.85 -- 长按起效后每 0.15 秒升级一次；每次单独校验并保存。
    local state=M.testState or (GD.main and GD.main.pets)
    local pet=state and state.pets[hold.selected]
    local cost=pet and Pets.UpgradeCost(pet.level)
    if not cost or state.essence<cost then hold.finished=true;return end
    if not M.upgradeAction() then hold.finished=true end
end

-- GM 预览使用与进化引导相同的遮罩和提示卡，不修改正式引导存档。
local guideText={
    {'宠物系统已开启','在洞府中选择灵宠，即可回到这里。','pet_back',520},
    {'认识你的灵宠','同种灵宠只计一只，主战和助战会标在卡片上。','roster',340,660},
    {'查看加成','收集同种灵宠只计算一次属性，助战天赋加在主战灵宠身上。','pet_bonus',340,1000},
    {'上阵与培养','点击阵位选择灵宠。已按主线层数解锁的灵宠，可点卡片进入培养。','pet_slot_1',340,950},
}
function M.CloseGuide(completed)
    if M.guide then M.guide:Destroy();M.guide=nil end
    if completed and not M.guideGM and GD.main then
        local previous=GD.main.petGuideState
        GD.main.petGuideState='done'
        if not GD.SaveNow() then GD.main.petGuideState=previous end
    end
    M.guideStep=nil
    M.guideGM=nil
end
function M.Guide(step)
    if M.guide then M.guide:Destroy() end
    M.guideStep=step
    local entry=guideText[step]
    local overlay=UI.Panel{id='pet_guide_overlay',position='absolute',left=(M.options.sw-1080)/2,
        top=0,width=1080,height=M.options.sh,zIndex=610,pointerEvents='box-none'}
    function overlay:Render(vg)
        local target=UI.GetRoot():FindById(entry[3]);if not target then return end
        local l=target:GetAbsoluteLayout();local a=self:GetAbsoluteLayout()
        if l.w<=0 or l.h<=0 then return end
        local radius=step==4 and 12 or 0
        local maskTop=a.y
        nvgSave(vg);nvgIntersectScissor(vg,a.x,maskTop,a.w,math.max(0,a.y+a.h-maskTop))
        nvgBeginPath(vg);nvgRect(vg,a.x,maskTop,a.w,math.max(0,a.y+a.h-maskTop))
        nvgRoundedRect(vg,l.x,l.y,l.w,l.h,radius);nvgPathWinding(vg,2)
        nvgFillColor(vg,nvgRGBA(10,23,37,170));nvgFill(vg)
        nvgBeginPath(vg);nvgRect(vg,l.x-36,l.y-36,l.w+72,l.h+72)
        nvgRoundedRect(vg,l.x,l.y,l.w,l.h,radius);nvgPathWinding(vg,2)
        nvgFillPaint(vg,nvgBoxGradient(vg,l.x-8,l.y-8,l.w+16,l.h+16,radius+8,18,nvgRGBA(255,219,103,255),nvgRGBA(255,219,103,0)));nvgFill(vg)
        nvgBeginPath(vg);nvgRoundedRect(vg,l.x-2.5,l.y-2.5,l.w+5,l.h+5,radius+2.5)
        nvgStrokeWidth(vg,5);nvgStrokeColor(vg,nvgRGBA(255,227,148,255));nvgStroke(vg);nvgRestore(vg)
    end
    local guideY=entry[5] or M.roster.bottom*1.5-422
    local box=UI.Panel{id='pet_guide',position='absolute',left=entry[4],top=guideY,width=470,height=240,
        backgroundGradient={type='linear',direction='to-bottom',from={255,248,222,255},to={237,219,179,255}},
        borderWidth=4,borderColor={182,140,63,255},borderRadius=16,
        boxShadow={{x=0,y=8,blur=30,color={0,0,0,119}},{x=0,y=0,blur=0,spread=2,color={251,231,182,255}}}}
    local function guideLabel(text,size)
        return UI.Label{text=text,fontSize=size*.75,fontFamily='sans',fontColor={88,67,36,255},whiteSpace='nowrap'}
    end
    put(box,guideLabel(entry[1],27),24,24,414,39)
    local line,width,y='',0,72
    for _,cp in utf8.codes(entry[2]) do
        local ch=utf8.char(cp);local w=UI.MeasureTextWidth(ch,Theme.FontSize(15),Theme.FontFace('sans','normal'))
        if width+w>414 then put(box,guideLabel(line,20),24,y,414,34);line='';width=0;y=y+30 end
        line=line..ch;width=width+w
    end
    put(box,guideLabel(line,20),24,y,414,34)
    local nextButton=UI.Button{id='pet_guide_next',text=step==4 and '知道了' or '下一步',width=108,height=51,fontFamily='sans',fontSize=15,
        padding=0,onClick=function()
            if step<4 then M.Guide(step+1) else M.CloseGuide(true) end
        end}
    require('hero_scroll_skin').paintButton(nextButton,false)
    M.options.bindPressFeedback(nextButton);put(box,nextButton,24,157,108,51)
    local skip=UI.Button{id='pet_guide_skip',text='跳过引导',fontFamily='sans',fontSize=12.75,
        textColor={162,139,101,255},backgroundColor={0,0,0,0},hoverBackgroundColor={0,0,0,0},pressedBackgroundColor={0,0,0,0},
        backgroundGradient=false,borderWidth=0,padding=0,boxShadow=false,onClick=function()M.CloseGuide(true)end}
    M.options.bindPressFeedback(skip);put(box,skip,326,157,112,43)
    require('hero_scroll_skin').paintButton(skip,true)
    overlay:AddChild(box);M.options.root:AddChild(overlay);M.guide=overlay
end
function M.OpenGuide(gm) M.CloseGuide();M.guideGM=gm==true;M.Guide(1) end
return M
