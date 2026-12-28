-- 征战下半屏的角色属性。战斗区、技能槽和底栏独立于此组件。
local UI=require("urhox-libs/UI")
local View=require("hero_panel_view")
local Attr=require("hero_attributes")
local D=require("hero_dialog")
local Skin=require("hero_scroll_skin")
local M={}
local ink="#213F61"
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
    -- 蓝金组件以 720 宽定位，标题栏为关闭热区单独留出最右侧 80 像素。
    local w,h=page.props.width/1.5,page.props.height/1.5
    local mid=Skin.headerHeight/2
    Skin.art(page,"hz_bg_01",w/2,h/2,w,h)
    D.put(page,D.label("角色属性",36,"#FFFFFF","#204E85"),110,mid,176,54)
    local level=D.put(page,D.label("",25,"#FFFFFF","#204E85","hero_panel_level"),264,mid,148,48)
    local power=D.put(page,D.label("",36,"#FFE58B","#75431E","hero_panel_power"),486,mid,288,54)
    Skin.closeButton(page,"hero_panel_close",options.close,options.press,58,11,mid-29,"hz_btn_03")

    local inset=24
    local width=w-2*inset
    local body=UI.Panel{position="absolute",left=inset*1.5,right=inset*1.5,
        top=(Skin.headerHeight+6)*1.5,bottom=21,gap=9}
    page:AddChild(body)

    local values={}
    -- 1080 × 1920 设计稿。标题行和数值行固定居中，换数字时不让整列上下跳动。
    local main=UI.Row{id="hero_panel_main",height=138,alignItems="center"}
    Skin.art(main,"jb_bg_01",width/2,46,width,92)
    for i,key in ipairs(View.main) do
        if i>1 then main:AddChild(UI.Panel{width=2,height=90,backgroundColor="#87B4D3"}) end
        local box=UI.Panel{flexBasis=0,flexGrow=1,alignItems="center",justifyContent="center",gap=6}
        local name=UI.Row{id="hero_panel_name_"..key,alignItems="center",gap=10,height=48}
        name:AddChild(icon(key,"hp",42))
        name:AddChild(label(nil,View.name(key),32,"#396489"))
        box:AddChild(name)
        values[key]=label("hero_panel_"..key,"",44)
        local number=UI.Panel{id="hero_panel_value_"..key,height=62,alignItems="center",justifyContent="center"}
        number:AddChild(values[key])
        box:AddChild(number)
        main:AddChild(box)
    end
    body:AddChild(main)
    local gap=8
    local tabWidth=(width-gap*(#View.tabs-1))/#View.tabs
    local tabs=UI.Row{height=81,gap=gap*1.5}
    body:AddChild(tabs)
    ---@type table<number, Panel>
    local buttons={}
    ---@type table<number, Widget>
    local lists={}
    local active
    local function selectTab(kind)
        if active==kind then return end
        for _,tab in ipairs(View.tabs) do
            local on=tab.kind==kind
            if not active or on or tab.kind==active then
                local b=buttons[tab.kind]
                b:ClearChildren()
                Skin.tab(b,tabWidth/2,27,tab.title,on,false,tabWidth,54)
                lists[tab.kind]:SetVisible(on)
            end
        end
        active=kind
    end
    for _,tab in ipairs(View.tabs) do
        local kind=tab.kind
        local button=UI.Panel{id="hero_panel_tab_"..kind,width=tabWidth*1.5,height=81,
            onClick=function() selectTab(kind) end}
        buttons[kind]=button
        tabs:AddChild(button)
        local scroll=options.createScroll("hero_panel_list_"..kind)
        -- 列表可见高度 392，首尾各显示五个完整条目。
        local list=UI.Panel{width="100%",gap=8}
        for _,key in ipairs(View.lists[kind]) do
            local row=UI.Row{height=72,alignItems="center",gap=12,paddingHorizontal=26}
            Skin.art(row,"js_bg_02",width/2,24,width,48)
            row:AddChild(icon(key,kind==1 and "atk" or "def",42))
            row:AddChild(label(nil,View.name(key),32))
            row:AddChild(UI.Panel{flexGrow=1})
            values[key]=label("hero_panel_"..key,"",32)
            row:AddChild(values[key])
            list:AddChild(row)
        end
        scroll:AddChild(list)
        lists[kind]=scroll
        body:AddChild(scroll)
    end
    selectTab(View.tabs[1].kind)
    local current
    return function(panel,preview)
        if current==panel then return end
        current=panel
        local view=View.read(panel)
        level:SetText((preview and "预览 · " or "").."等级 "..view.level)
        local value=tostring(view.power)
        power:SetStyle{fontSize=math.min(36,math.floor(340/(2.6+#value*0.65)))}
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
