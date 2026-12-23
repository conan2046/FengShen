-- 洞府场景及入口显示。宿主传入开放状态和业务回调，组件不读写玩家数据。
local UI=require("urhox-libs/UI")
local skin=require("hero_realm_skin")
local M={}
local art="image/hero_camp/"

-- 720×1280 坐标。三态同尺寸同锚点，透明留白和选框已包含在尺寸内。
-- 入口、名称、左上、宽高、牌匾中心
local entries={
    {"power","器灵",156,68,256,222,284,48},
    {"mount","坐骑",454,198,232,178,568,181},
    {"warehouse","仓库",51,434,256,173,180,411},
    {"gem","宝石",424,516,256,173,550,491},
    {"pet","灵宠",97,853,185,151,165,782},
    {"herb","灵脉采集",508,842,208,253,579,815},
    {"mark","铭印",91,1179,147,166,164,1160},
    {"relic","封神灵宝",462,1313,190,191,557,1290},
}

local mapH,gap=1516*1.5,50
local function needsScroll(tabsTop)
    return tabsTop+gap<mapH
end

-- 首页后台下载，避免把整套三态贴图加入启动阻塞组。
function M.prefetch(open,tabsTop)
    if not cache or not cache.DownloadResources then return end
    local files={art.."islands.png",art.."cloud.png"}
    if needsScroll(tabsTop) then files[#files+1]=art.."arrow.png" end
    for _,row in ipairs(entries) do
        local id=row[1]
        files[#files+1]=art..id..(open[id] and "_unlocked.png" or "_locked.png")
    end
    for _,row in ipairs(entries) do
        if open[row[1]] then files[#files+1]=art..row[1].."_selected.png" end
    end
    cache:DownloadResources(files,function(ok,failed)
        if not ok then print("[camp] preload failed",failed) end
    end)
end

local function scene(camp,enableMousePanScroll,sh,tabsTop)
    local scrollable=needsScroll(tabsTop)
    local viewH=scrollable and tabsTop-gap or math.min(mapH,tabsTop)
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
        backgroundImage=art.."islands.png",backgroundFit="fill",overflow="hidden"}
    page:AddChild(scroll)
    scroll:AddChild(map)
    page:AddChild(UI.Panel{id="camp_cloud",position="absolute",left=0,top=viewH-21,width=1080,height=sh-viewH+21,
        backgroundImage=art.."cloud.png",backgroundFit="fill",pointerEvents="none"})
    camp.root=page
    if not scrollable then
        map.props.onClick=function()camp.select(nil)end
        local function noop()end
        return map,noop,noop,(mapH-viewH)/1.5
    end
    local idle,holding,slide=0,false,nil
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
    local button=UI.Panel{id="camp_jump",position="absolute",left=302*1.5,top=viewH-72*1.5,
        width=116*1.5,height=90*1.5,onClick=jump,onPointerDown=begin,
        onPointerUp=finish,onPointerCancel=finish,onPointerLeave=finish}
    local arrow=UI.Panel{id="camp_arrow",position="absolute",left=18*1.5,top=24*1.5,
        width=120,height=41*1.5,backgroundImage=art.."arrow.png",backgroundFit="contain",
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

local function sign(root,name,x,y)
    local w=47+utf8.len(name)*23
    skin.ornament(root,x,y,w,36,function(path,box)
        local function frame(i,fill,edge,width)
            path({9,1+i,w-9,1+i,w-8,6+i,w-3-i,9+i,w-3-i,27-i,w-8,30-i,w-9,35-i,
                9,35-i,8,30-i,3+i,27-i,3+i,9+i,8,6+i,9,1+i},fill,edge,width)
        end
        frame(0,0x532F24,0x321D1B,2)
        frame(2,0x542E22,0xF3BF77,1)
        for _,a in ipairs({11,w-11}) do
            path({a,14,a+2.7,18,a,22,a-2.7,18},0xFAD68F)
        end
    end)
    root:AddChild(UI.Label{position="absolute",left=(x-w/2)*1.5,top=(y-18.5)*1.5,
        text=name,fontSize=24,width=w*1.5,height=54,fontWeight="bold",
        fontColor={255,243,212,255},textStroke={width=1.3,color="#361912"},lineHeight=1.08,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none"})
end
-- unlocked 为入口名到布尔值的映射。选中与按压分别保存，取消按压时恢复之前的选择。
function M.create(unlocked,onOpen,onLocked,bindPressFeedback,enableMousePanScroll,sh,tabsTop)
    return require("hero_building_map")({
        prefix="camp",title="洞府",art=art,entries=entries,sign=sign,dots={warehouse=true,pet=true,relic=true},
        backgrounds={"islands.png","cloud.png"},height=sh,
        scene=function(camp) return scene(camp,enableMousePanScroll,sh,tabsTop) end,
    },unlocked,onOpen,onLocked,bindPressFeedback)
end

return M
