-- 将历史图片路径作为图集帧标识；UI 退化绘制也直接读取图集，不依赖已删除的碎图。
local SpriteSheet=require('urhox-libs/Sprite/SpriteSheet')
local ImageCache=require('urhox-libs/UI/Core/ImageCache')
local M={}
local compressedSlices={
    ['image/Panel_Attr_RowBg_904.png']={slice={0,32,0,32}},
    ['image/Panel_Attr_RowBg.png']={slice={0,32,0,32}},
    ['image/equipment_page/02_Button_PrimaryAction_Default_001.png']={slice={0,30,0,30},aspect=640/192},
}
local function resolve(path)
    if type(path)~='string' then return end
    local gear=path:match('^image/hero_equipment/([%w_]+)%.png$')
    if gear then return 'hero_equipment',gear end
    local item=path:match('^image/hero_rewards/(item_%d+)%.png$')
    if item then return 'hero_rewards',item end
    local portraitGroup,portraitName=path:match('^image/monster_atlas_spine/(%a+)/(%d+)%.png$')
    if portraitGroup=='display' or portraitGroup=='icon' then return 'monster_'..portraitGroup,portraitName end
    local name,state=path:match('^image/fengshen_ui/(nav_.+_(%a+))%.png$')
    if name and (state=='normal' or state=='selected') then return 'nav',name end
    name=path:match('^image/combat_power/glyphs/([^/]+)%.png$')
    if name then return 'glyphs',name end
    name=path:match('^image/skill_icons/([^/]+)%.png$')
    if name then return 'icons','skill_'..name end
    name=path:match('^image/equipment_runes_v1/([^/]+)%.png$')
    if name and name~='shortcut' then return 'icons','rune_'..name end
    name=path:match('^image/(Skill_Gen_[1-6])%.png$')
    if name then return 'skill_gems','gem_'..name end
    name=path:match('^image/(ui_dikuang_icon_0[1-8])%.png$')
    if name then return 'icons','frame_'..name end
    if path:match('^image/[^/]+%.png$') or path:match('^image/pet%-ui%-icons/[^/]+%.png$')
        or path:match('^image/pets%-20261103/[^/]+%.png$')
        or path:match('^image/fengshen_ui/[^/]+%.png$')
        or path:match('^image/evolution/[^/]+%.png$')
        or path:match('^image/equipment_defaults/[^/]+%.png$')
        or path:match('^image/equipment_detail/[^/]+%.png$')
        or path:match('^image/equipment_page/[^/]+%.png$')
        or path=='image/equipment_runes_v1/shortcut.png'
        or path=='image/skill_tree/skill_point.png' then
        return 'common',(path:gsub('%.png$',''):gsub('/','__'))
    end
end

-- 公共图集下载失败或仍是占位图时，保留弹窗的可读底色和关闭标记。
local function missingDialogArt(ctx,key,l,opacity)
    if key~="image__fengshen_ui__panel_sliced" and key~="image__xmfs_btn_08" then return end
    local x,y,w,h=l.x,l.y,l.w,l.h
    if w<=0 or h<=0 then return end
    local alpha=math.floor(255*(opacity or 1))
    nvgSave(ctx)
    nvgBeginPath(ctx)
    if key=="image__fengshen_ui__panel_sliced" then
        nvgRoundedRect(ctx,x,y,w,h,math.min(24,w/2,h/2))
        nvgFillColor(ctx,nvgRGBA(255,246,226,alpha))
        nvgFill(ctx)
    else
        local cx,cy,r=x+w/2,y+h/2,math.min(w,h)/2
        nvgCircle(ctx,cx,cy,r)
        nvgFillColor(ctx,nvgRGBA(161,56,23,alpha))
        nvgFill(ctx)
        nvgBeginPath(ctx)
        nvgMoveTo(ctx,cx-r*.5,cy-r*.5)
        nvgLineTo(ctx,cx+r*.5,cy+r*.5)
        nvgMoveTo(ctx,cx-r*.5,cy+r*.5)
        nvgLineTo(ctx,cx+r*.5,cy-r*.5)
        nvgStrokeColor(ctx,nvgRGBA(255,246,226,alpha))
        nvgStrokeWidth(ctx,r*.2)
        nvgStroke(ctx)
    end
    nvgRestore(ctx)
end

function M.Install(UI)
    local Widget=UI.Widget
    if Widget.fengshenAtlasImagesInstalled_ then return end
    Widget.fengshenAtlasImagesInstalled_=true
    local original=Widget.RenderBackgroundImage
    function Widget:RenderBackgroundImage(nvg,path,l,fit,slice,radius,tint,opacity)
        local group,key=resolve(path)
        if not group then return original(self,nvg,path,l,fit,slice,radius,tint,opacity) end
        local sheet=SpriteSheet.Load('image/ui_atlases/'..group..'.json')
        local frame=sheet and sheet:GetFrameByKey(key)
        if not frame then return original(self,nvg,path,l,fit,slice,radius,tint,opacity) end
        local page,aw,ah=sheet:GetPageForFrame(1)
        local image=ImageCache.Get(page)
        local iw,ih=ImageCache.GetSize(page)
        if image<=0 or iw~=aw or ih~=ah then
            if group=='common' then missingDialogArt(nvg,key,l or self:GetAbsoluteLayout(),opacity) end
            return
        end
        l=l or self:GetAbsoluteLayout();fit=fit or 'fill';radius=radius or 0
        if not l or l.w<=0 or l.h<=0 then return end
        local sw,sh=frame.sourceSize.w,frame.sourceSize.h
        local compressed=compressedSlices[path]
        local originalFit=fit
        if compressed then fit='sliced';slice=compressed.slice end
        if fit=='sliced' and slice then
            local top,right,bottom,left=slice[1] or 0,slice[2] or 0,slice[3] or 0,slice[4] or 0
            local st,sr,sb,sl=top,right,bottom,left
            if path=='image/equipment_detail/frame_rainbow.png' then st,sr,sb,sl=top*0.75,right*0.75,bottom*0.75,left*0.75 end
            local x,y,w,h=l.x,l.y,l.w,l.h
            if compressed and compressed.aspect and (originalFit=='contain' or originalFit=='cover') then
                local aspect=compressed.aspect
                local scale=originalFit=='contain' and math.min(w/aspect,h) or math.max(w/aspect,h)
                w,h=aspect*scale,scale;x=l.x+(l.w-w)/2;y=l.y+(l.h-h)/2
            end
            local fx=left+right>0 and math.min(1,w/(left+right)) or 1
            local fy=top+bottom>0 and math.min(1,h/(top+bottom)) or 1
            local dx={x,x+left*fx,x+w-right*fx}
            local dy={y,y+top*fy,y+h-bottom*fy}
            local dw={left*fx,w-(left+right)*fx,right*fx};local dh={top*fy,h-(top+bottom)*fy,bottom*fy}
            local sx={0,sl,sw-sr};local sy={0,st,sh-sb}
            local widths={sl,sw-sl-sr,sr};local heights={st,sh-st-sb,sb}
            local f=frame.frame
            nvgSave(nvg);nvgIntersectScissor(nvg,l.x,l.y,l.w,l.h)
            -- 器灵图鉴淡显时不重复叠画接缝。其他九宫保留原有边缘抗锯齿。
            local bleed=self.spiritFrame and 0 or 0.5
            if self.spiritFrame then nvgShapeAntiAlias(nvg,0) end
            for row=1,3 do for col=1,3 do
                if dw[col]>0 and dh[row]>0 and widths[col]>0 and heights[row]>0 then
                    local xs,ys=dw[col]/widths[col],dh[row]/heights[row]
                    local px=dx[col]-(f.x+sx[col])*xs;local py=dy[row]-(f.y+sy[row])*ys
                    local paint
                    if tint then
                        paint=nvgImagePatternTinted(nvg,px,py,aw*xs,ah*ys,0,image,
                            nvgRGBA(tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*(opacity~=nil and opacity or 1))))
                    else paint=nvgImagePattern(nvg,px,py,aw*xs,ah*ys,0,image,opacity~=nil and opacity or 1) end
                    -- Slight overlap closes antialiased gaps at fractional display scales.
                    nvgBeginPath(nvg);nvgRect(nvg,dx[col]-bleed,dy[row]-bleed,dw[col]+bleed*2,dh[row]+bleed*2)
                    nvgFillPaint(nvg,paint);nvgFill(nvg)
                end
            end end
            nvgRestore(nvg);return
        end
        local x,y,w,h=l.x,l.y,l.w,l.h
        if fit=='contain' or fit=='cover' then
            local scale=fit=='contain' and math.min(w/sw,h/sh) or math.max(w/sw,h/sh)
            w,h=sw*scale,sh*scale;x=l.x+(l.w-w)/2;y=l.y+(l.h-h)/2
        end
        local sx,sy=w/sw,h/sh
        local f,o=frame.frame,frame.offset
        local fx,fy=x+o.x*sx,y+o.y*sy
        nvgSave(nvg);nvgIntersectScissor(nvg,fx,fy,f.w*sx,f.h*sy)
        if l.shape or type(radius)=='table' then
            local geom=l.shape and l or self:GetShapeGeometry(l,nil,radius)
            self:CreateShapePath(nvg,geom)
        else
            nvgBeginPath(nvg)
            if radius>0 then nvgRoundedRect(nvg,l.x,l.y,l.w,l.h,radius) else nvgRect(nvg,l.x,l.y,l.w,l.h) end
        end
        local paint
        if tint then
            paint=nvgImagePatternTinted(nvg,fx-f.x*sx,fy-f.y*sy,aw*sx,ah*sy,0,image,
                nvgRGBA(tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*(opacity~=nil and opacity or 1))))
        else
            paint=nvgImagePattern(nvg,fx-f.x*sx,fy-f.y*sy,aw*sx,ah*sy,0,image,opacity~=nil and opacity or 1)
        end
        nvgFillPaint(nvg,paint);nvgFill(nvg);nvgRestore(nvg)
    end
end
return M
