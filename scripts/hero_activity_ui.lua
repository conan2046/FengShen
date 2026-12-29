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
local Seven=require("hero_seven")
local Fund=require("hero_fund")
local Views=require("hero_activity_views")
local Battle=require("hero_gear_battle")
local pointItem=require("hero_progress_config").daily.pointItem
local pointIcon=require("hero_reward_view").describe(pointItem).icon
local M={}
local entry,menu,getOptions,observed,lastCheck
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
        or icon=="assistant" and "atlas:hero_pets:pet_fox"
    center:AddChild(pic and UI.Panel{width=75,height=75,pointerEvents="none",
        backgroundImage=pic,backgroundFit="contain"} or tile("rewards",icon,75))
end

local function dismiss()
    if menu then menu:Destroy();menu=nil end
end
function M.active() return menu~=nil or Daily.active() or Views.active() end
function M.close()
    dismiss()
    Daily.close()
    Views.close()
    observed=nil
end

local function expand()
    local st=state()
    if M.active() or not entry:IsVisible() or not Progress.activityUnlocked(st) then return end
    local opt=getOptions()
    local host=UI.Panel{id="activity_menu",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        backgroundColor={0,0,0,51},zIndex=415,onClick=dismiss}
    menu=host
    opt.root:AddChild(host)
    local unlocked=Progress.unlocked(st)
    local seven=Seven.visible(st)
    local alchemy=Progress.drawUnlocked(st)
    local assistant=require("hero_assistant_ui").available(st)
    local fund=Fund.open(st)
    local count=3+(unlocked and 1 or 0)+(alchemy and 1 or 0)+(seven and 1 or 0)+(assistant and 1 or 0)+(fund and 1 or 0)
    local h=firstY*2+(count-1)*stride
    -- 与遮罩共用收起操作，列表内只有各功能入口单独响应。
    -- 贴近“活动”文字下沿，首项与末项各留 13 像素，保留每项 96×102 的热区。
    local panelTop=entry.props.top/1.5+97
    require("ui_atlas_images").prefetch({"hero_activity"})
    local panel=D.put(host,UI.Panel{id="activity_panel",onClick=dismiss},entryX,panelTop+h/2,menuWidth,h)
    require("hero_scroll_skin").art(panel,"jb_bg_01",menuWidth/2,h/2,menuWidth,h)
    local nextY=firstY
    local function action(id,name,icon,open)
        local function activate()
            if menu~=host then return end
            dismiss()
            open()
        end
        local b=D.put(panel,UI.Panel{id=id,onClick=activate},menuWidth/2,nextY,96,102)
        nextY=nextY+stride
        badge(b,48,36,icon)
        D.put(b,D.label(name,21,"#244E79"),48,86,96,26)
        return b
    end
    local preview=action("activity_preview","功能预告",78,function() Views.open(opt,"forecast") end)
    local sign=action("activity_sign","签到",158,function() Views.open(opt,"attendance") end)
    local manual=action("activity_manual","封神秘典",52,function() Views.open(opt,"manual") end)
    host.manualRed=diamond(manual,78,9,"activity_manual_red")
    host.manualRed:SetVisible(Activity.manualReady(st.manual))
    local canPreview,canSign=Activity.red(st,GD.main.bestLayer)
    host.previewRed=diamond(preview,78,9,"activity_preview_red")
    host.signRed=diamond(sign,78,9,"activity_sign_red")
    host.previewRed:SetVisible(canPreview)
    host.signRed:SetVisible(canSign)
    if unlocked then
        local task=action("activity_task","功课",pointIcon,Daily.open)
        host.taskRed=diamond(task,78,9,"activity_task_red")
        host.taskRed:SetVisible(Daily.ready(st))
    end
    if alchemy then
        local furnace=action("activity_alchemy","丹炉祈珍","alchemy",function()Views.open(opt,"alchemy")end)
        host.drawRed=diamond(furnace,78,9,"activity_alchemy_red")
        host.drawRed:SetVisible(Progress.drawView(st,Battle.day()).ready)
    end
    if seven then
        local goals=action("activity_seven","七日目标",require("hero_reward_view").describe(Seven.cfg.point).icon,
            function() Views.open(opt,"seven") end)
        host.sevenRed=diamond(goals,78,9,"activity_seven_red")
        host.sevenRed:SetVisible(Seven.red(st,GD.main.pets))
        require("ui_atlas_images").prefetch({"hero_seven"})
    end
    if fund then
        local b=action("activity_fund","成长基金",445,function()Views.open(opt,"fund")end)
        host.fundRed=diamond(b,78,9,"activity_fund_red")
        host.fundRed:SetVisible(Fund.red(st,Battle.day()))
        require("ui_atlas_images").prefetch({"hero_fund"})
    end
    if assistant then
        action("activity_assistant","玩法助手","assistant",function()Views.open(opt,"assistant")end)
    end
    panel:Animate{duration=.15,keyframes={[0]={translateX=menuWidth*1.5},[1]={translateX=0}}}
end

function M.bind(root,options,menuBottomInset)
    M.close()
    getOptions=options
    lastCheck=nil
    Daily.bind(options)
    -- 图标中心对齐关卡进度石格，原生胶囊较低时连同热区、文字和红点一起让位。
    local iconY=38
    local top=math.max(require("hero_campaign_hud").homeRowY-iconY,(menuBottomInset or 0)/1.5+4)
    entry=D.put(root,UI.Panel{id="activity_entry",onClick=expand,zIndex=280},entryX,top+103/2,87,103)
    badge(entry,43,iconY,121)
    D.put(entry,D.label("活动",21,D.white,"#50260F"),43,81,83,27)
    entry.red=diamond(entry,73,12,"activity_entry_red")
    entry:SetVisible(false)
end

function M.fromSource(page)
    M.close()
    Views.open(getOptions(),page)
end

local function refreshBadges()
    local st=state()
    if observed==st or not entry or not entry:IsVisible() then return end
    observed=st
    local unlocked=Progress.unlocked(st)
    local red=unlocked and Daily.ready(st) or false
    local preview,sign=Activity.red(st,GD.main.bestLayer)
    local manual=Activity.manualReady(st.manual)
    local alchemy=Progress.drawUnlocked(st)
    local drawRed=alchemy and Progress.drawView(st,Battle.day()).ready
    local otherRed=red or preview or sign or manual or drawRed
    local sevenRed=(menu or not otherRed) and Seven.red(st,GD.main.pets)
    local fundRed=(menu or not (otherRed or sevenRed)) and Fund.red(st,Battle.day())
    entry.red:SetVisible(otherRed or sevenRed or fundRed)
    if menu then
        menu.previewRed:SetVisible(preview)
        menu.signRed:SetVisible(sign)
        menu.manualRed:SetVisible(manual)
        if menu.sevenRed then menu.sevenRed:SetVisible(sevenRed) end
        if menu.drawRed then menu.drawRed:SetVisible(drawRed) end
        if menu.fundRed then menu.fundRed:SetVisible(fundRed) end
        if (menu.taskRed~=nil)~=unlocked or (menu.sevenRed~=nil)~=Seven.visible(st)
            or (menu.drawRed~=nil)~=alchemy or (menu.fundRed~=nil)~=Fund.open(st) then dismiss();expand()
        elseif menu.taskRed then menu.taskRed:SetVisible(red) end
    end
end

function M.tick(visible,defer)
    if not entry then return end
    if not visible or not Progress.activityUnlocked(state()) then
        if M.active() then M.close() end
        if entry:IsVisible() then entry:SetVisible(false) end
        observed=nil
        return
    end
    local sec=Battle.now()//1000
    if lastCheck~=sec then
        lastCheck=sec
        Views.sync(getOptions)
    end
    if Progress.unlocked(state()) then Daily.tick() end
    if observed==state() then return end
    Views.refreshManual()
    Views.refreshSeven()
    Views.refreshAlchemy()
    if not entry:IsVisible() then entry:SetVisible(true) end
    -- 显隐、跨日结算与打开中的菜单保持即时，战斗中的入口红点单独刷新。
    if not M.active() and defer and defer("activity",refreshBadges) then return end
    refreshBadges()
end
return M
