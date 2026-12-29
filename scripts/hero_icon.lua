-- 共用图集，只裁取显示区域，不改动原图。
local UI=require("urhox-libs/UI")
return function(sheet,cell,side)
    if sheet=="rewards" then
        if type(cell)=="string" and cell:match("^relic:%d+$") then
            return require("hero_relic_ui").portrait(tonumber(cell:sub(7)),side)
        end
        if type(cell)=="string" and cell:match("^image/hero_yuxu/book_%w+%.png$") then
            return UI.Panel{width=side,height=side,flexShrink=0,pointerEvents="none",
                backgroundFit="contain",backgroundImage=cell}
        end
        if type(cell)=="string" and cell:match("^atlas:hero_scrolls_") then
            local group=cell:match("^atlas:([^:]+)")
            if require("hero_scroll_images").ready(group) then
                return UI.Panel{width=side,height=side,flexShrink=0,pointerEvents="none",
                    backgroundImage=cell,backgroundFit="cover",borderRadius=side*.07}
            end
            cell=78
        end
        return UI.Panel{width=side,height=side,flexShrink=0,pointerEvents="none",backgroundFit="contain",
            backgroundImage="image/hero_rewards/item_"..cell..".png"}
    end
    if sheet=="actions" or (sheet=="home" and cell==9) then
        local name=sheet=="actions" and "action_"..cell or "arena_blades"
        return UI.Panel{width=side,height=side,flexShrink=0,pointerEvents="none",backgroundFit="contain",
            backgroundImage="image/fengshen_ui/"..name..".png"}
    end
    local cols=sheet=="wings" and 6 or 4
    local idx=cell-1
    local frame=UI.Panel{width=side,height=side,overflow="hidden",pointerEvents="none"}
    frame:AddChild(UI.Panel{position="absolute",left=-(idx%cols)*side,top=-(idx//cols)*side,
        width=side*cols,height=side*cols,backgroundImage="image/ui_atlases/hero_"..sheet..".png",
        backgroundFit="fill",pointerEvents="none"})
    return frame
end
