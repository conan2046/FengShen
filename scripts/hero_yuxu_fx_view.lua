-- 置于 1080×1920 页面内，在底图之后挂载。按钮热区由宿主页管理。
local Skin=require('hero_realm_skin')
local Sheet=require('urhox-libs/Sprite/SpriteSheet')
local Cache=require('urhox-libs/UI/Core/ImageCache')
local Theme=require('urhox-libs/UI/Core/Theme')
local FX=require('hero_yuxu_fx')
local M={}
local function rgb(n,a) return nvgRGBA(n>>16,(n>>8)&255,n&255,math.floor(a*255+.5)) end
function M.attach(host,id,layer,shared)
    local fx=shared or FX.new()
    local sheet
    local node=Skin.ornament(host,360,640,720,1280,function(_,_,vg)
        if not fx.mode then return end
        sheet=sheet or Sheet.Load('image/ui_atlases/hero_yuxu.json')
        if not sheet then return end
        local page,aw,ah=sheet:GetPageForFrame(1)
        local image=Cache.Get(page)
        local iw,ih=Cache.GetSize(page)
        if image<=0 or iw~=aw or ih~=ah then return end
        fx:draw(function(key,x,y,w,h,alpha,r,s,c)
            if fx.height then
                y=y+(fx.height-1280)/2
                if key=="@panel" and h==1280 then h=fx.height end
            elseif fx.lower then
                if x==406 and key=="@text" and s=="+1" then y=y+fx.lower*.8
                elseif y>800 then y=y+fx.lower*.43 end
            end
            if key=='@panel' then
                nvgBeginPath(vg)
                nvgRoundedRect(vg,x-w/2,y-h/2,w,h,r)
                nvgFillColor(vg,rgb(c,alpha));nvgFill(vg)
            elseif key=='@text' then
                nvgFontFace(vg,Theme.FontFace(nil,'bold'))
                nvgFontSize(vg,h);nvgTextAlign(vg,NVG_ALIGN_CENTER+NVG_ALIGN_MIDDLE)
                nvgFillColor(vg,rgb(c,alpha));nvgText(vg,x,y,s)
            else
                local entry=sheet:GetFrameByKey(key)
                if not entry then return end
                local f=entry.frame
                local scale=math.min(w/f.w,h/f.h)
                local dx,dy=-f.w*scale*.5,-f.h*scale*.5
                nvgSave(vg);nvgTranslate(vg,x,y);nvgRotate(vg,r)
                nvgBeginPath(vg);nvgRect(vg,dx,dy,-dx*2,-dy*2)
                nvgFillPaint(vg,nvgImagePattern(vg,dx-f.x*scale,dy-f.y*scale,aw*scale,ah*scale,0,image,alpha))
                nvgFill(vg);nvgRestore(vg)
            end
        end,layer)
    end,id or 'yuxu_fx')
    return fx,node
end
return M
