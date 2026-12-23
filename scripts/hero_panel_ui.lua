-- 复用原属性页九宫格、三维图标和底纹。战斗区、技能槽和底栏独立于此组件。
local UI=require("urhox-libs/UI")
local View=require("hero_panel_view")
local Attr=require("hero_attributes")
local M={}
local ink={63,36,19,255}
local gold={255,234,132,255}
local icons={hpMax="hp",critHurt="acc",ca="evasion",caHurt="evasion",dHit="crit",hpVampHit="hp",
    hpVampSec="hp",hit="acc",speed="spd",dodge="evasion",fast="spd"}

local function label(id,text,size,color)
    return UI.Label{id=id,text=text,fontSize=size,fontWeight="bold",fontColor=color or ink,
        textAlign="center",verticalAlign="middle",lineHeight=1.05,whiteSpace="nowrap",pointerEvents="none",padding=0}
end

function M.build(page,options)
    local paths={}
    for _,v in ipairs(options.attributes) do paths[v.id]=v.icon end
    local function icon(key,default,size)
        return UI.Panel{width=size,height=size,backgroundFit="contain",pointerEvents="none",
            backgroundImage=paths[icons[key] or key] or paths[default]}
    end
    local head=UI.Row{height=80,alignItems="center",gap=18,paddingHorizontal=12}
    head:AddChild(label(nil,"角色属性",42))
    local badge=UI.Panel{height=48,paddingHorizontal=20,borderRadius=20,justifyContent="center",
        backgroundColor={188,119,25,255},borderWidth=3,borderColor={235,180,67,255}}
    local level=label("hero_panel_level","",26,{255,250,220,255})
    badge:AddChild(level)
    head:AddChild(badge)
    head:AddChild(UI.Panel{flexGrow=1})
    local banner=UI.Panel{height=68,width="43%",justifyContent="center",alignItems="center",
        backgroundGradient={type="linear",direction="to-bottom",from={222,67,45,255},to={154,29,21,255}},
        borderRadius=26,borderWidth=3,borderColor={255,198,104,255}}
    local power=label("hero_panel_power","",40,gold)
    banner:AddChild(power)
    head:AddChild(banner)
    page:AddChild(head)

    local values={}
    -- 1080 × 1920 设计稿。标题行和数值行固定居中，换数字时不让整列上下跳动。
    local main=UI.Row{id="hero_panel_main",height=152,alignItems="center",backgroundColor={255,237,200,200},
        borderColor={231,184,121,255},borderWidth=2,borderRadius=18}
    for i,key in ipairs(View.main) do
        if i>1 then main:AddChild(UI.Panel{width=2,height=100,backgroundColor={209,160,96,210}}) end
        local box=UI.Panel{flexBasis=0,flexGrow=1,alignItems="center",justifyContent="center",gap=6}
        local name=UI.Row{id="hero_panel_name_"..key,alignItems="center",gap=10,height=48}
        name:AddChild(icon(key,"hp",42))
        name:AddChild(label(nil,Attr.definition(key).nameCN,32))
        box:AddChild(name)
        values[key]=label("hero_panel_"..key,"",44)
        local number=UI.Panel{id="hero_panel_value_"..key,height=62,alignItems="center",justifyContent="center"}
        number:AddChild(values[key])
        box:AddChild(number)
        main:AddChild(box)
    end
    page:AddChild(main)
    local tabs=UI.Row{height=74,gap=6}
    page:AddChild(tabs)
    ---@type table<string, {box: Panel, text: Label}>
    local buttons={}
    ---@type table<string, Widget>
    local lists={}
    local active
    local function selectTab(kind)
        if active==kind then return end
        active=kind
        for _,tab in ipairs(View.tabs) do
            local on=tab.kind==kind
            local b=buttons[tab.kind]
            b.box:SetStyle{backgroundGradient=on and require("hero_realm_skin").primaryGradient()
                or {type="linear",direction="to-bottom",from={255,241,204,255},to={229,190,134,255}},
                borderColor=on and {236,155,43,255} or {194,145,86,255}}
            b.text:SetStyle{fontColor=on and gold or ink}
            lists[tab.kind]:SetVisible(on)
        end
    end
    for _,tab in ipairs(View.tabs) do
        local kind=tab.kind
        local button=UI.Panel{id="hero_panel_tab_"..kind,flexGrow=1,flexBasis=0,
            alignItems="center",justifyContent="center",borderWidth=3,borderRadius=16,
            onClick=function() selectTab(kind) end}
        local text=label(nil,tab.title,36)
        button:AddChild(text)
        buttons[kind]={box=button,text=text}
        tabs:AddChild(button)
        local scroll=options.createScroll("hero_panel_list_"..kind)
        local list=UI.Panel{width="100%",gap=2}
        for _,key in ipairs(View.lists[kind]) do
            local def=Attr.definition(key)
            local row=UI.Row{height=74,alignItems="center",gap=12,paddingHorizontal=26,
                backgroundImage=options.row,backgroundFit="fill"}
            row:AddChild(icon(key,kind==1 and "atk" or "def",42))
            row:AddChild(label(nil,def.nameCN,32))
            row:AddChild(UI.Panel{flexGrow=1})
            values[key]=label("hero_panel_"..key,"",32)
            row:AddChild(values[key])
            list:AddChild(row)
        end
        scroll:AddChild(list)
        lists[kind]=scroll
        page:AddChild(scroll)
    end
    selectTab(View.tabs[1].kind)
    local current
    return function(panel,preview)
        if current==panel then return end
        current=panel
        local view=View.read(panel)
        level:SetText((preview and "预览 · " or "").."等级 "..view.level)
        local value=tostring(view.power)
        power:SetStyle{fontSize=math.min(40,math.floor(340/(2.6+#value*0.65)))}
        power:SetText("战力 "..value)
        for key,field in pairs(values) do
            local n=view.fields[key]
            if Attr.definition(key).type==0 then
                field:SetStyle{fontSize=math.min(44,math.floor(266/(#n*0.65)))}
            end
            field:SetText(n)
        end
    end
end
return M
