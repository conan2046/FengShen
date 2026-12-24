-- 征战和行囊共用同一份升级状态。计时以存档中的绝对到期时间为准。
local UI=require("urhox-libs/UI")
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
local palette=require("hero_gear_view_config").palette
local ink={83,44,22,255}
local white={255,249,223,255}
local view=require("hero_world_view_config")
local access=require("hero_item_access_ui")
-- 720 逻辑像素统一换算到 1080 设计坐标。两入口和所有状态共用下面的节点。
local unit=1.5
local panelW,panelH=564*unit,856*unit
local center=panelW/2
local rowW,rowH=506*unit,44*unit
local rowGap=6*unit
local timeY,stockY=620*unit,679*unit
local btnW,btnH=177*unit,66*unit
local leftX,rightX=center-130*unit,center+130*unit
local buttonY=panelH-98*unit

local function text(str,w,h,size,color,stroke,align)
    return UI.Label{width=w,height=h,text=str,fontSize=size,fontWeight="bold",lineHeight=1.05,
        fontColor=color or ink,verticalAlign="middle",textAlign=align or "center",whiteSpace="nowrap",
        textStroke=stroke and {width=2,color=stroke},pointerEvents="none"}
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
        gap=7,borderWidth=3,borderRadius=9,borderColor={88,43,22,255},
        backgroundGradient=video and {type="linear",direction="to-bottom",
            from={225,174,88,255},to={171,105,43,255}} or require("hero_realm_skin").primaryGradient(),onClick=callback}
    if video then
        button:AddChild(UI.Panel{width=31*unit,height=31*unit,backgroundImage=GD.cfg.assets.ui_ad,
            backgroundFit="contain",pointerEvents="none"})
    end
    button:AddChild(text(title,video and 144 or 220,68,video and 28 or 32,white,"#5A2A15"))
    return place(parent,button,x,y,btnW,btnH)
end

local function scrollIcon(side)
    return require("hero_icon")("rewards",require("hero_reward_view").describe(config.itemId).icon,side)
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
    local box=UI.Panel{width=642*unit,height=425*unit,backgroundImage="image/fengshen_ui/panel_sliced.png",
        backgroundFit="sliced",backgroundSlice={90,112,90,112},onClick=function() end}
    box.RenderSlicedImage=opt.renderSlices
    place(box,text("加速",500,70,40),481,69,500,70)
    place(box,UI.Panel{id="hero_world_quick_close",backgroundImage="image/xmfs_btn_08.png",
        backgroundFit="contain",onClick=close},890,68,56,56)
    local tile=UI.Panel{onClick=info.sources,alignItems="center",justifyContent="center",backgroundColor={104,62,135,255},
        borderColor={175,109,206,255},borderWidth=5,borderRadius=15}
    tile:AddChild(scrollIcon(112))
    place(box,tile,481,191,132,132)
    local track=UI.Panel{backgroundColor={114,64,28,42},borderRadius=12,alignItems="center",justifyContent="center"}
    local amount=text("",260,56,45)
    track:AddChild(amount)
    place(box,track,481,347,332,56)
    local function step(id,cx,delta,image)
        local button=UI.Panel{id="hero_world_"..id,onClick=function()
            if dialog==info and info.quick==layer then
                info.count=math.max(0,info.count+delta)
                info.refresh()
            end
        end}
        local side=delta<0 and 82 or 66
        place(button,UI.Panel{backgroundImage=image,backgroundFit="contain",pointerEvents="none"},33,35,side,side)
        place(box,button,cx,347,44*unit,47*unit)
    end
    step("minus",318,-1,GD.cfg.assets.ui_btn_minus)
    step("plus",646,1,GD.cfg.assets.ui_btn_plus)
    local times=UI.Row{justifyContent="center",alignItems="center",backgroundColor={123,73,32,34},borderRadius=9}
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
        amount:SetText(info.count.."/"..info.need)
        now:SetText("升级时间 "..formatTime(info.left))
        reduced:SetText("（"..formatTime(info.count*config.seconds).."）")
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
        elseif message.world>info.level then opt.notify("世界等级提升至 "..message.world,"info")
        else opt.notify("升级时间减少"..view.reduceMinutes.."分钟","info") end
    end)
end

local function build(opt,info,close,upgrade)
    local overlay=UI.Panel{id="hero_world_overlay",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        zIndex=410,backgroundColor={15,9,4,142},onClick=close,justifyContent="center",alignItems="center"}
    local box=UI.Panel{id="hero_world_panel",width=panelW,height=panelH,paddingTop=74*unit,
        alignItems="center",onClick=function() end}
    local skin=require("hero_realm_skin")
    skin.paper(box,opt)
    skin.heading(box,"世界等级","hero_world_close",close)
    local bar=UI.Row{id="hero_world_columns",width=rowW,height=44*unit,backgroundColor={119,77,45,37},
        borderRadius=6,alignItems="center"}
    bar:AddChild(text("当前等级 "..info.level,424,56,25))
    bar:AddChild(text("›",48,56,34))
    bar:AddChild(text(info.next and ("下一等级 "..(info.level+1)) or "已满级",rowW-472,56,25))
    box:AddChild(bar)
    local list=UI.Panel{id="hero_world_rows",width=rowW,height=9*rowH+8*rowGap,marginTop=12*unit,gap=rowGap}
    for index=info.current[1]+2,math.min(#info.current,info.current[1]+10) do
        local q=index-2
        local c=assert(palette[q],"未配置装备品质")
        local shade=assert(view.colors[view.backgrounds[q]],"未配置世界等级品质底色")
        local row=UI.Panel{id="hero_world_quality_"..q,width=rowW,height=rowH,flexShrink=0,
            backgroundColor=shade.fill,borderWidth=2,borderColor=shade.edge}
        local size=math.min(23,math.floor(134/utf8.len(c.name)))
        local cy=rowH/2-2
        place(row,text(c.name,158,50,size,c.fill,c.outline,"left"),91,cy,158,50)
        place(row,text(percent(info.current[index]),176,50,23,white,"#402613"),242,cy,176,50)
        place(row,text(info.next and percent(info.next[index] or 0) or "—",176,50,23,white,"#402613"),620,cy,176,50)
        list:AddChild(row)
    end
    box:AddChild(list)
    local strip=UI.Row{id="hero_world_time",justifyContent="center",alignItems="center",
        borderRadius=6,backgroundColor={117,72,39,44}}
    local running=info.endsAt~=nil
    place(box,strip,center,timeY,359*unit,44*unit)
    if not info.next then
        strip:AddChild(text("已满级",410,48,28,white,"#754219"))
    elseif running then
        local timer=text("",520,54,25,{255,246,154,255},"#754219")
        strip:AddChild(timer)
        local stock=UI.Panel{id="hero_world_stock",onClick=info.sources}
        -- 图集含透明边，图标按原尺寸居中，点击区保持 146×30。
        place(stock,scrollIcon(40*unit),33,22.5,40*unit,40*unit)
        local balance=place(stock,text("",148,45,21,ink),142,22.5,148,45)
        place(box,stock,rightX,stockY,146*unit,30*unit)
        local reduce=action(box,"reduce","减"..view.reduceMinutes.."分钟",leftX,buttonY,function() playVideo(info) end,true)
        local dot=UI.Panel{position="absolute",top=-13,right=-11,width=21,height=21,
            rotate=45,transformOrigin="center",backgroundColor={235,24,19,255},borderWidth=3,
            borderColor={70,25,8,255},pointerEvents="none"}
        reduce:AddChild(dot)
        local charge=place(box,text("",336,39,22,{50,123,44,255}),leftX,buttonY+56*unit,336,39)
        action(box,"speed","加速",rightX,buttonY,function()
            if pendingVideo then return end
            if info.balance==0 then info.sources() else quick(info,upgrade) end
        end)
        function info.refresh()
            local now=battle.now()
            local remaining,nextAt=gear.worldCharges(info.gear,now)
            local seconds=math.max(0,(nextAt-now+999)//1000)
            local countdown=seconds>0 and string.format("  %02d:%02d:%02d恢复",seconds//3600,seconds//60%60,seconds%60) or ""
            charge:SetText(pendingVideo and "等待播放结果" or ("充能 "..remaining.."/"..view.limit..countdown))
            local available=remaining>0 and not pendingVideo
            reduce:SetStyle{opacity=available and 1 or .55}
            dot:SetVisible(available)
            info.left=math.max(0,(info.endsAt-now+999)//1000)
            info.need=(info.left+config.seconds-1)//config.seconds
            timer:SetText("升级中 "..formatTime(info.left>=3600 and info.left//60*60 or info.left))
            balance:SetStyle{fontColor=info.balance<info.need and {194,38,27,255} or ink}
            local s=require("hero_detail_ui").amount(info.need,info.balance)
            balance:SetText(s)
            if info.updateQuick then info.updateQuick() end
        end
        info.refresh()
    else
        strip:AddChild(text("升级时间 "..formatTime(info.duration),520,54,24,{255,246,154,255},"#754219"))
        local track=UI.Panel{borderRadius=6,backgroundColor={97,57,33,255},alignItems="center",justifyContent="center",onClick=info.sources}
        track:AddChild(UI.Panel{position="absolute",left=3,top=3,borderRadius=4,width=569*math.min(1,info.balance/info.need),
            height=30,backgroundColor={237,173,55,255},pointerEvents="none"})
        local amount=require("hero_detail_ui").amount(info.need,info.balance)
        track:AddChild(text(amount,555,35,20,info.balance<info.need and "#FFAC92" or white,"#63351B"))
        place(box,track,435,stockY,383*unit,24*unit)
        local crystal=UI.Panel{id="hero_world_stock",alignItems="center",justifyContent="center",onClick=info.sources}
        crystal:AddChild(require("hero_icon")("rewards",resources.item(info.material).icon,55))
        place(box,crystal,135,stockY,40*unit,40*unit)
        action(box,"upgrade","提升",center,buttonY,upgrade)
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
    if g.endsAt and tonumber(g.endsAt)<=battle.now() then
        local ok,msg=battle.change({action="world"})
        if not ok then opt.notify(msg);return end
    end
    local state=require("hero_resource_save").read(GD.main)
    local level=state.gear.world
    local row=worlds[level]
    local endsAt=state.gear.endsAt
    local info={level=level,current=config.rows[level],next=config.rows[level+1],opt=opt,endsAt=endsAt,
        duration=row.time,gear=state.gear,
        material=row.cost[1],balance=resources.balance(state,endsAt and config.itemId or row.cost[1]),need=row.cost[2]}
    local function close()
        if dialog==info then M.close() end
    end
    function info.sources()
        if dialog~=info then return end
        access.open(opt,endsAt and config.itemId or row.cost[1],function(route)
            if dialog~=info then return end
            close()
            if opt.go then opt.go(route) end
        end)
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
    dialog=info
end

function M.tick()
    local info=dialog
    if not info or not info.endsAt then return end
    local left=(info.endsAt-battle.now()+999)//1000
    if left<=0 then M.open(info.opt)
    elseif left~=info.left then info.refresh() end
end

return M
