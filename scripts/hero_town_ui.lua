-- 云海主城。建筑以原图中心纵向分布，短屏等比缩小，牌匾与触控区跟随莲台。
local UI=require("urhox-libs/UI")
local M={}
local art="image/hero_town/"
local entries={
    {"tower","玲珑塔",353,-2,371,457,534,360},
    {"palace","玉虚宫",-7,262,410,408,199,575},
    {"library","藏经楼",330,454,397,368,526,729},
    {"treasure","藏宝阁",-7,712,402,397,191,1023},
    {"relic","多宝殿",367,825,355,316,537,1054},
}
function M.prefetch()
    if not cache or not cache.DownloadResources then return end
    local files={art.."sky.png"}
    for _,row in ipairs(entries) do
        local states=(row[1]=="treasure" or row[1]=="relic" or row[1]=="tower" or row[1]=="palace" or row[1]=="library") and {"_locked.png","_unlocked.png","_selected.png"} or {"_locked.png"}
        for _,suffix in ipairs(states) do
            files[#files+1]=art..row[1]..suffix
        end
    end
    cache:DownloadResources(files,function(ok,failed)
        if not ok then print("[town] preload failed",failed) end
    end)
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
            left+(sx-x)*scale,mid+(sy-cy)*scale,w}
    end
    local function scene(map)
        local root=UI.Panel{id="hero_town",width=sw,height=sh,flexShrink=0,overflow="hidden",
            onClick=function()map.select(nil)end}
        -- 宽屏固定白龙所在的上沿，仅裁去下方云海。长屏向左右等量裁切。
        local skyWidth=math.max(sw,sh*720/1280)
        root:AddChild(UI.Panel{position="absolute",left=(sw-skyWidth)/2,top=0,width=skyWidth,
            height=skyWidth*1280/720,backgroundImage=art.."sky.png",backgroundFit="fill",pointerEvents="none"})
        map.root=root
        local function noop() end
        return root,noop,noop
    end
    return require("hero_building_map")({prefix="town",title="主城",art=art,entries=layout,
        scene=scene,width=sw,height=sh,backgrounds={"sky.png"},dots={treasure=true,relic=true,tower=true,palace=true,library=true}},
        unlocked,onOpen,onLocked,bind)
end
return M
