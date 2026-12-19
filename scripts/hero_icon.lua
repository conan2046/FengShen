-- 共用图集，只裁取显示区域，不改动原图。
local UI=require("urhox-libs/UI")
return function(sheet,cell,side)
    if sheet=="rewards" then
        return UI.Panel{width=side,height=side,flexShrink=0,pointerEvents="none",backgroundFit="contain",
            backgroundImage="image/hero_rewards/item_"..cell..".png"}
    end
    if sheet=="actions" then
        -- 按角色风格图集的图案边界取景，避免不同留白导致图标大小不一。
        local x,y,w,h=table.unpack(({ {70,80,492,492},{686,72,474,518},
            {55,695,552,500},{744,642,356,590} })[cell])
        local k=side/math.max(w,h)
        local outer=UI.Panel{width=side,height=side,alignItems="center",justifyContent="center",pointerEvents="none"}
        local clip=UI.Panel{width=w*k,height=h*k,overflow="hidden",pointerEvents="none"}
        clip:AddChild(UI.Panel{position="absolute",left=-x*k,top=-y*k,width=1254*k,height=1254*k,
            backgroundImage="image/ui_atlases/hero_actions.png",backgroundFit="fill",pointerEvents="none"})
        outer:AddChild(clip)
        return outer
    end
    local cols=sheet=="home" and 3 or 4
    local idx=cell-1
    local frame=UI.Panel{width=side,height=side,overflow="hidden",pointerEvents="none"}
    frame:AddChild(UI.Panel{position="absolute",left=-(idx%cols)*side,top=-(idx//cols)*side,
        width=side*cols,height=side*cols,backgroundImage="image/ui_atlases/hero_"..sheet..".png",
        backgroundFit="fill",pointerEvents="none"})
    return frame
end
