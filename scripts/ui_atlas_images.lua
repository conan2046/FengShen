-- 将历史图片路径作为图集帧标识；UI 退化绘制也直接读取图集，不依赖已删除的碎图。
local SpriteSheet=require('urhox-libs/Sprite/SpriteSheet')
local ImageCache=require('urhox-libs/UI/Core/ImageCache')
local slices=require("evolution_image_slices")
local M={}

-- dialog_art 预加载文件。UI.Init 后再建 NanoVG 句柄，切页沿用同一份，UI.Shutdown 统一释放。
function M.WarmCommon()
    local sheet=SpriteSheet.Load("image/ui_atlases/common.json")
    if not sheet or not ImageCache.GetContext() then return end
    local page=sheet:GetPageForFrame(1)
    if page and ImageCache.Get(page)<=0 then
        -- ImageCache 也缓存失败的 0，清掉失败记录，允许首绘重试。
        ImageCache.Release(page)
    end
end
-- 对钩按原比例居中，点击和状态切换仍由外层控件处理。
function M.checkmark(side)
    local UI=require("urhox-libs/UI")
    return UI.Panel{width=side,height=side,flexShrink=0,backgroundImage="image/qr_ys_01.png",
        backgroundFit="contain",pointerEvents="none"}
end

-- common.png 的 image__item_selected，四角固定，透明中心不遮挡品质与图标。
function M.selectionFrame()
    local UI=require("urhox-libs/UI")
    return UI.Panel{backgroundImage="image/item_selected.png",backgroundFit="sliced",
        backgroundSlice={12,12,12,12},pointerEvents="none"}
end

-- 进化材料底板的纯色中心有一行五个透明像素。中心只取完好的色块，边框仍取完整原图。
local centerRegions={
    ["image/evolution/Panel_Materials_Default.png"]={32,32,16,16},
}
local compressedSlices={
    ['image/Panel_Attr_RowBg_904.png']={slice={0,32,0,32}},
}
-- 兼容旧背包、技能树和试炼的逻辑键。新主线仍按神通配置直接裁取 8 × 8 图集。
local skillCells={
    shield_ice=10,sk_berserk=18,sk_blood=3,sk_breaker=6,sk_crit=11,
    sk_execution=7,sk_flame=22,sk_gale=12,sk_god=14,sk_heal=27,
    sk_meteor=28,sk_phoenix=24,sk_samsara=17,sk_shadow=21,sk_slash=1,
    sk_soul=23,sk_storm=34,sk_thorns=13,sk_titan=9,sk_wind=4,
}
local skillFrames={}
local function skillFrame(cell)
    if not skillFrames[cell] then
        local side=144
        skillFrames[cell]={sourceSize={w=side,h=side},offset={x=0,y=0},
            frame={x=(cell-1)%8*side,y=(cell-1)//8*side,w=side,h=side}}
    end
    return skillFrames[cell]
end

function M.legacyFrame(path)
    local gem=path:match('^image/Skill_Gen_([1-6])%.png$')
    if gem then return 'hero_gems','item_30'..gem..'001' end
    local q=path:match('^image/ui_dikuang_icon_0([1-8])%.png$')
    if q then return 'hero_equipment','equip_quality_'..q..'_helmet' end
end

-- 单页图集共用同一份下载清单和就绪判断，不能将帧名送入图片缓存。
local atlasDir='image/ui_atlases/'
-- 绘卷的独立纹理生命周期由分组决定，封面和卡面使用不同的图片格式。
local function scrollExtension(group)
    if group=="hero_scroll_headers" then return ".png" end
    if group:match("^hero_scrolls_%d+$") then return ".jpg" end
end
local function texturePath(group)
    return atlasDir..group..(scrollExtension(group) or ".png")
end
function M.prefetch(groups,onDone)
    if not cache or not cache.DownloadResources then
        if onDone then onDone(true) end
        return
    end
    local files={}
    for _,group in ipairs(groups) do
        files[#files+1]=atlasDir..group..'.json'
        files[#files+1]=texturePath(group)
    end
    cache:DownloadResources(files,function(ok,failed)
        if not ok then print('[atlas] preload failed',groups[1],failed) end
        -- 首次打开时绘制可能早于下载完成，清除缓存的失败句柄，让下一帧重试。
        for _,group in ipairs(groups) do
            local page=texturePath(group)
            if not ImageCache.IsLoaded(page) then ImageCache.Release(page) end
        end
        if onDone then onDone(ok) end
    end)
end

-- 神通图标按 8 × 8 直接裁取，没有 SpriteSheet 描述。
local skillAtlasSide=1152
function M.textureReady(group)
    local page,w,h
    if group=="hero_skills" then
        page=atlasDir..group..'.png'
        w,h=skillAtlasSide,skillAtlasSide
    else
        local sheet=SpriteSheet.Load(atlasDir..group..'.json')
        if not sheet then return false end
        page,w,h=sheet:GetPageForFrame(1)
        if not page then return false end
    end
    if group=='landscape' then
        return require('ui_repeat_atlas').ready(ImageCache.GetContext(),page,w,h)
    end
    if scrollExtension(group) then
        return require("hero_scroll_images").texture(ImageCache.GetContext(),group,page,w,h)>0
    end
    if ImageCache.Get(page)<=0 then
        ImageCache.Release(page)
        return false
    end
    local iw,ih=ImageCache.GetSize(page)
    return iw==w and ih==h
end

function M.ready(groups)
    for _,name in ipairs(groups) do
        if not M.textureReady(name) then return false end
    end
    return true
end

local function resolve(path)
    if type(path)~='string' then return end
    local atlas,frame=path:match('^atlas:([%w_]+):([%w_]+)$')
    if atlas then return atlas,frame end
    local scripture=path:match('^image/hero_yuxu/([%w_]+)%.png$')
    if scripture then return 'hero_yuxu',scripture end
    local mark=path:match('^image/hero_marks/([%w_]+)%.png$')
    if mark then return 'hero_marks',mark end
    local gem=path:match('^image/hero_gems/([%w_]+)%.png$')
    if gem then return 'hero_gems',gem end
    local gear=path:match('^image/hero_equipment/([%w_]+)%.png$')
    if gear then return 'hero_equipment',gear end
    local item=path:match('^image/hero_rewards/(item_%d+)%.png$')
    if item and item:match('^item_3[01]%d0%d%d$') then
        local sheet,key=require('equipment_icons').GemFrame(tonumber(item:sub(6)))
        if sheet then return sheet,key end
    end
    if item then return 'hero_rewards',item end
    local pet=path:match('^image/fengshen_ui/(pet_%w+)%.png$')
    if pet then return 'hero_pets',pet end
    local legacy=path:match('^image/pets%-20261103/%w+%-(%w+)%.png$')
    if legacy then return 'hero_pets','pet_'..legacy end
    local portraitGroup,portraitName=path:match('^image/monster_atlas_spine/(%a+)/(%d+)%.png$')
    if portraitGroup=='display' then return 'monster_icon','portrait_'..portraitName,true end
    if portraitGroup=='icon' then return 'monster_icon',portraitName end
    local name=path:match('^image/skill_icons/([^/]+)%.png$')
    if name and skillCells[name] then return 'hero_skills',skillCells[name] end
    name=path:match('^image/equipment_runes_v1/([^/]+)%.png$')
    if name then return require('equipment_icons').GemFrame(name) end
    local group,key=M.legacyFrame(path)
    if group then return group,key end
    if path:match('^image/[^/]+%.png$') or path:match('^image/pet%-ui%-icons/[^/]+%.png$')
        or path:match('^image/fengshen_ui/[^/]+%.png$')
        or path:match('^image/evolution/[^/]+%.png$')
        or path:match('^image/equipment_defaults/[^/]+%.png$')
        or path:match('^image/equipment_detail/[^/]+%.png$')
        or path:match('^image/effects/combat_power/glyphs/[^/]+%.png$')
        or path=='image/guide/hand.png' or path=='image/guide/ring.png'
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

local extraPages={hero_equipment='hero_equipment_extra',hero_rewards='hero_rewards_extra'}
local requested={}

function M.Install(UI)
    local Widget=UI.Widget
    if Widget.fengshenAtlasImagesInstalled_ then return end
    Widget.fengshenAtlasImagesInstalled_=true
    -- 未进图集的单图和 JSON 组件也使用同一默认绘制，节点专用回调仍优先。
    Widget.RenderSlicedImage=slices.Render
    local original=Widget.RenderBackgroundImage
    function Widget:RenderBackgroundImage(nvg,path,l,fit,slice,radius,tint,opacity)
        local group,key,portrait=resolve(path)
        if not group then return original(self,nvg,path,l,fit,slice,radius,tint,opacity) end
        local page,aw,ah,frame,backdrop
        if group=='hero_skills' then
            page,aw,ah,frame='image/ui_atlases/hero_skills.png',skillAtlasSide,skillAtlasSide,skillFrame(key)
        else
            local sheet=SpriteSheet.Load(atlasDir..group..'.json')
            frame=sheet and sheet:GetFrameByKey(key)
            if sheet and not frame and extraPages[group] then
                group=extraPages[group]
                sheet=SpriteSheet.Load(atlasDir..group..'.json')
                if not sheet then return end
                frame=sheet:GetFrameByKey(key)
                -- 首次用到扩展页再拉取。下载回调清理可能已缓存的无效句柄。
                if frame and not requested[group] then
                    requested[group]=true
                    if not M.textureReady(group) then M.prefetch({group}) end
                end
            end
            if not frame then
                if path:sub(1,6)=='atlas:' then return end
                return original(self,nvg,path,l,fit,slice,radius,tint,opacity)
            end
            page,aw,ah=sheet:GetPageForFrame(1)
            if portrait then backdrop=sheet:GetFrameByKey('backdrop') end
        end
        local image,iw,ih
        if scrollExtension(group) then
            image=require("hero_scroll_images").texture(nvg,group,page,aw,ah)
            iw,ih=aw,ah
        else
            image=ImageCache.Get(page)
            iw,ih=ImageCache.GetSize(page)
        end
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
            local x,y,w,h=l.x,l.y,l.w,l.h
            if self.atlasSliceScale or key=="image__item_selected" then
                -- 图集按 720 宽出图，转到 1080 设计坐标后四角仍按原像素显示。
                local scale=self.atlasSliceScale or 1080/720
                top,right,bottom,left=st*scale,sr*scale,sb*scale,sl*scale
            elseif group=="hero_marks" and key=="altar" then
                local scale=w/sw
                top,right,bottom,left=st*scale,sr*scale,sb*scale,sl*scale
            end
            if compressed and compressed.aspect and (originalFit=='contain' or originalFit=='cover') then
                local aspect=compressed.aspect
                local scale=originalFit=='contain' and math.min(w/aspect,h) or math.max(w/aspect,h)
                w,h=aspect*scale,scale;x=l.x+(l.w-w)/2;y=l.y+(l.h-h)/2
            end
            local dx=slices.axis(x,w,left,right)
            local dy=slices.axis(y,h,top,bottom)
            local f=frame.frame
            local sx={f.x,f.x+sl,f.x+sw-sr,f.x+sw}
            local sy={f.y,f.y+st,f.y+sh-sb,f.y+sh}
            nvgSave(nvg);nvgIntersectScissor(nvg,l.x,l.y,l.w,l.h)
            slices.Draw(nvg,image,aw,ah,sx,sy,dx,dy,tint,opacity,centerRegions[path])
            nvgRestore(nvg);return
        end
        local x,y,w,h=l.x,l.y,l.w,l.h
        if fit=='contain' or fit=='cover' then
            local scale=fit=='contain' and math.min(w/sw,h/sh) or math.max(w/sw,h/sh)
            w,h=sw*scale,sh*scale;x=l.x+(l.w-w)/2;y=l.y+(l.h-h)/2
        end
        -- 详情图先铺同页山水，人物按原详情构图偏移；列表头像保持透明。
        if backdrop then
            local b=backdrop.frame
            nvgSave(nvg)
            nvgIntersectScissor(nvg,l.x,l.y,l.w,l.h)
            nvgBeginPath(nvg)
            nvgRect(nvg,x,y,w,h)
            nvgFillPaint(nvg,nvgImagePattern(nvg,x-b.x*w/b.w,y-b.y*h/b.h,aw*w/b.w,ah*h/b.h,0,image,opacity or 1))
            nvgFill(nvg)
            nvgRestore(nvg)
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
