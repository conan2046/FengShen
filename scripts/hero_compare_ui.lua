-- 掉落对比。数值均按 1080 设计宽，双卡各 302 逻辑像素，品质独立着色。
local UI=require("urhox-libs/UI")
local colors=require("hero_compare_config")
local up=require("ui_up_arrow")
local ink={66,39,21,255}
local muted={121,84,49,255}
local function text(id,value,w,h,size,color,align,stroke)
    return UI.Label{id=id,text=value,width=w,height=h,fontSize=size,fontWeight=stroke and "bold" or "normal",
        lineHeight=1.06,textAlign=align or "left",verticalAlign="middle",fontColor=color or ink,
        textStroke=stroke and {width=2,color=stroke} or nil,
        whiteSpace="nowrap",pointerEvents="none",flexShrink=0}
end
local function action(id,title,w,primary,cb)
    local b=UI.Panel{id="equipment_recommend_"..id,width=w,height=96,borderRadius=10,borderWidth=4,
        borderColor={73,39,21,255},backgroundGradient=primary and require("hero_realm_skin").primaryGradient()
            or {type="linear",direction="to-bottom",from={221,187,138,255},to={176,137,95,255}},
        justifyContent="center",alignItems="center",onClick=cb}
    b:AddChild(text(nil,title,w-8,66,31,{255,244,212,255},"center","#54291B"))
    return b
end

local function frame(host,key,q,h)
    local border=q.rim
    if q.glow then
        for i=1,3 do
            local pad=i*4
            local glow=UI.Panel{position="absolute",left=-pad,top=-pad,width=453+pad*2,height=h+pad*2,
                borderColor={border[1],border[2],border[3],math.floor(144/i)},borderWidth=5,
                borderRadius=6+pad,pointerEvents="none"}
            if glow.Animate then glow:Animate{loop=true,duration=1.65,keyframes={
                [0]={opacity=0.45},[0.5]={opacity=1},[1]={opacity=0.45}}} end
            host:AddChild(glow)
        end
    end
    local outer=UI.Panel{id=key.."_card",width=453,height=h,backgroundColor=border,
        borderWidth=4,borderRadius=9,borderColor={66,39,32,255},alignItems="center",justifyContent="center"}
    local paper=UI.Panel{width=433,height=h-20,borderWidth=2,borderColor={137,91,55,255},
        backgroundColor={241,220,184,255},paddingTop=21,paddingBottom=32,alignItems="center"}
    outer:AddChild(paper)
    host:AddChild(outer)
    return paper
end

local function line(panel)
    panel:AddChild(UI.Panel{width=379,height=3,backgroundColor={174,124,72,126},marginVertical=10})
end
local function header(panel,key,item,q)
    local head=UI.Row{width=375,height=175,alignItems="center"}
    local meta=UI.Panel{width=232,gap=3}
    meta:AddChild(text(key.."_name",item.name,232,53,math.min(30,math.floor(168/utf8.len(item.name))),q.fill,nil,q.outline))
    meta:AddChild(text(key.."_quality","【"..item.qualityName.."】",232,40,23,q.fill,nil,q.outline))
    meta:AddChild(text(nil,item.slotName,232,35,21,muted))
    meta:AddChild(text(key.."_level",item.level.." 装备等级",232,38,23))
    head:AddChild(meta)
    head:AddChild(UI.Panel{width=147,height=154,backgroundImage=item.icon,backgroundFit="contain",pointerEvents="none"})
    panel:AddChild(head)
    line(panel)
end
local function attributes(panel,key,item,other,opt,height,content)
    local body=UI.Panel{width=375,height=content,flexShrink=0}
    for _,row in ipairs(item.rows) do
        if row.firstExtra then line(body) end
        local r=UI.Row{width=375,height=42,alignItems="center"}
        local value=row.display
        r:AddChild(text(nil,row.name,197,42,math.min(24,math.floor(144/utf8.len(row.name)))))
        r:AddChild(text(key.."_"..row.key,value,139,42,math.min(24,math.floor(163/#value)),ink,"right"))
        local before=other and other.values[row.key]
        if before and before~=row.value then
            local id=key.."_diff_"..row.key
            if row.value>before then r:AddChild(up.Create(31,{id=id,marginLeft=8}))
            else r:AddChild(UI.Panel{id=id,width=31,height=31,marginLeft=8,backgroundFit="contain",
                backgroundImage="image/zl_ys_04.png",pointerEvents="none"}) end
        elseif other and not before and row.extra then
            r:AddChild(text(key.."_added_"..row.key,"新",39,40,19,{21,138,44,255},"right"))
        end
        body:AddChild(r)
    end
    if item.gems then
        local slots=UI.Row{width=375,height=84,alignItems="center",gap=12,flexShrink=0}
        slots:AddChild(text(nil,"宝石",86,42,25,muted))
        for i,id in ipairs(item.gems) do
            local gem=UI.Panel{id=key.."_gem_"..i,width=76,height=80,alignItems="center",
                onClick=function(cell) require("hero_item_access_ui").detail(opt.root,id,cell) end}
            gem:AddChild(require("hero_reward_ui").itemIcon(require("hero_reward_view").describe(id),56))
            gem:AddChild(text(nil,(id%1000).."级",76,24,21,ink,"center"))
            slots:AddChild(gem)
        end
        body:AddChild(slots)
    end
    if content>height then
        local scroll=UI.ScrollView{width=375,height=height,scrollY=true,showScrollbar=false}
        if opt.setupScroll then opt.setupScroll(scroll) end
        scroll:AddChild(body)
        panel:AddChild(scroll)
    else panel:AddChild(body) end
end
return function(opt,view,choose)
    local width=view.worn and not view.inspect and 924 or 453
    local top=math.max(40,opt.modalTop and opt.modalTop() or 685)
    local limit=opt.sh-top-40
    local overlay=UI.Panel{id="equipment_recommend_overlay",position="absolute",left=0,top=0,
        width=opt.sw,height=opt.sh,zIndex=180,backgroundColor={15,9,4,53},onClick=function()choose("keep")end}
    local box=UI.Row{id="equipment_recommend_panel",position="absolute",left=(opt.sw-width)/2,
        top=top,width=width,height=0,gap=18,alignItems="flex-start",onClick=function()end}
    -- 左右卡共用同一条上沿、属性起点和下沿。只让属性区滚动。
    local function contentHeight(item)
        return #item.rows*42+(item.hasExtra and 23 or 0)+(item.gems and 84 or 0)
    end
    local actionHeight=view.worn and 194 or 139
    local h=view.inspect and math.min(limit,326+contentHeight(view.worn))
        or math.min(limit,math.max(view.worn and 718 or 586,
            326+actionHeight+math.max(contentHeight(view.new),view.worn and contentHeight(view.worn) or 0)))
    local function card(item,other,new)
        local key="equipment_recommend_"..(new and "new" or "worn")
        local content=contentHeight(item)
        local fixed=326+(new and actionHeight or 0)
        local host=UI.Panel{width=453,height=h,flexShrink=0}
        local q=item.palette or colors[item.quality]
        local panel=frame(host,key,q,h)
        header(panel,key,item,q)
        local bar=UI.Row{id=key.."_power",width=390,height=44,alignItems="center",
            justifyContent="center",backgroundColor={255,248,218,174}}
        if new then
            local delta=view.delta
            local n=(delta>0 and "+" or "")..tostring(delta)
            bar:AddChild(text(nil,"战力",123,44,24,ink,"center"))
            bar:AddChild(text("equipment_recommend_power_increase",n,206,44,math.min(28,math.floor(227/#n)),
                delta<0 and {254,71,67,255} or {42,227,55,255},"center",delta<0 and "#6C1200" or "#115B00"))
        else bar:AddChild(text(nil,"当前装备",380,44,23,ink,"center")) end
        panel:AddChild(bar)
        panel:AddChild(UI.Panel{height=6})
        attributes(panel,key,item,other,opt,h-fixed,content)
        if new then
            panel:AddChild(UI.Panel{flexGrow=1})
            line(panel)
            if other then
                local check=UI.Row{id="equipment_recommend_auto",width=390,height=56,gap=9,alignItems="center",
                    justifyContent="center",onClick=function()choose("toggle")end}
                local boxMark=UI.Panel{width=37,height=37,borderWidth=3,borderColor=muted,
                    backgroundColor={65,42,24,255},alignItems="center",justifyContent="center"}
                if view.auto then boxMark:AddChild(UI.Panel{width=30,height=30,backgroundImage="image/evolution/Icon_SelectedTick_Default.png",backgroundFit="contain",pointerEvents="none"}) end
                check:AddChild(boxMark)
                check:AddChild(text(nil,"替换后自动分解原装备",307,50,22,muted))
                panel:AddChild(check)
            end
            panel:AddChild(UI.Panel{height=14})
            local buttons=UI.Row{width=390,height=96,gap=18,justifyContent="center"}
            buttons:AddChild(action("dismantle","分解",153,false,function()choose("dismantle")end))
            buttons:AddChild(action("confirm",other and "替换" or "穿戴",211,true,function()choose("equip")end))
            panel:AddChild(buttons)
        end
        box:AddChild(host)
    end
    if view.worn then card(view.worn,nil,false) end
    if view.new then card(view.new,view.worn,true) end
    box:SetStyle{height=h}
    overlay:AddChild(box)
    opt.root:AddChild(overlay)
    return overlay
end
