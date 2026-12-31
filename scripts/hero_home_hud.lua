-- 征战专用。坐标按 main.png 的 720 宽标注，实际布局换算至 1080。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local GD=require("gamedata")
local Cloud=require("cloudsave")
local Resources=require("hero_resources")
local Attr=require("hero_attributes")
local M={}
local ink,cream="#482918","#FFF4D4"
local function at(root,node,x,y,w,h)
    node:SetStyle{position="absolute",left=x*1.5,top=y*1.5,width=w*1.5,height=h*1.5}
    root:AddChild(node)
    return node
end
local function box(root,x,y,w,h,bg,r,edge,id,click)
    return at(root,UI.Panel{id=id,backgroundColor=bg,borderRadius=(r or 0)*1.5,
        borderWidth=edge and 3 or 0,borderColor=edge,pointerEvents=click and "auto" or "none",
        onClick=click},x,y,w,h)
end
local unit=1.5/Theme.FontSize(1)
local function label(root,id,value,x,y,w,h,n,color,align,edge)
    return at(root,UI.Label{id=id,text=value,fontSize=n*unit,fontWeight="bold",fontColor=color or ink,
        lineHeight=1.05,textAlign=align or "center",verticalAlign="middle",whiteSpace="nowrap",
        textStroke=edge and {width=3,color=edge},pointerEvents="none"},x,y,w,h)
end
local function set(widget,text,n)
    if widget.props.text==text then return end
    local face=Theme.FontFace(nil,"bold")
    while n>12 and UI.MeasureTextWidth(text,Theme.FontSize(n*unit),face)>widget.props.width-2 do n=n-1 end
    widget:SetStyle{fontSize=n*unit}
    widget:SetText(text)
end
local function identity(host,powerBar)
    local name=label(host,"home_nickname","",109,9,94,38,23,"#FFFCF2","left",ink)
    local face=Theme.FontFace(nil,"bold")
    local function show(value)
        -- 保留短昵称的原布局，长昵称向右借用战力栏后的空白。
        local n=23
        local function width() return math.ceil(UI.MeasureTextWidth(value,Theme.FontSize(n*unit),face)/1.5) end
        while n>18 and width()>180 do n=n-1 end
        while width()>180 do
            local pos=utf8.offset(value,-2)
            if not pos then break end
            value=value:sub(1,pos-1).."…"
        end
        local w=math.max(94,width()+3)
        name:SetStyle{width=w*1.5,fontSize=n*unit}
        name:SetText(value)
        powerBar:SetStyle{left=(115+w)*1.5}
    end
    show("新手封神助手")
    local uid=Cloud.GetUserId()
    -- 诊断：区分「GetUserNickname 根本没回调」和「回调了但昵称是空串」两类问题。
    local netMode="n/a"
    pcall(function() if type(IsNetworkMode)=="function" then netMode=tostring(IsNetworkMode()) end end)
    print("[nick] 查询开始 uid=",tostring(uid),"uidType=",type(uid),
        "fn=",type(GetUserNickname),"netMode=",netMode)
    if not uid or tostring(uid)=="0" or uid=="" or not GetUserNickname then
        print("[nick] 跳过：uid 无效或无 GetUserNickname")
        return
    end
    local ok,err=pcall(GetUserNickname,{userIds={uid},onError=function(code)
        print("[nick] onError code=",tostring(code))
    end,onSuccess=function(rows)
        local info=type(rows)=="table" and rows[1]
        print("[nick] onSuccess rowsType=",type(rows),"n=",(type(rows)=="table" and #rows or "-"),"infoType=",type(info))
        if not name.parent then print("[nick] 控件已销毁") return end
        if type(info)~="table" then print("[nick] info 非 table") return end
        if info.userId~=nil and tostring(info.userId)~=tostring(uid) then
            print("[nick] userId 不匹配 info=",tostring(info.userId),"uid=",tostring(uid)) return
        end
        local value=info.nickname
        print("[nick] nickname type=",type(value),"value=",tostring(value))
        if type(value)~="string" or not utf8.len(value) then print("[nick] nickname 非法/空") return end
        value=value:gsub("　"," "):gsub("%s+"," "):gsub("%c",""):match("^%s*(.-)%s*$")
        if value~="" then show(value) print("[nick] 已应用昵称")
        else print("[nick] 清洗后为空串（TapTap 侧无资料？）") end
    end})
    print("[nick] pcall ok=",tostring(ok),"err=",tostring(err))
end
local function wallet(root,go,bindPressFeedback)
    local fields={}
    local rules=require("hero_resources_config").rules
    local ids={require("hero_rune_config").pool.coin[1],rules.crystalItemId,rules.energyItemId}
    local ornament=require("hero_realm_skin").ornament
    for i,id in ipairs(ids) do
        local x=105+(i-1)*145
        -- 数量和加号分开命中，避免点击加号时再冒泡触发道具详情。
        box(root,x+10,61,131,27,{46,57,59,238},14)
        local b
        b=box(root,x,54,105,42,nil,nil,nil,"home_money_"..id,function()
            go("currency",id,b)
        end)
        -- 顶栏只取道具原图，奖励和背包仍按配置播放框特效。
        at(b,require("hero_icon")("rewards",Resources.item(id).icon,52),0,3,35,35)
        fields[id]=label(b,"home_amount_"..id,"",33,3,78,34,16,"#FFF9DE")
        local plus=box(root,x+105,54,40,42,nil,nil,nil,"home_plus_"..id,function()
            -- 封神石可直接定位每日免费商品。金锭没有对应货位，和灵晶一样查看实际来源。
            go(id==rules.energyItemId and "treasure" or "currency",id,b)
        end)
        local face=at(plus,UI.Panel{pointerEvents="none"},8,6.5,28,28)
        require("hero_dialog").symbol(face,"plus",14,14,28)
        bindPressFeedback(plus,face,1.12)
    end
    return function(state)
        for id,w in pairs(fields) do
            local amount=tonumber(Resources.balance(state,id))
            set(w,GD.fmtNum(amount),16)
        end
    end
end

function M.build(stage,page,go,bindPressFeedback)
    local profile=at(stage,UI.Panel{id="home_identity",pointerEvents="box-none",visible=false},0,0,560,96)
    local portrait=box(profile,0,0,101,96,nil,0,nil,"home_avatar",function() go("profile") end)
    local art=require("hero_profile_art")
    local looks=require("hero_profile")
    local signature
    local function refreshPortrait(g)
        local v=looks.view(g)
        local key=table.concat({v.mask.wear,v.frame.wear,v.title.wear,v.red and 1 or 0},"/")
        if key==signature then return end
        signature=key
        portrait:ClearChildren()
        art.avatar(portrait,51,50,88,v.mask.wear,v.frame.wear)
        art.title(portrait,51,87,104,v.title.wear)
        if v.red then require("hero_auto_fx").diamond(portrait,88,19,"profile_new") end
    end
    box(profile,1,6,32,32,"#285554",16,"#FFE293")
    local level=label(profile,"home_level","",1,6,32,32,16,cream)
    local powerBar=require("hero_dialog").powerBadge(profile,314,18,210,"战力:","home_power")
    identity(profile,powerBar)
    local balance=wallet(profile,go,bindPressFeedback)
    local S=require("hero_scroll_skin")
    local navy="#234C73"
    page:SetStyle{backgroundColor="#E0F1F6"}
    local growth=box(page,0,0,720,55,nil)
    S.art(growth,"js_bg_02",360,27.5,720,55)
    box(growth,0,0,720,2,"#467CA5")
    box(growth,0,54,720,1,"#84B2D1")
    local rank=label(growth,"home_realm","",20,4,183,47,22,navy,"left")
    local experience=require("hero_progress_bar")(growth,452,29.5,484,25,0)
    local xp=require("hero_dialog").progressText(label(growth,"home_exp","",218,13.5,468,32,16,"#FFFFFF","center","#123353"))
    S.art(page,"jb_bg_01",360,220.5,655,249)
    local attrs=box(page,0,55,720,49,nil,0,nil,"hero_profile",function()go("attr")end)
    local values={}
    for i,key in ipairs({"hpMax","atk","def","speed"}) do
        local x=37+157*(i-1)
        label(attrs,nil,({"生命","攻击","防御","速度"})[i],x,3,44,44,17,"#396C95","left")
        values[key]=label(attrs,"home_"..key,"",x+46,3,100,44,18,navy,"left")
    end
    require("hero_realm_skin").ornament(attrs,671,26,30,30,function(path,rect)
        rect(0,0,30,30,15,0x3976A9)
        rect(7,6,12,12,6,nil,0xFFFFFF,2.5)
        path({17,16,24,23},nil,0xFFFFFF,3)
    end)
    local previous,previousSection
    local function sync()
        local section=GD.main and GD.main.heroResources
        if not profile:IsVisible() or not section or not section.gear then return end
        -- 换阵可以只更新主档 pets。复用战斗面板缓存的失效条件。
        local panel=require("hero_gear_battle").panel()
        if panel==previous and section==previousSection then return end
        refreshPortrait(section.gear)
        local a=section.actor
        local actor={profession=tonumber(a.profession),title=tonumber(a.title),
            level=tonumber(a.level),experience=tonumber(a.experience)}
        local _,_,limit=require("hero_origin").check(actor)
        local title=require("hero_realm_config").titles[actor.title].name
        set(level,tostring(actor.level),16)
        set(rank,actor.level.."级 · "..title,22)
        experience(actor.experience/math.max(1,limit))
        set(xp,actor.experience.." / "..limit,16)
        balance(section)
        previousSection=section
        if panel==previous then return end
        powerBar:SetPower(require("hero_power").calculate(panel))
        for key,w in pairs(values) do set(w,GD.fmtNum(Attr.get(panel,key)),18) end
        previous=panel
    end
    return profile,sync
end

return M
