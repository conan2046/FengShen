-- 通用物品途径浮层。只展示和导航，不处理消耗或发奖。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local routes=require("hero_item_access")
local save=require("hero_resource_save")
local GD=require("gamedata")
local Resources=require("hero_resources")
local View=require("hero_reward_view")
local M={}
local warm={112,72,38,255}
local rust={151,55,21,255}
local jade={16,106,81,255}

-- 只有本地预览配置能提供样稿，正式包和未安装样稿的窗口都走通用详情。
function M.detailPreview()
    local loadPreview=GD.previewProfile and require("preview_profile").detailPreview
    if loadPreview then return loadPreview() end
end

function M.closeDetail(root)
    local overlay=root.heroItemDetail
    if not overlay then return end
    root.heroItemDetail=nil
    overlay:Destroy()
    if overlay.afterClose then overlay.afterClose() end
end

function M.close(root)
    M.closeDetail(root)
    local overlay=root.heroItemAccess
    if overlay then
        root.heroItemAccess=nil
        overlay:Destroy()
    end
end

-- 两种提示共用锚点定位，靠近顶栏时向下展开。
local function tipPosition(root,anchor,w,h,gap)
    local origin=root:GetAbsoluteLayout()
    local pos=anchor and anchor:GetAbsoluteLayoutForHitTest() or origin
    local cx=pos.x-origin.x+pos.w/2
    local x=math.max(18,math.min(origin.w-w-18,cx-w/2))
    local y=pos.y-origin.y-h-gap
    local above=y>=18
    if not above then y=math.min(origin.h-h-18,pos.y-origin.y+pos.h+gap) end
    if not anchor then y=(origin.h-h)/2 end
    return x,y,cx,above
end

function M.tipPanel(root,anchor,id,w,h,gap)
    local x,y,cx,above=tipPosition(root,anchor,w,h,gap)
    local panel=UI.Panel{id=id,position="absolute",left=x,top=y,width=w,height=h,
        borderWidth=3,borderRadius=12,borderColor={186,138,79,255},backgroundColor={52,32,17,249},
        pointerEvents="box-none"}
    return panel,math.max(x+24,math.min(x+w-24,cx)),above
end

-- 途径窗和只读提示共用无标题底框。hero_dialog 的奖励格也会引用本模块，按需加载。
local function descriptionLines(description)
    local lines={}
    local face=Theme.FontFace("sans","normal")
    local layout=require("hero_skill_text").layout
    for paragraph in (description.."\n"):gmatch("(.-)\n") do
        local width=349*1.5
        local rows=layout(paragraph,width,24,true,face)
        -- 掉落说明优先在引号前换行，避免拆开品质和物品名。
        local prefix,quoted=paragraph:match("^(.+)(“.-”.*)$")
        if #rows==2 and prefix and UI.MeasureTextWidth(prefix,Theme.FontSize(24),face)<=width-6
            and UI.MeasureTextWidth(quoted,Theme.FontSize(24),face)<=width-6 then
            lines[#lines+1]=prefix
            lines[#lines+1]=quoted
        else
            for _,line in ipairs(rows) do
                local parts={}
                for _,span in ipairs(line) do parts[#parts+1]=span.text end
                lines[#lines+1]=table.concat(parts)
            end
        end
    end
    return lines
end

-- 短内容直接放置，超出可见行数才启用无滚动条的拖动区域。
local function content(D,opt,box,x,top,w,h,total)
    local body=UI.Panel{width=w*1.5,height=total*1.5,flexShrink=0,pointerEvents="box-none"}
    if total<=h then return D.put(box,body,x,top+h/2,w,h) end
    local sc=D.put(box,UI.ScrollView{scrollY=true,showScrollbar=false},x,top+h/2,w,h)
    if opt.setupScroll then opt.setupScroll(sc) end
    sc:AddChild(body)
    return body
end

local function itemHeader(D,opt,box,item,lines,extra)
    local style={}
    if not item.spirit then
        style=item.quality and not item.pet and require("hero_art").frame("helmet",item.quality)
            or {borderColor=item.border,borderWidth=4,borderRadius=11,backgroundColor=item.base}
    end
    style.pointerEvents="none"
    local frame=D.put(box,UI.Panel(style),88,85,98,98)
    local center,size=item.spirit and 49 or 47,item.spirit and 98 or 84
    if item.drawIcon then
        item.drawIcon(frame,center,center,size)
    else
        D.put(frame,require("hero_reward_ui").itemIcon(item,size*1.5,98),center,center,size,size)
    end
    local quantity=item.hideCount and "" or tostring(item.amount)
    local size=26
    local face=Theme.FontFace(nil,"bold")
    while size>10 and UI.MeasureTextWidth(quantity,Theme.FontSize(size),face)>129 do size=size-1 end
    frame:AddChild(UI.Label{text=quantity,fontSize=size,fontColor={255,255,255,255},fontWeight="bold",
        position="absolute",bottom=2,right=6,textStroke={width=4,color="#1d0a06"},pointerEvents="none"})
    D.word(box,item.name,315,57,311,48,36,D.ink,nil,"left")
    D.rect(box,334,84,348,1,{193,136,71,119})
    local desc=content(D,opt,box,334,94,349,32+extra,#lines*32)
    for i,line in ipairs(lines) do D.word(desc,line,174.5,16+(i-1)*32,349,32,24,warm,nil,"left") end
end

local function sourceTitle(D,box,extra)
    require("hero_realm_skin").ornament(box,274,169+extra,466,20,function(line)
        for _,d in ipairs({-1,1}) do
            line({233+72*d,10,233+231*d,10},nil,0xc68b4d,1.3)
            local x=233+70*d
            line({x-6,10,x,5,x+6,10,x,15},0xc68b4d)
        end
    end)
    D.word(box,"获得途径",274,169+extra,127,41,28,rust)
end
local function detailOverlay(root,kind,afterClose)
    local overlay=UI.Panel{id="hero_item_tip",position="absolute",left=0,top=0,width="100%",height="100%",
        backgroundColor={9,5,2,80},zIndex=650}
    overlay.props.onClick=function()if root.heroItemDetail==overlay then M.closeDetail(root) end end
    overlay.afterClose=afterClose
    overlay.detailKind=kind
    root.heroItemDetail=overlay
    root:AddChild(overlay)
    return overlay
end

local function renderItemTip(root,overlay,anchor,item)
    local D=require("hero_dialog")
    local opt=require("gameui").HeroEquipmentOptions()
    local lines=descriptionLines(item.description)
    local extra=math.min(6,#lines-1)*32
    local w,h=548,170+extra
    local x,y=tipPosition(root,anchor,w*1.5,h*1.5,12)
    local box=require("hero_scroll_skin").card(overlay,x/1.5+w/2,y/1.5+h/2,w,h,"hero_item_tip_panel","qc_bg_02")
    itemHeader(D,opt,box,item,lines,extra)
    require("hero_realm_skin").closeButton(box,"hero_item_tip_close",overlay.props.onClick,opt.bindPressFeedback)
end

-- 独立库存的材料由调用处提供展示数据和实际持有量。
function M.itemTip(root,anchor,item)
    if root.heroItemDetail then return end
    local overlay=detailOverlay(root,"item")
    renderItemTip(root,overlay,anchor,item)
end

-- 只读道具提示。
function M.detail(root,id,anchor,afterClose,powerUid,markUid)
    if root.heroItemDetail then return end
    local item=View.describe(id)
    if markUid then
        local marks=require("hero_rift_marks")
        local mark=marks.find(save.read(GD.main).gear.rift,markUid)
        if mark and mark.id==id then
            local score=0
            for _,e in ipairs(mark.entries) do score=score+e.score end
            item.description="评分 "..score.."   ·   "..mark.level.."级\n秘境灵韵 +"..marks.level(mark).attrs[1][2]..
                "\n洞府 -> 铭印  或  器灵秘境 -> 说明 -> 铭印背包"
        end
    end
    if powerUid and item.spirit then
        local st=save.read(GD.main)
        local spirits=require("hero_spirit")
        local _,_,instances=spirits.index(st)
        local piece=instances[powerUid]
        if piece and piece.id==id then
            local lines={"评分  "..spirits.score(st,piece).."   ·   "..piece.level.."级"}
            local attrs=require("hero_attributes")
            for _,pair in ipairs(piece.attributes) do
                lines[#lines+1]=attrs.definition(pair[1]).nameCN..string.format("  %+.4g%%",pair[2]/100)
            end
            for _,e in ipairs(piece.randomAttributes) do
                local a=attrs.definition(e.type)
                local skill=require("hero_skill").byId[e.arg]
                local name=skill and skill.name.."·"..a.nameCN:gsub("技能","") or a.nameCN
                local amount=a.viewType==1 and string.format("%+g%%",e.up/100) or string.format("%+d",e.up)
                if e.scale~=0 then amount=(e.up==0 and "" or amount.." ")..string.format("%+g%%",e.scale/100) end
                lines[#lines+1]=name.."  "..amount
            end
            item.description=table.concat(lines,"\n").."\n"..item.description
        end
    end
    local kind=View.detailKind(id)
    local overlay=detailOverlay(root,kind,afterClose)
    -- 未定稿的详情仅在本地测试档展示，未接入的类型保留基础信息。
    local preview=not markUid and not powerUid and kind~="item" and M.detailPreview()
    if preview and preview.show(overlay,kind,item) then return end
    local amount=Resources.balance(GD.main.heroResources,id)
    if markUid then
        for _,m in ipairs(GD.main.heroResources.gear.rift.marks or {}) do
            if tonumber(m.id)==id then amount=amount+1 end
        end
    end
    if item.spirit then
        local bag=GD.main.heroResources.powers
        amount=0
        for _,v in ipairs(bag and bag.list or {})do
            if tonumber(v.id)==id then amount=amount+1 end
        end
    end
    item.amount=amount
    renderItemTip(root,overlay,anchor,item)
end

function M.open(opt,id,selectRoute,extraRoutes)
    local root=opt.root
    local state=save.read(GD.main)
    if not state then return end
    local item=routes.get(state,id)
    for i,route in ipairs(extraRoutes or {}) do table.insert(item.routes,i,route) end
    M.close(root)
    local overlay
    local function close()
        if root.heroItemAccess==overlay then M.close(root) end
    end
    overlay=UI.Panel{id="hero_item_access",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        backgroundColor={8,11,20,165},zIndex=650,onClick=close}
    local D=require("hero_dialog")
    local lines=descriptionLines(item.description)
    local extra=math.min(3,#lines-1)*32
    local total=math.max(1,#item.routes)*84
    local visible=math.min(total,4*84)
    local box=require("hero_scroll_skin").card(overlay,opt.sw/3,opt.sh/3,548,298+extra+visible-84,"hero_item_access_panel","qc_bg_02")
    itemHeader(D,opt,box,item,lines,extra)
    require("hero_realm_skin").closeButton(box,"hero_item_access_close",close,opt.bindPressFeedback)
    sourceTitle(D,box,extra)
    local body=content(D,opt,box,274,186+extra,496,visible,total)
    for i,route in ipairs(item.routes) do
        local row=D.put(body,UI.Panel{id="hero_item_route_"..i,
            backgroundImage="image/fengshen_ui/adventure_activity.png",backgroundFit="sliced",
            backgroundSlice={19,19,19,19},onClick=function()
                if root.heroItemAccess~=overlay then return end
                local go=selectRoute or opt.go
                if not go then return end
                close()
                go(route,id)
            end},248,42+(i-1)*84,476,74)
        D.word(row,route.name,116,36,186,46,28,D.ink,nil,"left")
        if route.video then require("hero_entry_icons").video(row,235,36,35) end
        D.word(row,route.action,route.video and 340 or 326,36,route.video and 164 or 192,46,25,jade,nil,"right")
        require("hero_realm_skin").ornament(row,443,37,18,24,function(path)
            path({3,2,9,2,17,12,9,22,3,22,11,12},0x14745b,0x125a45,1)
        end)
        if opt.bindPressFeedback then opt.bindPressFeedback(row,row,1.025) end
    end
    if #item.routes==0 then D.word(body,"暂无可用的获取途径",248,42,460,50,24,warm) end
    root.heroItemAccess=overlay
    root:AddChild(overlay)
end
return M
