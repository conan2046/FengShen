-- 排行、激励视频入口。尺寸按 720 逻辑宽传入，触摸和按压反馈由宿主处理。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local M={}
local put=require("hero_dialog").put

function M.rank(parent,x,y,size)
    return put(parent,UI.Panel{backgroundImage=GD.cfg.assets.ui_tab_rank,backgroundFit="contain",pointerEvents="none"},
        x,y,size,size*58/62)
end

function M.videoIcon(size)
    return UI.Panel{width=size*1.5,height=size*1.5,flexShrink=0,backgroundImage=GD.cfg.assets.ui_ad,
        backgroundFit="contain",pointerEvents="none"}
end
function M.video(parent,x,y,size)
    return put(parent,M.videoIcon(size),x,y,size,size)
end
return M
