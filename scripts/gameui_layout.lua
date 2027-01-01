-- 征战界面共用的设计尺寸和运行时几何。保持同一张表，窗口重算后各页直接读取。
local UI=require("urhox-libs/UI")
local GEO={
    W=1080, HUD_H=140, HUD_PAD_TOP=20, PAGE_H=760, TABS_H=160, HOME_SUMMARY_OFFSET=50,
    HERO_X=180, HERO_W=160, HERO_H=300,
    SLOT_GEM_SPACE=36, SLOT_BORDER=3, SLOT_SIZE=118, SLOT_FRAME_SIZE=148,
    SLOT_ICON=128, CD_MASK_SIZE=128, SLOT_GAP=33,
    PAGE_FRAME_IMG='image/fengshen_ui/panel_sliced.png', PAGE_PAD_H=64,
    topInset=0, bottomInset=0, menuBottomInset=0, sysTopInset=0, platform="Unknown",
    hudTop=0, sceneH=560, centerY=280, heroY=220, groundFront=520, groundBack=365,
    groundBottom=640, slotsTop=700, pageTop=1000, tabsTop=1760, OX=0,
}
GEO.sceneTop=GEO.HUD_H
-- 720 实跑宽度下，文字两端分别预留 4 像素。
GEO.TEXT_SAFE=4*GEO.W/720
GEO.SLOTS_H=170+GEO.SLOT_GEM_SPACE
GEO.PAGE_CONTENT_W=1032-GEO.PAGE_PAD_H*2

-- 平台判定失败时返回 "Unknown"，供诊断使用。
function GEO.platformName()
    local ok, p = pcall(GetPlatform)
    if ok and type(p) == "string" then return p end
    return "Unknown"
end
-- 运行时几何（依实际屏高计算；sceneH 为主角/怪物活动区高度）
local geoLogged = false    -- ComputeGeometry 首次计算后打印一行诊断（真机排查用）


local function dimensions()
    return math.max(GEO.W, math.floor(UI.GetWidth() or GEO.W)), math.floor(UI.GetHeight() or 1920)
end

local function safeArea(layout, SH)
    -- 安全区返回设计像素。首页战力单独避让顶部及右侧，底部避让 Home 指示条。
    -- 老运行时无此 API 时 pcall 兜 0，退化为原满屏布局。
    layout.topInset, layout.bottomInset, layout.menuBottomInset = 0, 0, 0
    layout.sysRightInset = 0
    local sysTop = 0
    local okSA, ins = pcall(UI.GetSafeAreaInsets)
    if okSA and type(ins) == "table" then
        sysTop          = math.max(0, math.floor(ins.top or 0))
        layout.sysRightInset = math.max(0, math.ceil(ins.right or 0))
        layout.bottomInset = math.max(0, math.floor(ins.bottom or 0))
    end
    layout.sysTopInset = sysTop
    -- 移动端原生胶囊菜单（右上角「…」/退出按钮）是 SDK 浮层，不体现在系统安全区里，
    -- 需单独取矩形底边并换算到设计像素，再合并进 top inset
    -- （引擎 urhox-libs/UI/Widgets/SafeAreaView.lua 的 nativeMenuInset 同款做法）。
    layout.menuLeftInset, layout.menuTopInset = nil, nil
    local nativeSdk = sdk --[[@as any]]
    if nativeSdk and type(nativeSdk.GetNativeExitMenuRect) == "function" then
        local okM, mr = pcall(function() return nativeSdk:GetNativeExitMenuRect() end)
        if okM and type(mr) == "table" and mr.bottom then
            local sc = UI.GetScale() or 1
            local gh = (graphics and graphics.height) or 0
            local gw = (graphics and graphics.width) or 0
            if gh > 0 and sc > 0 then
                layout.menuBottomInset = math.floor(mr.bottom * gh / sc)
                if mr.top then layout.menuTopInset = math.floor(mr.top * gh / sc) end
            end
            -- 胶囊左边缘（设计像素），保留用于布局诊断。
            if gw > 0 and sc > 0 and mr.left then
                layout.menuLeftInset = math.floor(mr.left * gw / sc)
            end
        end
    end
    -- 顶部 HUD 固定贴顶，不因挖孔、安全区或 TapTap 胶囊下移。
    layout.platform   = GEO.platformName()
    layout.topInset   = 0
    layout.hudTop     = 0
    layout.tabsTop    = SH - GEO.TABS_H - layout.bottomInset         -- 底部页签栏：整体抬到安全区之上
end

-- 首页按 720 宽布局。胶囊可能晚于首帧出现，战力和活动共用当前占位。
local header,checkAt
function GEO.homeHeader()
    local now=time:GetElapsedTime()
    if header and now<checkAt then return header end
    checkAt=now+.5
    local area={}
    safeArea(area,UI.GetHeight())
    local right=math.min(704,720-(area.sysRightInset-GEO.OX)/1.5-4)
    local top=area.sysTopInset/1.5+1
    local menuBottom=area.menuBottomInset/1.5
    local width=188
    if menuBottom>top and (not area.menuLeftInset or (area.menuLeftInset-GEO.OX)/1.5<right) then
        -- 上方差几像素时等比缩放，保留数字可读性。空间再小就改排在胶囊下方。
        local fit=((area.menuTopInset or 0)/1.5-top-1)*229/64
        if fit>=160 then width=math.min(width,math.floor(fit))
        else top=menuBottom+4 end
    end
    -- 关卡门楼及其文字最右到 478。大幅右侧留白时先收窄，再避开整行。
    if top+width*64/229>96 then
        if right>=644 then width=math.min(width,math.floor(right-484))
        else top=math.max(top,208,menuBottom+4) end
    end
    local height=width*64/229
    local bottom=math.max(menuBottom,top+height)
    if not header or header.right~=right or header.top~=top or header.width~=width or header.bottom~=bottom then
        header={right=right,top=top,width=width,height=height,bottom=bottom}
    end
    return header
end

-- 独立全屏页面只在尺寸变化后重排，不覆盖其他页面进场时的坐标。
function GEO.watchViewport(resize,liveInsets)
    local width,height,pendingW,pendingH
    return function(immediate)
        local w,h=dimensions()
        if w==width and h==height and not immediate then
            pendingW,pendingH=nil,nil
            return
        end
        -- 拖动中等到连续两帧尺寸相同再创建控件。
        if not immediate and (pendingW~=w or pendingH~=h) then
            pendingW,pendingH=w,h
            return
        end
        width,height,pendingW,pendingH=w,h,nil,nil
        local layout=GEO
        if liveInsets or w~=GEO.initialWidth or h~=GEO.initialHeight then
            layout={}
            safeArea(layout,h)
        end
        resize(w,h,layout)
    end
end

--- 依据实际可用设计尺寸，计算上/下UI预留高度与战斗区中心（上下对齐、中间自适应）
function GEO.compute()
    header=nil
    local SW,SH=dimensions()
    GEO.initialWidth,GEO.initialHeight=SW,SH
    GEO.OX = math.floor((SW - GEO.W) / 2)
    safeArea(GEO,SH)
    GEO.pageTop    = GEO.tabsTop - GEO.PAGE_H
    -- 技能槽紧贴内容页上沿。
    GEO.slotsTop   = GEO.pageTop - GEO.SLOTS_H
    GEO.sceneTop   = GEO.hudTop + GEO.HUD_H
    GEO.sceneH     = math.max(240, GEO.slotsTop - GEO.sceneTop)
    GEO.centerY    = math.floor(GEO.sceneH / 2)
    -- 我方与敌方共用的站位整体下移；短屏时保留脚底安全间距。
    GEO.heroY      = math.max(0, math.min(math.floor(GEO.centerY - GEO.HERO_H / 2 + 85), GEO.sceneH - GEO.HERO_H - 24))
    GEO.groundFront = GEO.heroY + GEO.HERO_H                    -- 前排脚底对齐主角脚底
    GEO.groundBack  = GEO.groundFront - 210                  -- 后排更远（行距扩大50%）
    -- 底排更靠近镜头（贴图更大），脚底线下移但限制在战斗区内
    GEO.groundBottom = math.min(GEO.groundFront + 195, GEO.sceneH)

    if not geoLogged then                                   -- 只在首次计算时打印一行，便于真机排查
        geoLogged = true
        print(string.format("[ui] platform=%s SH=%d topInset=%d (sys=%d menu=%d menuTop=%s menuLeft=%s) bottomInset=%d",
            GEO.platform, SH, GEO.topInset,
            GEO.sysTopInset, GEO.menuBottomInset, tostring(GEO.menuTopInset),
            tostring(GEO.menuLeftInset), GEO.bottomInset))
    end
    return SW,SH
end

return GEO
