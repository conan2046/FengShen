-- 征战右侧活动栏。功课自行管理子页和结算，侧栏只负责入口、互斥和红点。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local Home=require("hero_home")
local Daily=require("hero_daily_ui")
local Progress=require("hero_progress")
local diamond=require("hero_auto_fx").diamond
local tile=require("hero_icon")
local Activity=require("hero_activity")
local Online=require("hero_online")
local Seven=require("hero_seven")
local Arrival=require("hero_arrival")
local Encounter=require("hero_encounter")
local Fund=require("hero_fund")
local Views=require("hero_activity_views")
local Battle=require("hero_gear_battle")
local pointItem=require("hero_progress_config").daily.pointItem
local pointIcon=require("hero_reward_view").describe(pointItem).icon
local M={}
local entry,menu,getOptions,observed,lastCheck,returnButton
local lastPets,lastLayer,lastDay,syncError
local entryX,menuWidth,firstY,stride=660,120,64,112
local function state() return GD.main.heroResources end

local function badge(parent,x,y,icon)
    local base,face,center=Home.actionBadge()
    if parent~=entry then
        base:SetStyle{backgroundColor="#396895",borderColor="#245279"}
        face:SetStyle{backgroundColor="#9BD7FC",borderColor="#356D9D"}
        center:SetStyle{backgroundColor="#E8F7FF",borderColor="#679FCB"}
    end
    D.put(parent,base,x,y,68,70)
    local pic=icon=="alchemy" and "image/effects/alchemy/df_ys_06.png"
        or icon=="online" and "image/online_reward.png"
        or icon=="arrival" and "atlas:duobao:banner"
        or icon=="assistant" and "atlas:hero_pets:pet_fox"
    center:AddChild(pic and UI.Panel{width=75,height=75,pointerEvents="none",
        backgroundImage=pic,backgroundFit="contain"} or tile("rewards",icon,75))
end

local function dismiss()
    if menu then menu:Destroy();menu=nil end
end
function M.active() return menu~=nil or Daily.active() or Views.active() end
function M.close()
    if returnButton then returnButton:Destroy();returnButton=nil end
    dismiss()
    Daily.close()
    Views.close()
    observed=nil
end

-- 先过滤再排版。收起时只判断是否有任一提醒，展开时同一轮计算总入口和全部分项。
local function badges(st,expanded)
    local preview,sign=Activity.red(st,GD.main.bestLayer,GD.main.pets)
    local day=Battle.day()
    local dots={preview=preview,sign=sign,online=Online.view(st.activity).red,
        manual=Activity.manualReady(st.manual)}
    -- 先突出预告和签到，功课开启前在线奖励与秘典只在展开后标注可领。
    local daily=Progress.unlocked(st)
    local any=preview or sign or daily and (dots.online or dots.manual)
    if expanded then
        -- false 保留入口且无红点，nil 让后续入口补位。
        if not preview and not Activity.forecastVisible(st) then dots.preview=nil end
        if not Activity.manualVisible(st.manual) or not daily and not dots.manual then dots.manual=nil end
        if not daily and not dots.online then dots.online=nil end
    end
    local function check(key,visible,ready)
        if visible and (expanded or not any) then
            dots[key]=not not ready()
            any=any or dots[key]
        end
    end
    check("task",daily,function()return Daily.ready(st)end)
    check("alchemy",Progress.drawUnlocked(st),function()return Progress.drawView(st,day).ready end)
    check("seven",Seven.visible(st),function()return Seven.red(st,GD.main.pets)end)
    check("arrival",Arrival.visible(st),function()return Arrival.red(st)end)
    check("encounter",Encounter.visible(st),function()return Encounter.red(st)end)
    check("fund",Fund.open(st),function()return Fund.red(st,day)end)
    if expanded and require("hero_assistant_ui").available(st) then dots.assistant=false end
    entry.red:SetVisible(any)
    return dots
end

local function expand()
    local st=state()
    if M.active() or not entry:IsVisible() or not Progress.activityUnlocked(st) then return end
    local opt=getOptions()
    if syncError then opt.notify(syncError);return end
    local host=UI.Panel{id="activity_menu",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        backgroundColor={0,0,0,51},zIndex=415,onClick=dismiss}
    menu=host
    opt.root:AddChild(host)
    local dots=badges(st,true)
    host.dots={}
    local count=0
    for _ in pairs(dots) do count=count+1 end
    local rows,pitch=6,126
    local extra=((count-1)//rows)*pitch
    local footer=64
    local w,h=menuWidth+extra,firstY*2+(math.min(count,rows)-1)*stride+footer
    local panelTop=entry.props.top/1.5+97
    require("ui_atlas_images").prefetch({"hero_activity"})
    local panel=D.put(host,UI.Panel{id="activity_panel",onClick=dismiss},entryX-extra/2,panelTop+h/2,w,h)
    -- 所有列共用半透明底框，透明度不传给图标、标签和红点。
    D.put(panel,UI.Panel{pointerEvents="none",borderRadius=18,borderWidth=2,
        borderColor={126,185,238,205},
        backgroundGradient={type="linear",direction="to-bottom",from={16,34,65,222},to={48,79,123,214}},
        boxShadow={{x=0,y=5,blur=12,color={7,19,43,138}},
            {x=0,y=0,blur=9,spread=1,inset=true,color={108,175,237,130}}}},w/2,h/2,w,h)
    local index=0
    local function action(key,name,icon,page)
        if dots[key]==nil then return end
        local function activate()
            if menu~=host then return end
            dismiss()
            if key=="assistant" and returnButton then returnButton:Destroy();returnButton=nil end
            if key=="task" then Daily.open() else Views.open(opt,page or key) end
        end
        local id="activity_"..key
        local x,y=w-menuWidth/2-(index//rows)*pitch,firstY+(index%rows)*stride
        local b=D.put(panel,UI.Panel{id=id,onClick=activate},x,y,96,102)
        index=index+1
        badge(b,48,36,icon)
        D.put(b,D.label(name,21,"#FFF9E9","#192E50"),48,86,96,26)
        host.dots[key]=diamond(b,78,9,id.."_red")
        host.dots[key]:SetVisible(dots[key])
    end
    action("preview","功能预告",78,"forecast")
    action("sign","签到",158,"attendance")
    action("online","在线奖励","online")
    action("manual","封神秘典",52)
    action("task","功课",pointIcon)
    action("alchemy","丹炉祈珍","alchemy")
    if dots.seven~=nil then
        action("seven","七日目标",require("hero_reward_view").describe(Seven.cfg.point).icon)
        require("ui_atlas_images").prefetch({"hero_seven"})
    end
    if dots.arrival~=nil then
        require("ui_atlas_images").prefetch({"hero_seven","duobao"})
        action("arrival","神器降临","arrival")
    end
    if dots.encounter~=nil then
        require("ui_atlas_images").prefetch({"hero_seven"})
        action("encounter","遗物奇遇","relic:80010")
    end
    if dots.fund~=nil then
        action("fund","成长基金",445)
        require("ui_atlas_images").prefetch({"hero_fund"})
    end
    action("assistant","玩法助手","assistant")
    require("hero_scroll_skin").closeButton(panel,"activity_menu_close",dismiss,opt.bindPressFeedback,
        58,(w-58)/2,h-footer,"hz_btn_03")
    panel:Animate{duration=.15,keyframes={[0]={translateX=w*1.5},[1]={translateX=0}}}
end

function M.bind(root,options)
    M.close()
    getOptions=options
    lastCheck,syncError=nil,nil
    Daily.bind(options)
    -- 图标中心对齐关卡进度石格，原生胶囊较低时连同热区、文字和红点一起让位。
    local iconY=38
    local baseTop=require("hero_campaign_hud").homeRowY-iconY
    local geo=require("gameui_layout")
    local top=math.max(baseTop,geo.homeHeader().bottom+4)
    entry=D.put(root,UI.Panel{id="activity_entry",onClick=expand,zIndex=280},entryX,top+103/2,87,103)
    function entry:Update()
        local nextTop=math.max(baseTop,geo.homeHeader().bottom+4)
        if top==nextTop then return end
        top=nextTop
        self:SetStyle{top=top*1.5}
        if returnButton then returnButton:SetStyle{top=(top+109)*1.5} end
    end
    badge(entry,43,iconY,121)
    D.put(entry,D.label("活动",21,D.white,"#50260F"),43,81,83,27)
    entry.red=diamond(entry,73,12,"activity_entry_red")
    entry:SetVisible(false)
end

function M.fromSource(page,back,giftDay)
    M.close()
    Views.open(getOptions(),page,nil,back,giftDay)
end

-- 征战没有上一级页面。保留原来的任务热区，跳出当前页时随侧栏清理。
function M.returnToAssistant(back)
    if returnButton then returnButton:Destroy() end
    local opt=getOptions()
    local button
    button=D.put(opt.root,UI.Panel{id="assistant_return",zIndex=279,onClick=function()
        if returnButton~=button or M.active() then return end
        returnButton=nil
        button:Destroy()
        back()
    end},entryX,entry.props.top/1.5+161,103,104)
    returnButton=button
    badge(button,51,37,"assistant")
    D.put(button,D.label("回助手",21,D.white,"#50260F"),51,87,102,26)
    opt.bindPressFeedback(button)
end

local function refreshBadges()
    if not entry or not entry:IsVisible() or syncError then return end
    local st=state()
    observed,lastPets,lastLayer,lastDay=st,GD.main.pets,GD.main.bestLayer,Battle.day()
    local dots=badges(st,menu~=nil)
    if not menu then return end
    for k in pairs(dots) do
        if not menu.dots[k] then dismiss();expand();return end
    end
    for k,dot in pairs(menu.dots) do
        if dots[k]==nil then dismiss();expand();return end
        dot:SetVisible(dots[k])
    end
end

function M.tick(visible,defer,comparing)
    if not entry then return end
    if returnButton then
        local game=require("gameui")
        local show=visible and game.CanShowDrops() and not game.EquipmentUI.ComparingDrop()
        if returnButton:IsVisible()~=show then returnButton:SetVisible(show) end
    end
    if not visible or not Progress.activityUnlocked(state()) then
        if M.active() then M.close() end
        if entry:IsVisible() then entry:SetVisible(false) end
        observed,lastCheck=nil,nil
        return
    end
    local sec=Battle.now()//1000
    local second=lastCheck~=sec
    if second then
        lastCheck=sec
        local ok,err=Views.sync()
        if not ok then
            if M.active() then M.close() end
            if not syncError then getOptions().notify(err) end
            observed=nil
            entry.red:SetVisible(false)
        end
        syncError=err
    end
    if syncError then return end
    if Progress.unlocked(state()) then Daily.tick() end
    -- 活动入口挂在根层，比较窗在征战层。保留计时和跨日同步，只收起遮罩外的亮图标。
    if comparing and not M.active() then
        if entry:IsVisible() then entry:SetVisible(false) end
        observed=nil
        return
    end
    if observed==state() and lastPets==GD.main.pets and lastLayer==GD.main.bestLayer
        and (not second or (not menu and lastDay==Battle.day())) then return end
    Views.refreshRewards()
    Views.refreshManual()
    Views.refreshSeven()
    Views.refreshAlchemy()
    if not entry:IsVisible() then entry:SetVisible(true) end
    -- 显隐、跨日结算与打开中的菜单保持即时，战斗中的入口红点单独刷新。
    if not M.active() and defer and defer("activity",refreshBadges) then return end
    refreshBadges()
end
return M
