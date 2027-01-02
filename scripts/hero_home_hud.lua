-- 征战专用。坐标按 main.png 的 720 宽标注，实际布局换算至 1080。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local GD=require("gamedata")
---@type fun(): (integer|string)?
local getUserId=require("cloudsave").GetUserId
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
-- 登录 ID 是整数，昵称响应中的同一个 ID 可能是浮点数。长字符串 ID 不经浮点转换。
local function accountKey(id)
    if type(id)=="number" then return tostring(math.tointeger(id) or id) end
    if type(id)=="string" then return id:match("^(%d+)%.0+$") or id end
end
local function nicknameFor(rows,key)
    if type(rows)=="table" then
        if type(rows.nicknames)=="table" then rows=rows.nicknames end
        for _,row in ipairs(rows) do
            if type(row)=="table" and (accountKey(row.userId)==key or (#rows==1 and row.userId==nil)) then
                local value=row.nickname
                if type(value)=="string" and utf8.len(value) then
                    value=value:gsub("　"," "):gsub("%s+"," "):gsub("%c",""):match("^%s*(.-)%s*$")
                    if value~="" then return value end
                end
                return nil,"昵称为空或无效"
            end
        end
        if #rows>0 then return nil,"返回的账号 ID 不匹配" end
    end
    return nil,"未返回本账号资料"
end
local function identity(host)
    local name=label(host,"home_nickname","",109,9,94,38,23,"#FFFCF2","left",ink)
    local face=Theme.FontFace(nil,"bold")
    local function show(value)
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
    end
    local fallback="新手封神助手"
    local uid,nickname,pending,recheck
    local nextCheck,nextTry,attempt=0,0,0
    local delays={1,3,8}
    local function failed(reason)
        print("[nick] 查询未完成",attempt,reason)
        pending=nil
        nextTry=time:GetElapsedTime()+(delays[attempt] or 10)
    end
    local function request(now)
        recheck=false
        attempt=attempt+1
        local ticket={key=accountKey(uid),deadline=now+6}
        pending=ticket
        print("[nick] 发起查询",attempt)
        local function finish(rows,reason)
            if pending~=ticket or not name.parent or not host.parent then return end
            if accountKey(getUserId())~=ticket.key then
                pending=nil
                nextCheck=0
                return
            end
            if reason then return failed(reason) end
            local value,err=nicknameFor(rows,ticket.key)
            if not value then return failed(err) end
            pending,nickname=nil,value
            show(value)
            print("[nick] 已应用昵称")
        end
        local ok=pcall(GetUserNickname,{userIds={uid},onSuccess=finish,
            onError=function(code) finish(nil,"接口错误 "..tostring(tonumber(code) or "unknown")) end})
        if not ok then finish(nil,"调用异常") end
    end
    -- 首页与个人信息共用一次查询。只有打开面板时才能在自动重试用尽后补查。
    local function read(open)
        local now=time:GetElapsedTime()
        if open or now>=nextCheck then
            local id=getUserId()
            if accountKey(id)~=accountKey(uid) then
                uid,nickname,pending,recheck=id,nil,nil,false
                attempt,nextTry=0,0
                show(fallback)
                if id and type(GetUserNickname)~="function" then print("[nick] 等待昵称接口") end
            end
            nextCheck=now+(nickname and 5 or 1)
            if pending and now>=pending.deadline then failed("等待回调超时") end
            if uid and not nickname and not pending then
                if open then recheck=true end
                if (recheck or attempt<=#delays) and now>=nextTry and type(GetUserNickname)=="function" then
                    request(now)
                end
            end
        end
        return uid,nickname or fallback
    end
    show(fallback)
    read(true)
    if not uid then print("[nick] 等待登录") end
    function name:Update() read(false) end
    return read
end
local function wallet(root,go,bindPressFeedback)
    local fields={}
    local rules=require("hero_resources_config").rules
    local ids={require("hero_rune_config").pool.coin[1],rules.energyItemId}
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
            -- 封神石定位每日免费商品，金锭查看来源。
            go(id==rules.energyItemId and "treasure" or "currency",id,b)
        end)
        local face=at(plus,UI.Panel{pointerEvents="none"},8,6.5,28,28)
        require("hero_dialog").symbol(face,"plus",14,14,28)
        bindPressFeedback(plus,face,1.12)
    end
    return function(state)
        for id,w in pairs(fields) do
            local amount=tonumber(Resources.balance(state,id))
            set(w,id==rules.energyItemId and require("hero_battle_key").format(amount) or GD.fmtNum(amount),16)
        end
    end
end

function M.build(stage,page,go,bindPressFeedback)
    local profile=at(stage,UI.Panel{id="home_identity",pointerEvents="box-none",visible=false},0,0,720,96)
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
    box(profile,1,5,40,35,"#285554",17,"#FFE293")
    local level=label(profile,"home_level","",1,5,40,35,19,cream)
    local geo=require("gameui_layout")
    local pos=geo.homeHeader()
    local powerBar=require("hero_dialog").powerBadge(profile,pos.right-pos.width/2,
        pos.top+pos.height/2,pos.width,nil,"home_power")
    function powerBar:Update()
        local current=geo.homeHeader()
        if current==pos then return end
        pos=current
        self:SetStyle{left=(pos.right-pos.width)*1.5,top=pos.top*1.5,
            width=pos.width*1.5,height=pos.height*1.5}
    end
    local readIdentity=identity(profile)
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
        label(attrs,nil,({"生命","攻击","防御","速度"})[i],x-5,3,50,44,22,"#396C95","left")
        values[key]=label(attrs,"home_"..key,"",x+46,3,100,44,22,navy,"left")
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
        set(level,tostring(actor.level),19)
        set(rank,actor.level.."级 · "..title,22)
        experience(actor.experience/math.max(1,limit))
        set(xp,actor.experience.." / "..limit,16)
        balance(section)
        previousSection=section
        if panel==previous then return end
        powerBar:SetPower(require("hero_power").calculate(panel))
        for key,w in pairs(values) do set(w,GD.fmtNum(Attr.get(panel,key)),22) end
        previous=panel
    end
    return profile,sync,readIdentity
end

return M
