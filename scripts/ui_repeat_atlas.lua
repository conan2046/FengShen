-- Draw a horizontally repeating frame inside a shared texture without sampling its neighbour.
local Sheet=require('urhox-libs/Sprite/SpriteSheet')
local M={}
local imageContext,imageHandle
function M.Load(key)
    local sheet=Sheet.Load('image/ui_atlases/landscape.json')
    local frame=sheet and sheet:GetFrameByKey(key)
    if not frame then return nil end
    local path,w,h=sheet:GetPageForFrame(1)
    return {path=path,w=w,h=h,frame=frame.frame}
end
local function ensureImage(nvg,path)
    if not nvg then return false end
    if imageContext~=nvg then imageContext=nvg;imageHandle=nil end
    if not imageHandle then
        local handle=nvgCreateImage(nvg,path,NVG_IMAGE_REPEATX)
        if not handle or handle<=0 then return false end
        imageHandle=handle
    end
    return true
end
function M.ready(nvg,path,w,h)
    if not ensureImage(nvg,path) then return false end
    local iw,ih=nvgImageSize(nvg,imageHandle)
    return iw==w and ih==h
end
function M.Draw(nvg,atlas,l,tileWidth,scroll,alpha)
    if not atlas or not l or l.w<=0 or l.h<=0 or not tileWidth or tileWidth<=0 then return end
    if not ensureImage(nvg,atlas.path) then return end
    local f=atlas.frame
    if f.x~=0 or f.w~=atlas.w then return end
    local sx,sy=tileWidth/f.w,l.h/f.h
    local paint=nvgImagePattern(nvg,l.x+(scroll or 0),l.y-f.y*sy,atlas.w*sx,atlas.h*sy,0,imageHandle,alpha)
    nvgBeginPath(nvg);nvgRect(nvg,l.x,l.y,l.w,l.h)
    nvgFillPaint(nvg,paint);nvgFill(nvg)
end
return M
