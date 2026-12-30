-- 征战和行囊共用同一份升级状态。计时以存档中的绝对到期时间为准。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local GD=require("gamedata")
local battle=require("hero_gear_battle")
local config=require("hero_world_config")
local gear=require("hero_gear")
local worlds=gear.worlds
local resources=require("hero_resources")
local M={}
---@type table|nil
local dialog
local pendingVideo
-- 只记当前会话中面板展示过的等级。关窗期间结算的升级，下次打开仍可播放一次。
local shownLevel=setmetatable({},{__mode="k"})
local palette=require("hero_gear_view_config").palette
local S=require("hero_scroll_skin")
local ink="#23486C"
local white={255,249,223,255}
local view=require("hero_world_view_config")
local access=require("hero_item_access_ui")
-- 720 逻辑像素统一换算到 1080 设计坐标。两入口和所有状态共用下面的节点。
local unit=1.5
local panelW,panelH=564*unit,712*unit
local center=panelW/2
local rowW,rowH=506*unit,36*unit
local rowGap=4*unit
local timeY,stockY=496*unit,539*unit
local btnW,btnH=177*unit,66*unit
local leftX,rightX=center-130*unit,center+130*unit
local buttonY=panelH-91*unit
local materialY=buttonY-58*unit

local function text(str,w,h,size,color,stroke,align)
    return UI.Label{width=w,height=h,text=str,fontSize=size,fontWeight="bold",lineHeight=1.05,
        fontColor=color or ink,verticalAlign="middle",textAlign=align or "center",whiteSpace="nowrap",
        textStroke=stroke and {width=2,color=stroke},pointerEvents="none"}
end
-- 按粗体的实测宽度排版，短数字紧邻图标，长余额保留完整数值。
local function fit(label,value,maxWidth,size)
    if label.props.text==value then return end
    local face=Theme.FontFace(nil,"bold")
    local function measure()
        return math.ceil(UI.MeasureTextWidth(value,Theme.FontSize(size),face))+6
    end
    local w=measure()
    while w>maxWidth and size>14 do size=size-1;w=measure() end
    label:SetStyle{fontSize=size,width=math.min(w,maxWidth),flexShrink=0}
    label:SetText(value)
end
local function percent(n)
    return string.format(n%100==0 and "%.0f%%" or "%.2f%%",n/100)
end
local function formatTime(seconds)
    local parts={}
    for _,unit in ipairs({{86400,"天"},{3600,"小时"},{60,"分"},{1,"秒"}}) do
        local n=seconds//unit[1]
        if n>0 then parts[#parts+1]=n..unit[2] end
        seconds=seconds%unit[1]
    end
    return #parts==0 and "0秒" or table.concat(parts)
end

-- 面板以中心为基准，底部按钮按 720 宽原始逻辑尺寸换算。
local function place(parent,node,cx,cy,w,h)
    node:SetStyle{position="absolute",left=cx-w/2,top=cy-h/2,width=w,height=h}
    parent:AddChild(node)
    return node
end

local function action(parent,id,title,x,y,callback,video)
    local button=UI.Row{id="hero_world_"..id,justifyContent="center",alignItems="center",
        gap=7,onClick=callback}
    if video then
        button:AddChild(require("hero_entry_icons").videoIcon(31))
    end
    local caption=text("",nil,68,32,white,"#5A2A15")
    fit(caption,title,btnW-24-(video and (31*unit+7) or 0),video and 30 or 32)
    button:AddChild(caption)
    place(parent,button,x,y,btnW,btnH)
    return require("hero_scroll_skin").paint(button,video,false,caption)
end

local function scrollIcon(side,frameSide)
    local reward=require("hero_reward_ui")
    local row=require("hero_reward_view").describe(config.itemId)
    if not frameSide then return reward.plainIcon(row,side) end
    return reward.itemIcon(row,side,frameSide/unit)
end

local function quick(info,confirm)
    if dialog~=info or info.quick then return end
    local opt=info.opt
    local layer
    local function close()
        if info.quick~=layer then return end
        info.quick=nil
        info.updateQuick=nil
        info.count=nil
        layer:Destroy()
    end
    layer=UI.Panel{id="hero_world_quick",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        zIndex=420,backgroundColor={15,9,4,134},justifyContent="center",alignItems="center",onClick=close}
    local box=UI.Panel{width=642*unit,height=425*unit,onClick=function()end}
    S.frame(box,"加速","hero_world_quick_close",close,58,info.opt.bindPressFeedback)
    local tile=UI.Panel{onClick=info.sources,alignItems="center",justifyContent="center",backgroundColor={104,62,135,255},
        borderColor={175,109,206,255},borderWidth=5,borderRadius=15}
    local frameSide=132
    tile:AddChild(scrollIcon(112,frameSide))
    place(box,tile,481,191,frameSide,frameSide)
    local minusX,plusX=318,646
    local setAmount=require("hero_detail_ui").stepper(box,minusX/unit,plusX/unit,347/unit,30)
    local owned=text("",nil,44,22)
    local ownedLine=UI.Row{alignItems="center",justifyContent="center"}
    ownedLine:AddChild(owned)
    place(box,ownedLine,481,284,800,44)
    fit(owned,resources.item(config.itemId).nameCN.."  持有 "..info.balance,790,22)
    local function step(id,cx,delta)
        local button=UI.Panel{id="hero_world_"..id,onClick=function()
            if dialog==info and info.quick==layer then
                info.count=math.max(0,info.count+delta)
                info.refresh()
            end
        end}
        place(box,button,cx,347,44*unit,47*unit)
    end
    step("minus",minusX,-1)
    step("plus",plusX,1)
    local times=UI.Row{justifyContent="center",alignItems="center",backgroundColor="#CBE5F5",borderRadius=9}
    local now=text("",nil,58,25,ink)
    local reduced=text("",nil,58,25,{48,133,64,255})
    times:AddChild(now)
    times:AddChild(reduced)
    place(box,times,481,430,814,72)
    action(box,"confirm","加速",481,541,function()
        if dialog==info and info.quick==layer then confirm() end
    end)
    info.quick=layer
    info.count=math.min(info.need,info.balance)
    function info.updateQuick()
        info.count=math.min(info.count,info.need,info.balance)
        setAmount(info.count.."/"..info.need)
        fit(now,"升级时间 "..formatTime(info.left),437,25)
        fit(reduced,"（减"..formatTime(info.count*config.seconds).."）",365,25)
    end
    info.refresh()
    layer:AddChild(box)
    opt.root:AddChild(layer)
end

local function playVideo(info)
    if dialog~=info or info.quick or pendingVideo then return end
    local opt,account=info.opt,GD.main
    local now=battle.now()
    if info.endsAt<=now then M.open(opt);return end
    if gear.worldCharges(info.gear,now)==0 then opt.notify("充能恢复后可再次加速");return end
    if not opt.playWorldVideo then opt.notify("广告暂不可用");return end
    pendingVideo=info
    info.refresh()
    opt.playWorldVideo(function(success,message)
        if pendingVideo~=info then return end
        pendingVideo=nil
        if GD.main~=account then return end
        if success then
            success,message=battle.change({action="worldVideo",level=info.level,endsAt=info.endsAt})
        end
        if dialog and dialog.endsAt==info.endsAt and dialog.level==info.level then
            if success or info.endsAt<=battle.now() then M.open(dialog.opt) else dialog.refresh() end
        end
        if not success then opt.notify(message)
        elseif message.world>info.level then opt.notify("天命等级提升至 "..message.world,"info")
        else opt.notify("升级时间减少"..view.reduceMinutes.."分钟","info") end
    end)
end

-- WorldLevelImgLayer 的骨架使用整屏画布，原点在行中心。不要按行高缩小光晕。
local function upgradeEffect(row,order,info)
    local fx=UI.Spine{animation="efx_main_shijiecengji",loop=false,pma=false,pointerEvents="none"}
    local update=fx.Update
    local delay=order*.05
    function fx:Update(dt)
        if not self.spineInstance_ then
            if info.fxReady==nil then return end
            delay=delay-dt
            if delay>=0 then return end
            if not info.fxReady or not self:LoadSpine("image/effects/world_level/efx_main_shijiecengji.skel") then
                self.Update=update
                return
            end
            dt=-delay
        end
        update(self,dt)
        if self:IsAnimationComplete() then
            self:UnloadSpine()
            self.Update=update
        end
    end
    place(row,fx,rowW/2,rowH/2,720*unit,1280*unit)
end

local function build(opt,info,close,upgrade)
    local overlay=UI.Panel{id="hero_world_overlay",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        zIndex=410,backgroundColor={15,9,4,142},onClick=close,justifyContent="center",alignItems="center"}
    local box=UI.Panel{id="hero_world_panel",width=panelW,height=panelH,paddingTop=62*unit,
        alignItems="center",onClick=function() end}
    local skin=require("hero_realm_skin")
    S.frame(box,"天命等级","hero_world_close",close,54,opt.bindPressFeedback)
    local currentX,nextX=166*unit,421*unit
    local bar=UI.Panel{id="hero_world_columns",width=rowW,height=40*unit}
    skin.ornament(bar,253,20,506,40,function(path)
        path({0,0,284,0,297,20,284,40,0,40},0xB0D7F1)
        path({293,0,506,0,506,40,293,40,306,20},0xC8E5F6)
    end)
    place(bar,text("当前等级  "..info.level,nil,56,27),currentX,20*unit,340,56)
    place(bar,text(info.next and ("下一等级  "..(info.level+1)) or "已满级",nil,56,27),nextX,20*unit,245,56)
    box:AddChild(bar)
    local list=UI.Panel{id="hero_world_rows",width=rowW,height=9*rowH+8*rowGap,marginTop=10*unit,gap=rowGap}
    -- 计时中预取贴图。首次开窗恰好到期时，等真实贴图就绪后再统一开始计时。
    if (info.endsAt or info.upgraded) and cache and cache.DownloadResource then
        cache:DownloadResource("image/effects/world_level/efx_main_shijiecengji.png",function(ok)
            info.fxReady=ok
        end)
    else
        info.fxReady=true
    end
    for index=info.current[1]+2,math.min(#info.current,info.current[1]+10) do
        local q=index-2
        local shade=assert(view.colors[view.backgrounds[q]],"未配置天命等级品质底色")
        local row=UI.Panel{id="hero_world_quality_"..q,width=rowW,height=rowH,flexShrink=0,
            backgroundGradient={type="linear",direction="to-right",from=shade.fill,to=shade.tail}}
        -- 两列共用同一品质色，右列稍暗，低档与高档都保留文字对比度。
        place(row,UI.Panel{backgroundColor={61,33,29,32},pointerEvents="none"},401*unit,rowH/2,210*unit,rowH)
        place(row,UI.Panel{borderWidth=2,borderColor={72,37,31,105},pointerEvents="none"},rowW/2,rowH/2,rowW,rowH)
        if info.upgraded then upgradeEffect(row,q-info.current[1],info) end
        local name=assert(palette[q]).name
        place(row,text(name,151,48,utf8.len(name)>4 and 21 or 23,shade.text,shade.outline,"left"),91,rowH/2,151,48)
        place(row,text(percent(info.current[index]),176,48,24,white,"#38251b"),currentX,rowH/2,176,48)
        place(row,text(info.next and percent(info.next[index] or 0) or "—",176,48,24,white,"#38251b"),nextX,rowH/2,176,48)
        list:AddChild(row)
    end
    box:AddChild(list)
    local strip=UI.Row{id="hero_world_time",justifyContent="center",alignItems="center",
        borderRadius=6,backgroundColor="#C4E1F2"}
    local running=info.endsAt~=nil
    place(box,strip,center,timeY,359*unit,44*unit)
    if not info.next then
        strip:AddChild(text("已满级",410,48,28,ink))
    elseif running then
        local timer=text("",520,54,25,ink)
        strip:AddChild(timer)
        local stock=UI.Row{id="hero_world_stock",onClick=info.sources,alignItems="center",justifyContent="center",gap=3}
        stock:AddChild(scrollIcon(34*unit))
        local balance=text("",nil,48,23,ink)
        stock:AddChild(balance)
        place(box,stock,rightX,materialY,248*unit,42*unit)
        local reduce=action(box,"reduce","减少时间",leftX,buttonY,function() playVideo(info) end,true)
        local dot=UI.Panel{position="absolute",top=-13,right=-11,width=21,height=21,
            rotate=45,transformOrigin="center",backgroundColor={235,24,19,255},borderWidth=3,
            borderColor={70,25,8,255},pointerEvents="none"}
        reduce:AddChild(dot)
        local recovery=place(box,text("",336,44,22,ink),leftX,materialY,336,44)
        local charge=place(box,text("",336,43,22,{50,123,44,255}),leftX,buttonY+55*unit,336,43)
        action(box,"speed","加速",rightX,buttonY,function()
            if pendingVideo then return end
            if info.balance==0 then info.sources() else quick(info,upgrade) end
        end)
        function info.refresh()
            local now=battle.now()
            local remaining,nextAt=gear.worldCharges(info.gear,now)
            local seconds=math.max(0,(nextAt-now+999)//1000)
            recovery:SetText(seconds>0 and string.format("%02d:%02d:%02d 恢复",seconds//3600,seconds//60%60,seconds%60) or "")
            charge:SetText(pendingVideo and "等待播放结果" or ("充能上限 "..remaining.."/"..view.limit))
            local available=remaining>0 and not pendingVideo
            reduce:SetStyle{opacity=available and 1 or .55}
            dot:SetVisible(available)
            info.left=math.max(0,(info.endsAt-now+999)//1000)
            info.need=(info.left+config.seconds-1)//config.seconds
            timer:SetText("升级中 "..formatTime(info.left>=3600 and info.left//60*60 or info.left))
            balance:SetStyle{fontColor=info.balance<info.need and {194,38,27,255} or ink}
            fit(balance,GD.fmtNum(info.balance).." / "..GD.fmtNum(info.need),stock.props.width-34*unit-3,23)
            if info.updateQuick then info.updateQuick() end
        end
        info.refresh()
    else
        strip:AddChild(text("升级时间 "..formatTime(info.duration),520,54,24,ink))
        local track=UI.Panel{alignItems="center",justifyContent="center",onClick=info.sources}
        local bar=require("hero_progress_bar")(track,191.5,12,383,24,info.balance/info.need)
        local amount=text(info.balance.." / "..info.need,555,39,23,"#FFFFFF","#123353")
        track:AddChild(require("hero_dialog").progressText(amount))
        place(box,track,435,stockY,383*unit,24*unit)
        local crystal=UI.Panel{id="hero_world_stock",alignItems="center",justifyContent="center",onClick=info.sources}
        crystal:AddChild(require("hero_reward_ui").plainIcon(require("hero_reward_view").describe(info.material),55))
        place(box,crystal,135,stockY,40*unit,40*unit)
        local btn=action(box,"upgrade","提升",center,buttonY,upgrade)
        if info.balance<info.need then btn:SetStyle{opacity=.68} end
        -- 自动分解等结算可增加灵晶，进度条和提升按钮共用最新余额。
        function info.refreshBalance()
            local n=tonumber(resources.balance(GD.main.heroResources,info.material))
            if n==info.balance then return end
            info.balance=n
            bar(n/info.need)
            amount:SetText(n.." / "..info.need)
            btn:SetStyle{opacity=n<info.need and .68 or 1}
        end
    end
    if opt.bindPressFeedback then
        for _,child in ipairs(box:GetChildren()) do
            local id=child.props.id
            if id=="hero_world_upgrade" or id=="hero_world_speed" or id=="hero_world_reduce" then
                opt.bindPressFeedback(child,nil,1.05)
            end
        end
    end
    overlay:AddChild(box)
    opt.root:AddChild(overlay)
    return overlay
end

function M.active() return dialog~=nil end

function M.close()
    if dialog then
        access.close(dialog.opt.root)
        if dialog.quick then dialog.quick:Destroy() end
        dialog.overlay:Destroy()
        dialog=nil
    end
end

function M.open(opt)
    M.close()
    local g=GD.main.heroResources and GD.main.heroResources.gear
    if not g then return end
    local previous=shownLevel[GD.main] or tonumber(g.world)
    if g.endsAt and tonumber(g.endsAt)<=battle.now() then
        local ok,msg=battle.change({action="world"})
        if not ok then opt.notify(msg);return end
    end
    local state=require("hero_resource_save").read(GD.main)
    local level=state.gear.world
    local row=worlds[level]
    local endsAt=state.gear.endsAt
    local info={level=level,current=config.rows[level],next=config.rows[level+1],opt=opt,endsAt=endsAt,
        duration=row.time,gear=state.gear,upgraded=level>previous,
        material=row.cost[1],balance=resources.balance(state,endsAt and config.itemId or row.cost[1]),need=row.cost[2]}
    local function close()
        if dialog~=info then return end
        M.close()
        if opt.sourceBack then opt.sourceBack() end
    end
    function info.sources()
        if dialog~=info then return end
        access.open(opt,endsAt and config.itemId or row.cost[1],function(route)
            if dialog~=info then return end
            M.close()
            if opt.go then opt.go(route) end
        end,nil,endsAt and math.max(1,info.count or 1) or info.need)
    end
    local function upgrade()
        if dialog~=info then return end
        if endsAt and endsAt<=battle.now() then M.open(opt);return end
        if endsAt and info.balance==0 then info.sources();return end
        if endsAt and info.count==0 then opt.notify("请选择"..resources.item(config.itemId).nameCN.."数量");return end
        if info.balance<(info.count or info.need) then
            info.sources()
            return
        end
        local ok,msg=battle.change({action=endsAt and "speed" or "upgrade",level=level,count=info.count})
        if not ok then opt.notify(msg);return end
        M.open(opt)
    end
    info.overlay=build(opt,info,close,upgrade)
    access.bindShopReturn(info.overlay,function()
        if dialog~=info then return end
        if info.refreshBalance then info.refreshBalance()
        elseif endsAt<=battle.now() then M.open(opt)
        else
            info.balance=tonumber(resources.balance(GD.main.heroResources,config.itemId))
            info.refresh()
        end
    end)
    shownLevel[GD.main]=level
    dialog=info
end

function M.tick()
    local info=dialog
    if not info then return end
    if info.refreshBalance then info.refreshBalance();return end
    if not info.endsAt then return end
    local left=(info.endsAt-battle.now()+999)//1000
    if left<=0 then M.open(info.opt)
    elseif left~=info.left then info.refresh() end
end

return M
