local UI=require("urhox-libs/UI")
local frames=require("hero_rift_frames")
local slices=require("evolution_image_slices")
local put=require("hero_dialog").put
local M={}
local zero={0,0,0,0}
local atlas="image/ui_atlases/hero_rift.png"
local loading=false
function M.prefetch()
    local images=require("urhox-libs/UI/Core/ImageCache")
    if loading or images.IsLoaded(atlas) or not cache or not cache.DownloadResources then return end
    loading=true
    cache:DownloadResources({atlas},function(ok)
        loading=false
        -- 首次进页若早于下载完成，ImageCache 可能已缓存空句柄。
        if not images.IsLoaded(atlas) then images.Release(atlas) end
        if not ok then print("[rift] preload failed",atlas) end
    end)
end

-- 图案、文字一起缩放，独立热区始终保持原尺寸。
function M.face(p,x,y,w,h)
    return put(p,UI.Panel{pointerEvents="none"},x,y,w,h)
end

function M.press(opt,node,visual)
    if opt.bindPressFeedback then opt.bindPressFeedback(node,visual,1.05) end
    return node
end

-- 图集带 2px 扩边。源切线为纹理像素，目标保留 1080 / 720 的边角比例。
local function render(self,c,handle,iw,ih,l,edge,radius,tint,opacity)
    local f=self.riftFrame
    local x,y,w,h=f[1],f[2],f[3],f[4]
    local t,r,b,a=table.unpack(edge)
    local sx,sy={x,x+a,x+w-r,x+w},{y,y+t,y+h-b,y+h}
    local dx,dy=slices.axis(0,l.w,a*1.5,r*1.5),slices.axis(0,l.h,t*1.5,b*1.5)
    nvgSave(c)
    nvgTranslate(c,l.x,l.y)
    nvgIntersectScissor(c,0,0,l.w,l.h)
    slices.Draw(c,handle,iw,ih,sx,sy,dx,dy,tint,opacity)
    nvgRestore(c)
end

function M.part(parent,key,x,y,w,h)
    local f=assert(frames[key],key)
    local pad=f.pad or 0
    local node=UI.Panel{backgroundImage=atlas,backgroundFit="sliced",
        backgroundSlice=f.border or zero,pointerEvents="none"}
    node.riftFrame=f
    node.RenderSlicedImage=render
    return put(parent,node,x,y,(w or f[3])+2*pad,(h or f[4])+2*pad)
end
function M.gate(p,extra)
    local split=math.floor(extra/2)
    local offset=0
    for _,id in ipairs({"gate","upper","center","post","lower","sill","steps"}) do
        local f=frames[id]
        local grow=id=="upper" and split or id=="center" and extra-split or 0
        local height=f[4]+grow
        M.part(p,id,360,f.y+offset+height/2,720,height)
        offset=offset+grow
    end
end
function M.plate(p,id,x,y,w,h)
    if id=="gold" or id=="red" then M.part(p,"halo",x,y,w,h) end
    if id=="red" then
        -- 沿用金边、光晕与两侧铆钉，八角内底使用主操作色。
        M.part(p,"gold",x,y,w,h)
        local skin=require("hero_realm_skin")
        skin.ornament(p,x,y,w,h,function(path)
            local mid=h/2
            path({5,15,15,5,w-15,5,w-5,15,w-5,mid,5,mid},skin.primary.top)
            path({5,mid,w-5,mid,w-5,h-15,w-15,h-5,15,h-5,5,h-15},skin.primary.bottom)
        end)
    else
        M.part(p,id,x,y,w,h)
    end
    for _,dir in ipairs({-1,1}) do
        M.part(p,id=="red" and "pin_gold" or "pin_"..id,x+dir*(w/2-7),y)
    end
end
-- 秘境和归墟共用单行挑战按钮，调用方保留各自的点击与消耗规则。
function M.challengeFace(p,x,y,active,label,ticket,count)
    local D=require("hero_dialog")
    local ink=active and "#9C5920" or "#FFFFFF"
    local stroke=not active and "#365F88" or nil
    local face=M.face(p,x,y,274,86)
    require("hero_scroll_skin").paint(face,false,not active)
    local line=put(face,UI.Row{alignItems="center",justifyContent="center",gap=4,
        pointerEvents="none"},137,43,244,54)
    local cost=D.label("×"..count,35,ink,stroke)
    line:AddChild(D.label(label,35,ink,stroke))
    line:AddChild(require("hero_reward_ui").plainIcon(require("hero_reward_view").describe(ticket),55))
    line:AddChild(cost)
    return face,cost
end
function M.glyph(p,i,x,y,s,tint)
    if i==45 then return put(p,require("ui_atlas_images").checkmark(),x,y,s,s) end
    local clip=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},x,y,s,s)
    put(clip,UI.Panel{backgroundImage="image/ui_atlases/hero_skills.png",imageTint=tint,backgroundFit="fill",pointerEvents="none"},
        (4-(i-1)%8)*s,(4-(i-1)//8)*s,s*8,s*8)
    return clip
end
M.video=require("hero_entry_icons").video
return M
