-- 云海主城。建筑以原图中心纵向分布，短屏等比缩小，牌匾与触控区跟随莲台。
local UI=require("urhox-libs/UI")
local M={}
local art="atlas:hero_town:"
M.atlases={"hero_town"}
-- 按新号常规开放顺序从上往下排列，保留每座建筑的莲台与牌匾偏移。
local entries={
    {"treasure","藏宝阁",337,17,402,397,535,328},
    {"library","藏经楼",0,231,397,368,196,506},
    {"palace","玉虚宫",326,387,410,408,532,700},
    {"relic","多宝殿",21,648,355,316,191,877},
    {"tower","玲珑塔",353,739,371,457,534,1101},
}
function M.prefetch()
    require("ui_atlas_images").prefetch(M.atlases)
end

function M.create(sw,sh,geo,unlocked,onOpen,onLocked,bind)
    local top=math.max(geo.sysTopInset,geo.menuBottomInset)/1.5
    local height=geo.tabsTop/1.5-top
    -- 按原中心收至八成，牌匾随莲台移动，字号与热区保持独立。
    local scale=0.8*math.min(1,height/1170)
    local layout={}
    for _,row in ipairs(entries) do
        local id,title,x,y,w,h,sx,sy=table.unpack(row)
        local cx,cy=x+w/2,y+h/2
        local mid=top+height*cy/1170
        local left=math.max(0,math.min(sw/1.5-w*scale,cx*sw/1080-w*scale/2))
        layout[#layout+1]={id,title,left,mid-h*scale/2,w*scale,h*scale,
            left+(sx-x)*scale,mid+(sy-cy)*scale}
    end
    local function scene(map)
        local root=UI.Panel{id="hero_town",width=sw,height=sh,flexShrink=0,overflow="hidden",
            onClick=function()map.select(nil)end}
        -- 宽屏固定白龙所在的上沿，仅裁去下方云海。长屏向左右等量裁切。
        local skyWidth=math.max(sw,sh*720/1280)
        root:AddChild(UI.Panel{position="absolute",left=(sw-skyWidth)/2,top=0,width=skyWidth,
            height=skyWidth*1280/720,backgroundImage=art.."sky",backgroundFit="fill",pointerEvents="none"})
        map.root=root
        local function noop() end
        return root,noop,noop
    end
    return require("hero_building_map")({prefix="town",title="主城",art=art,entries=layout,
        scene=scene,width=sw,height=sh,dots={treasure=true,relic=true,tower=true,palace=true,library=true}},
        unlocked,onOpen,onLocked,bind)
end
return M
