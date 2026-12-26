-- 依据铭印类型复用同一帧，同类五品质共用图标。职业专用两组各有六种。
local UI=require("urhox-libs/UI")
local data=require("hero_marks_config")
local common={16,17,22,11,18,19,0,1,24,20,21,25,2,26,27,28,29,30,14,31,15,9,8,5}
local profession={{4,12,7,3,34,10},{32,33,13,6,35,23}}
local heights={88,108,76,76,84,76,76,84,76,84,76,76,76,76,76,84}
return function(id,side)
    local kind=data.book[id].kind
    local key=common[kind] or profession[kind<=36 and 1 or 2][(kind-1)%6+1]
    local size=math.min(side,(heights[key+1] or (key>=26 and 57 or 76))*1.5)
    local node=UI.Panel{width=side,height=side,flexShrink=0,pointerEvents="none",alignItems="center",justifyContent="center"}
    node:AddChild(UI.Panel{width=size,height=size,pointerEvents="none",backgroundFit="contain",
        backgroundImage="image/hero_marks/mark_"..key..".png"})
    return node
end
