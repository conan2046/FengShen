-- 排行、激励视频入口。尺寸按 720 逻辑宽传入，触摸和按压反馈由宿主处理。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local M={}
local put=require("hero_dialog").put

function M.rank(parent,x,y,size)
    -- nav_rank_normal 的原画布为 320×350，仅显示奖杯，不带底部导航文字。
    local k=size/215
    local clip=put(parent,UI.Panel{overflow="hidden",pointerEvents="none"},x,y,size,200*k)
    put(clip,UI.Panel{backgroundImage=GD.cfg.assets.ui_tab_rank,backgroundFit="fill",pointerEvents="none"},
        (160-52)*k,(175-42)*k,320*k,350*k)
    return clip
end

function M.videoIcon(size)
    return UI.Panel{width=size*1.5,height=size*1.5,flexShrink=0,backgroundImage=GD.cfg.assets.ui_ad,
        backgroundFit="contain",pointerEvents="none"}
end
function M.video(parent,x,y,size)
    return put(parent,M.videoIcon(size),x,y,size,size)
end
return M
