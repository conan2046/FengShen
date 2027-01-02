-- 洞府场景及入口显示。宿主传入开放状态和业务回调，组件不读写玩家数据。
local UI=require("urhox-libs/UI")
local M={}
local art="atlas:hero_camp:"
M.atlases={"hero_camp","hero_gems"}

-- 720×1280 坐标。三态同尺寸同锚点，透明留白和选框已包含在尺寸内。
-- 牌匾居中贴在建筑下沿。热区与建筑分开，跟随同一张地图滚动。
local function building(id,name,x,y,w,h)
    return {id,name,x,y,w,h,x+w/2,y+h+6}
end
local entries={
    building("warehouse","仓库",182,117,256,173),
    building("pet","灵宠",478,255,185,151),
    building("mail","邮箱",6,220,174,150),
    building("juling","五行聚灵阵",75,415,208,192),
    building("power","器灵",424,467,256,222),
    building("mark","铭印",116,838,147,166),
    building("gem","宝石",454,922,256,173),
    building("relic","封神灵宝",70,1179,190,191),
    building("mount","坐骑",441,1293,232,178),
}

local mapH=1516*1.5

function M.prefetch()
    require("ui_atlas_images").prefetch(M.atlases)
end

local function scene(camp,enableMousePanScroll,sh,tabsTop)
    local scrollable=tabsTop+50<mapH
    local viewH=math.min(mapH,tabsTop)
    local travel=scrollable and mapH-viewH or 0
    local page=UI.Panel{id="hero_camp",width=1080,height=sh,flexShrink=0,
        overflow="hidden",backgroundColor="#B9EAF5",onClick=function()end}
    local scroll
    if scrollable then
        scroll=UI.ScrollView{id="camp_scroll",width=1080,height=viewH,flexShrink=0,
            scrollY=true,bounces=false,showScrollbar=false,scrollbarInteractive=false}
        if enableMousePanScroll then enableMousePanScroll(scroll) end
    else
        scroll=UI.Panel{id="camp_view",width=1080,height=viewH,overflow="hidden",flexShrink=0}
    end
    local map=UI.Panel{id="camp_map",width=1080,height=mapH,flexShrink=0,
        backgroundImage=art.."islands",backgroundFit="fill",overflow="hidden"}
    page:AddChild(scroll)
    scroll:AddChild(map)
    camp.root=page
    if not scrollable then
        map.props.onClick=function()camp.select(nil)end
        local function noop()end
        return map,noop,noop,(mapH-viewH)/1.5
    end
    local idle,holding,slide=0,false,nil
    -- 滚轮、拖动、惯性和跳转只在同一段地图内移动，不能滑出最后一行建筑。
    local function clampY(y) return math.max(0,math.min(travel,y)) end
    local direct=scroll.SetScrollDirect
    function scroll:SetScroll(_,y)
        local pos=clampY(y)
        if pos~=y then self.state.velocityY=0 end
        return direct(self,0,pos)
    end
    scroll.SetScrollDirect=scroll.SetScroll
    local function begin(ev)
        if ev and not ev:IsPrimaryAction() then return end
        scroll.state.velocityY=0
        idle,holding,slide=0,true,nil
    end
    local function finish()
        idle,holding=0,false
    end
    local function jump()
        local _,y=scroll:GetScroll()
        scroll.state.velocityY=0
        slide={from=y,to=y<travel/2 and travel or 0,elapsed=0}
        finish()
    end
    local button=UI.Panel{id="camp_jump",position="absolute",left=302*1.5,top=viewH-90*1.5,
        width=116*1.5,height=90*1.5,onClick=jump,onPointerDown=begin,
        onPointerUp=finish,onPointerCancel=finish,onPointerLeave=finish}
    local arrow=UI.Panel{id="camp_arrow",position="absolute",left=18*1.5,top=24*1.5,
        width=120,height=41*1.5,backgroundImage=art.."arrow",backgroundFit="contain",
        pointerEvents="none",transformOrigin="center",opacity=1}
    button:AddChild(arrow)
    page:AddChild(button)
    local wheel=scroll.OnWheel
    function scroll:OnWheel(dx,dy)
        slide=nil
        self.state.velocityY=0
        finish()
        wheel(self,dx,dy)
    end
    local previous=0
    function arrow:Update(dt)
        if page.parent and not page.parent:IsVisible() then
            idle,holding,slide=0,false,nil
            return
        end
        if scroll.state.isDragging then slide=nil;holding=false end
        if slide then
            slide.elapsed=slide.elapsed+dt
            local f=math.min(1,slide.elapsed/0.46)
            scroll:SetScroll(0,slide.from+(slide.to-slide.from)*(1-(1-f)^3))
            if f>=1 then slide=nil end
        end
        local _,y=scroll:GetScroll()
        if y~=clampY(y) then scroll:SetScroll(0,y);y=clampY(y) end
        if holding or scroll.state.isDragging or y~=previous then idle=0 else idle=idle+dt end
        previous=y
        local angle=y>=travel/2 and 180 or 0
        local alpha=idle<=1 and 1 or 0.725+0.275*math.cos((idle-1)*math.pi*2/1.8)
        if self.props.rotate~=angle or self.props.opacity~=alpha then
            self:SetStyle{rotate=angle,opacity=alpha}
        end
    end
    map:AddChild(UI.Panel{id="camp_clear",position="absolute",left=0,top=0,width="100%",height="100%",
        onPointerDown=begin,onPointerUp=finish,onPointerCancel=finish,onPointerLeave=finish,
        onClick=function()camp.select(nil)end})
    return map,begin,finish,0
end

-- unlocked 为入口名到布尔值的映射。选中与按压分别保存，取消按压时恢复之前的选择。
function M.create(unlocked,onOpen,onLocked,bindPressFeedback,enableMousePanScroll,sh,tabsTop)
    return require("hero_building_map")({
        prefix="camp",title="洞府",art=art,entries=entries,dots={warehouse=true,pet=true,relic=true,mount=true,gem=true,juling=true,mail=true},
        height=sh,signScale=0.6,
        overrides={gem="atlas:hero_gems:camp_"},
        scene=function(camp) return scene(camp,enableMousePanScroll,sh,tabsTop) end,
    },unlocked,onOpen,onLocked,bindPressFeedback)
end

return M
