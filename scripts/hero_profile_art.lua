-- 首页、个人信息、外观预览统一合成。按图集单元等比显示。
local UI=require("urhox-libs/UI")
local put=require("hero_dialog").put
local cfg=require("hero_profile_config")
local M={}
local function sprite(p,x,y,width,icon,cols,top,w,h)
    local scale=width/w
    local clip=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},x,y,width,h*scale)
    clip:AddChild(UI.Panel{position="absolute",left=-(icon%cols)*w*scale*1.5,
        top=-(top+icon//cols*h)*scale*1.5,width=928*scale*1.5,height=1220*scale*1.5,
        backgroundImage="image/ui_atlases/hero_profile.png",backgroundFit="fill",pointerEvents="none"})
end
function M.title(p,x,y,width,id)
    if id>0 then sprite(p,x,y,width,cfg.title[id].icon-1,4,760,216,92) end
end
function M.mask(p,x,y,size,id)
    sprite(p,x,y,size,cfg.mask[id].icon-1,8,0,116,116)
end
function M.avatar(p,x,y,size,mask,frame)
    local base=frame==0 and size*.98 or size*.79
    put(p,UI.Panel{backgroundColor=frame==0 and "#FFCA66" or "#FBE7BD",borderRadius=base,
        borderWidth=2.5,borderColor="#58361C",pointerEvents="none"},x,y,base,base)
    local side=base-4 -- 720 宽下，头像距圆形底框四边各 2 像素。
    put(p,UI.Panel{backgroundImage="image/fengshen_ui/jinzha_portrait.png",backgroundFit="contain",
        pointerEvents="none"},x,y,side,side)
    if mask>0 then
        -- 77 像素金吒头像的脸在右下，带垂饰的猫面主体位于图案上半部。
        local pendant=mask<=2
        local horns=mask>=10 and mask<=19 or mask==22 or mask==24
        local h=pendant and .72 or horns and .69 or .58
        M.mask(p,x+side*.11,y+side*(pendant and .15 or horns and .015 or .08),side*h,mask)
    end
    if frame>0 then sprite(p,x,y,size,cfg.frame[frame].icon,6,464,148,148) end
end
return M
