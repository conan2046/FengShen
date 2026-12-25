local UI=require("urhox-libs/UI")
local art=require("hero_art")
local tile=require("hero_icon")
local M={}
local fx=require("hero_auto_fx")
local ink={80,42,20,255}
local white={255,243,201,255}
local gold={236,177,88,255}
local dark={65,31,15,255}
local function text(id,value,size,color)
    return UI.Label{id=id,text=value,fontSize=size,lineHeight=1.08,fontWeight="bold",
        fontColor=color or ink,whiteSpace="nowrap",textAlign="center",pointerEvents="none"}
end

local function gradient(a,b)
    return {type="linear",direction="to-bottom",from=a,to=b}
end

local function action(id,title,go)
    local b=UI.Panel{id="hero_go_"..id,height=84,flexBasis=0,flexGrow=1,alignItems="center",
        justifyContent="center",borderRadius=19,borderWidth=3,borderColor={188,127,58,255},
        backgroundGradient=gradient({255,245,207,255},{232,188,127,255}),onClick=function()go(id)end}
    b:AddChild(text(nil,title,31,ink))
    return b
end

-- MIEquipList 的六列，武器共位。坐标是封神 950 宽内框中的布局，独立于装备养成配置。
M.slots={
    {"weapon","武器",0,0,150,350},{"chest","衣甲",160,0,150,240},{"belt","腰带",160,250,150,100},
    {"helmet","头盔",320,0,150,154},{"legs","护腿",320,164,70,186},{"bracer","护腕",400,164,70,186},
    {"shoulder","肩甲",480,0,150,154},{"gloves","手套",480,164,150,186},
    {"boots","靴子",640,0,150,154},{"amulet","项链",800,0,150,72},
    {"charm","护符",800,82,70,72},{"ring","戒指",880,82,70,72},
}

-- 功能图标共用轻量的双层圆托，任务条本身保持半透明。
function M.actionBadge()
    local foot=UI.Panel{width=102,height=105,borderWidth=3,borderRadius=51,
        backgroundColor={169,97,48,255},borderColor=ink,pointerEvents="none"}
    local face=UI.Panel{position="absolute",top=-3,left=-3,width=102,height=99,
        alignItems="center",justifyContent="center",borderRadius=50,borderWidth=3,borderColor=ink,
        backgroundColor={255,201,115,255},pointerEvents="none"}
    local center=UI.Panel{width=84,height=83,borderRadius=42,borderWidth=2,
        borderColor={182,111,54,255},backgroundColor={255,240,201,255},
        alignItems="center",justifyContent="center",pointerEvents="none"}
    face:AddChild(center)
    foot:AddChild(face)
    return foot,face,center
end
local function badge(cell)
    local foot,face,center=M.actionBadge()
    local icon=tile("actions",cell,70)
    center:AddChild(icon)
    return foot,cell==1 and fx.spin(foot,face,center,icon)
end

function M.home(page,go,feedback,legacy,summary)
    page:AddChild(legacy)
    page:AddChild(summary)
    local head=UI.Row{height=98,alignItems="center",paddingHorizontal=12,gap=20}
    head:AddChild(text(nil,"随身装备",40))
    head:AddChild(UI.Panel{flexGrow=1})
    local profile=UI.Panel{id="legacy_hero_profile",width=236,height=64,borderRadius=30,
        backgroundColor={137,65,26,255},borderWidth=3,borderColor=gold,alignItems="center",
        justifyContent="center",onClick=function()go("attr")end}
    profile:AddChild(text(nil,"角色属性  >",26,white))
    head:AddChild(profile)
    legacy:AddChild(head)
    local grid=UI.Panel{position="absolute",left=65,top=130,height=350,width=950}
    local slots={}
    for order,v in ipairs(M.slots) do
        local key,label,x,y,w,h=table.unpack(v)
        local btn=UI.Panel{id="hero_slot_"..key,position="absolute",left=x,top=y,width=w,height=h,
            alignItems="center",justifyContent="center",onClick=function() go("slot",key) end}
        local side=math.min(w,h)-(math.min(w,h)<100 and 12 or 16)
        local icon=UI.Panel{width=side,height=side,backgroundImage=art.icon(key),backgroundFit="contain",pointerEvents="none"}
        local shine=require("hero_item_fx").equipment(btn,w,h,order)
        btn:AddChild(icon)
        local level,update=require("ui_item_level_badge").Equipment("hero_level_"..key,w)
        btn:AddChild(level)
        slots[key]={btn=btn,icon=icon,label=label,update=update,shine=shine}
        grid:AddChild(btn)
    end
    local manage=UI.Row{id="hero_slot_wing",position="absolute",left=640,top=164,width=310,height=186,
        alignItems="center",gap=10,justifyContent="center",
        onClick=function()go("wing")end}
    manage:SetStyle(art.frame("wing",1))
    local wings=UI.Panel{width=154,height=154,pointerEvents="none"}
    manage:AddChild(wings)
    local tag=UI.Panel{gap=6,alignItems="center"}
    tag:AddChild(text(nil,"羽翼",26))
    tag:AddChild(text(nil,"未开放",20,{133,85,49,255}))
    manage:AddChild(tag)
    local wingStatus=UI.Label{id="hero_level_wing",position="absolute",right=12,bottom=8,width=260,height=38,
        fontSize=18,fontWeight="bold",textAlign="right",verticalAlign="middle",whiteSpace="nowrap",
        fontColor="#FFFFFF",textStroke={width=3,color="#000000"},pointerEvents="none"}
    manage:AddChild(wingStatus)
    local wingDot=fx.diamond(manage,201,6,"wing_reminder")
    wingDot:SetVisible(false)
    local wingSet
    local function refreshWing(st)
        local Wing=require("hero_wing")
        local v=st and Wing.view(st)
        local id=v and (v.wear>0 and v.wear or Wing.rules.defaultSet) or 0
        if id~=wingSet then
            wings:ClearChildren()
            if v then
                local side=require("hero_wing_icon_sizes")[id]*1.5
                local image=tile("wings",id,side)
                image:SetStyle{position="absolute",left=(154-side)/2,top=(154-side)/2-8}
                wings:AddChild(image)
            else wings:AddChild(UI.Panel{width=154,height=154,backgroundImage=art.icon("wing"),
                backgroundFit="contain",opacity=.65,pointerEvents="none"}) end
            manage:SetStyle(art.frame("wing",v and Wing.sets[id].quality or 1))
            wingSet=id
        end
        tag:SetVisible(not v)
        wingStatus:SetVisible(v~=nil)
        wingDot:SetVisible(v and (v.ready or v.unread~=0) or false)
        if v then wingStatus:SetText(v.row.stage.."阶"..v.row.level.."级") end
    end
    refreshWing(nil)
    grid:AddChild(manage)
    page:AddChild(grid)
    local strip=UI.Row{position="absolute",left=65,top=488,width=950,height=248,
        alignItems="center",justifyContent="space-between",paddingHorizontal=16}
    local holder=UI.Panel{width=504,height=138,justifyContent="center",paddingLeft=12}
    local updateTask=require("hero_task_ui")(holder,go,feedback)
    strip:AddChild(holder)
    ---@type table
    local worldButton,realmButton
    local spin
    local dots,labels,buttons={},{},{}
    for i,key in ipairs({"auto","advance","world"}) do
        local b=UI.Panel{id="hero_"..key,width=120,height=138,alignItems="center",justifyContent="center",
            onClick=function()go(key)end}
        local visual,activate=badge(i)
        if activate then spin=activate end
        b:AddChild(visual)
        buttons[i]=b
        labels[i]=text("hero_"..key.."_label",({"自动","进阶","天命等级"})[i],25)
        labels[i]:SetStyle{position="absolute",left=0,top=119,width=160,height=39,verticalAlign="middle"}
        b:AddChild(labels[i])
        feedback(b,visual)
        if i~=1 then b:SetStyle{opacity=0.74} end
        if key=="world" then worldButton=b end
        if key=="advance" then realmButton=b end
        dots[i]=fx.diamond(b,66,21,({"auto_red","realm_reminder","world_red"})[i])
        dots[i]:SetVisible(false)
        strip:AddChild(b)
    end
    page:AddChild(strip)
    local compact
    local function refresh(state)
        local active=state.source and state.source.gear
        local modern=not not active
        refreshWing(active and state.source)
        if compact~=modern then
            compact=modern
            legacy:SetVisible(not modern)
            summary:SetVisible(modern)
            grid:SetStyle{top=modern and 206 or 130}
            -- 加宽三组文字和热区，保留原按钮中心间距。
            strip:SetStyle{top=modern and 556 or 488,width=modern and 970 or 950,height=modern and 204 or 248,
                paddingHorizontal=modern and 0 or 16}
            holder:SetStyle{width=modern and 471 or 504,paddingLeft=modern and 7 or 12,
                paddingBottom=modern and 31 or 0}
            for i,b in ipairs(buttons) do
                b:SetStyle{width=modern and 160 or 120,height=modern and 160 or 138,paddingBottom=modern and 42 or 0}
                dots[i]:SetStyle{left=modern and 115.5 or 85.5}
                labels[i]:SetVisible(modern)
            end
        end
        worldButton:SetStyle{opacity=state.source and state.source.gear and 1 or 0.74}
        realmButton:SetStyle{opacity=active and 1 or 0.74}
        local auto=require("hero_auto")
        spin(active and auto.enabled(active) or false)
        dots[1]:SetVisible(active and auto.remind(active) or false)
        dots[2]:SetVisible(active and require("hero_realm").view(state.source).remind or false)
        dots[3]:SetVisible(active and auto.worldReady(state.source) or false)
        local worn={}
        for _,item in ipairs(state.items) do
            if state.equipped[item.slot]==item.id then worn[item.slot]=item end
        end
        for key,s in pairs(slots) do
            local item=worn[key]
            if s.btn.props.pointerEvents~=(modern and "auto" or "none") then s.btn:SetStyle{pointerEvents=modern and "auto" or "none"} end
            s.update(item)
            s.shine(modern and item and item.quality or nil)
            local q=item and item.quality or 0
            local path=item and art.itemIcon(item) or art.icon(key)
            if s.quality~=q or s.path~=path then
                s.btn:SetStyle(art.frame(key,q))
                s.icon:SetStyle{backgroundImage=path,opacity=item and 1 or 0.32}
                s.path,s.quality=path,q
            end
        end
    end
    return refresh,slots,updateTask
end

local menus={
    legacyCamp={{"pet","灵宠"},{"attr","角色属性"}},
    adventure={{"layer","选择关卡"},{"monster_atlas","妖兽图鉴"}},
}

local openMenu
function M.menuActive() return openMenu~=nil end
function M.menu(stage,id,go,bottom,adventure,focusTab)
    local entries=menus[id]
    if not entries then return false end
    local overlay=UI.Panel{id="hero_menu_"..id,position="absolute",left=0,top=0,
        width="100%",height="100%",zIndex=120,backgroundColor={0,0,0,60}}
    openMenu=overlay
    local focus=id=="adventure" and focusTab
    if focus then focus(id) end
    local closed=false
    local function close()
        if closed then return end
        closed=true
        if openMenu==overlay then
            openMenu=nil
            if focus then focus(nil) end
        end
        overlay:Destroy()
    end
    overlay.props.onClick=close
    if id=="adventure" and adventure then
        overlay:SetStyle{backgroundColor={0,0,0,0},height=bottom}
        local selectEntry=adventure.onSelect
        adventure.onSelect=function(key,name)
            close()
            selectEntry(key,name)
        end
        require("hero_adventure_ui")(overlay,bottom,adventure)
        stage:AddChild(overlay)
        return true
    end
    local bar=UI.Row{position="absolute",top=bottom-138,height=124,width=#entries*238+20,
        left=id=="legacyCamp" and 30 or 1030-#entries*238,gap=12,paddingHorizontal=16,alignItems="center",
        borderRadius=22,borderWidth=3,borderColor=gold,backgroundColor={255,245,225,255}}
    for _,entry in ipairs(entries) do
        bar:AddChild(action(entry[1],entry[2],function(nextId)
            if closed then return end
            close()
            go(nextId)
        end))
    end
    overlay:AddChild(bar)
    stage:AddChild(overlay)
    return true
end

-- 各帧只存一份最大实显图，普通态等比缩小，点击区域独立。
local nav={
    {"camp","洞府","camp",70,72,58},
    {"skill","神通","skill_normal",62,72,52},
    {"battle","征战","battle_normal",92,80,69},
    {"adventure","历练","adventure",88,63,60},
    {"town","主城","town",87,66,60},
}

local function scrollPaper(bar)
    require("hero_realm_skin").ornament(bar,360,160/3,720,320/3,function(path,box,c)
        -- 卷边与云头左右镜像，纸面中间留给图案和文字。
        box(0,0,720,2.4,0,0x754326)
        box(0,2.4,720,4,0,0xeac38b)
        box(0,5,720,2,0,0xfff9de)
        box(0,101,720,1,0,0xdcb581)
        box(0,103,720,4,0,0xeec88e)
        for i=1,4 do
            local x=i*144
            path({x,25,x,46},nil,0xdcb784,1.3)
            path({x,50,x+3,54,x,58,x-3,54},0xc39258)
            path({x,62,x,82},nil,0xdcb784,1.3)
        end
        for side=0,1 do
            nvgSave(c)
            if side==1 then nvgTranslate(c,720,0);nvgScale(c,-1,1) end
            box(-4,3,14,101,5,0xd49751,0x84502e,1.6)
            box(2,5,4,96,2,0xffdf97)
            for _,y in ipairs({6,92}) do
                box(-3,y,15,9,2,0xc4603a,0x85432b,1.6)
                box(0,y+2,10,1.5,0,0xffc483)
            end
            nvgBeginPath(c)
            nvgMoveTo(c,10,73)
            nvgBezierTo(c,37,74,21,50,46,51)
            nvgBezierTo(c,37,47,31,49,28,51)
            nvgBezierTo(c,37,30,10,27,10,45)
            nvgBezierTo(c,9,54,23,56,22,46)
            nvgBezierTo(c,22,42,16,42,16,47)
            nvgStrokeColor(c,nvgRGBA(198,144,84,255));nvgStrokeWidth(c,2.3);nvgStroke(c)
            nvgBeginPath(c);nvgMoveTo(c,11,65)
            nvgBezierTo(c,22,66,20,56,28,56)
            nvgStrokeColor(c,nvgRGBA(225,174,106,255));nvgStrokeWidth(c,2.6);nvgStroke(c)
            nvgRestore(c)
        end
    end,"home_scroll_paper")
end

function M.navigation(bar,go,feedback,dotImage)
    local tabs={}
    scrollPaper(bar)
    local marker=require("hero_realm_skin").ornament(bar,72,88,116,24,function(path)
        for _,d in ipairs({-1,1}) do
            local x=58+d*38
            path({x-5,12,x,6,x+5,12,x,18},0xd86432,0x854121,1.4)
            path({x+d*7,10,x+d*19,12,x+d*7,14},0xba7644)
        end
    end,"home_tab_marker")
    local function activate(key)
        if openMenu then
            openMenu.props.onClick()
            if key=="adventure" then return end
        end
        go(key)
    end
    for index,v in ipairs(nav) do
        local key,name,art,w,h,normal=table.unpack(v)
        local b=UI.Panel{id="tab_"..key,width=208,height=152,
            justifyContent="center",alignItems="center",onClick=function()activate(key)end}
        local pic=UI.Panel{position="absolute",backgroundFit="contain",pointerEvents="none",
            backgroundImage="image/fengshen_ui/nav_"..art..".png"}
        b:AddChild(pic)
        local label=text("hero_tab_"..key,name,28,white)
        label:SetStyle{position="absolute",top=101,width=208,height=48,verticalAlign="middle",
            textStroke={width=1.5,color=dark}}
        b:AddChild(label)
        local dot=UI.Panel{id=key.."_red_dot",position="absolute",right=23,top=8,width=29,height=29,
            backgroundImage=dotImage,backgroundFit="contain",pointerEvents="none",visible=false}
        b:AddChild(dot)
        feedback(b)
        bar:AddChild(b)
        tabs[key]={btn=b,dot=dot,label=label,ic=pic,index=index,width=w,height=h,normal=normal}
    end
    local function select(key)
        for id,t in pairs(tabs) do
            local on=key==id
            local width=(on and t.width or t.normal)*1.5
            local height=width*t.height/t.width
            t.ic:SetStyle{left=104-width/2,top=(on and 47 or 52)-height/2,width=width,height=height}
            t.label:SetStyle{fontColor=on and {255,230,107,255} or white}
            if on then marker:SetStyle{left=(t.index-1)*216+21} end
        end
    end
    select("battle")
    -- 弹层暂时选中历练，收起时恢复下层页面的选中状态。
    local page,focus="battle",nil
    local function selectPage(key)
        page=key
        select(focus or page)
    end
    local function focusTab(key)
        focus=key
        select(focus or page)
    end
    return tabs,selectPage,focusTab
end
return M
