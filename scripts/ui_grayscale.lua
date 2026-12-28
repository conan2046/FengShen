-- 单页纹理或一组图集帧，按首次使用在 GPU 上绘制一次。UI 缩放、滚动、选中均复用结果。
local UI=require("urhox-libs/UI")
local Images=require("urhox-libs/UI/Core/ImageCache")
local Sheet=require("urhox-libs/Sprite/SpriteSheet")
local Batch=require("ui_atlas_batch")
local Gray={}
local live={}
local shader="Shaders/BLGL/UIGrayscale.shader"

-- 参数为 RGB 亮度权重、灰度增益、偏色。可为单个建筑另加 0..255 的亮度偏移。
local function material(source,tone)
    local mat=Material()
    assert(mat:SetSurfaceShader(shader),"灰度材质加载失败")
    assert(mat:SetSurfaceTexture("atlas_map",source),"灰度图源未就绪")
    for k,v in pairs(tone) do mat:SetShaderParameter(k,Variant(Vector3(v[1],v[2],v[3]))) end
    return mat
end

-- 只缓存指定的帧，跳过大背景、选中态等不参与灰度显示的内容。
function Gray.atlas(group,keys,tone)
    return {group=group,keys=keys,tone=tone or {}}
end

function Gray.image(path,w,h,tone)
    return {source={path,w,h},tone=tone or {}}
end

local function layout(style)
    if style.source then
        local _,w,h=table.unpack(style.source)
        local rect={x=0,y=0,w=w,h=h}
        return style.source,w,h,{{x=0,y=0,w=w,h=h,color={0,0,0},
            sourceFrame={sourceSize=rect,offset=rect,frame=rect}}}
    end
    local sheet=Sheet.Load("image/ui_atlases/"..style.group..".json")
    if not sheet then return end
    local items,regions={},{}
    local x,y,w,row=2,2,0,0
    for _,spec in ipairs(style.keys) do
        local key,add=spec[1],spec[2] or 0
        local src=sheet:GetFrameByKey(key)
        if not src then return end
        local s=src.sourceSize
        if x>2 and x+s.w>1024 then y=y+row+4;x=2;row=0 end
        local item={sourceFrame=src,x=x,y=y,w=s.w,h=s.h,color={add,add,add}}
        regions[key]=item
        items[#items+1]=item
        x=x+s.w+4;w=math.max(w,x-2);row=math.max(row,s.h)
    end
    return {sheet:GetPageForFrame(1)},w,y+row+2,items,regions
end

local function prepare(style)
    local frame=time:GetFrameNumber()
    if style.batch or (style.retry and frame<style.retry) then return end
    style.retry=frame+10
    live[style]=true
    local source,w,h,items,regions=layout(style)
    if not source then return end
    local texture=cache:GetResource("Texture2D",source[1])
    if not texture or texture:GetWidth()~=source[2] or texture:GetHeight()~=source[3] then return end
    local b,err=Batch.New(nil,{source=source,width=w,height=h,pad=0,
        createMaterial=function(atlas)return material(atlas,style.tone)end})
    if not b then
        if not style.warned then print("[gray]",source[1],err);style.warned=true end
        style.retry=frame+120
        return
    end
    if not b:SetFrames(items,w) then
        b:Destroy()
        style.retry=math.huge
        print("[gray] 图集区域无效",source[1])
        return
    end
    b.surface:QueueUpdate()
    style.batch,style.regions,style.queued=b,regions,frame
end

local function handle(style,vg)
    if not style.batch then prepare(style) end
    local b=style.batch
    if not b then return end
    if b.context~=vg then
        if time:GetFrameNumber()<=style.queued then return end
        b.context=vg
        b.handle=nvgCreateVideo(vg,b.texture)
    end
    if b.handle and b.handle>0 then return b.handle,b.targetW,b.targetH end
end

local dim={145,145,145,255}
local function draw(node,vg,path,l,fit,slice,radius,tint,opacity)
    local style,key=node.grayStyle,node.grayKey
    local image,aw,ah,f
    if style then image,aw,ah=handle(style,vg) end
    if image then
        if not key then return node:RenderFitImage(vg,image,aw,ah,l,fit,radius,tint,opacity) end
        f=style.regions and style.regions[key] or key
    elseif type(key)=="table" then
        -- 规则网格在原图上直接裁切，无需每格创建一个整页大小的子控件。
        image=Images.Get(path)
        if image<=0 then return end
        aw,ah=Images.GetSize(path)
        f=key
        if style then tint=dim end
    else
        -- 下载、首帧离屏绘制或平台不支持时用原图压暗，避免空图及同步读回。
        return UI.Widget.RenderBackgroundImage(node,vg,path,l,fit,slice,radius,dim,opacity)
    end
    if type(f)~="table" or l.w<=0 or l.h<=0 then return end
    local sx,sy=l.w/f.w,l.h/f.h
    if fit=="contain" then sx=math.min(sx,sy);sy=sx end
    local w,h=f.w*sx,f.h*sy
    local x,y=l.x+(l.w-w)/2,l.y+(l.h-h)/2
    local ox,oy=x-f.x*sx,y-f.y*sy
    nvgBeginPath(vg);nvgRect(vg,x,y,w,h)
    if tint then
        local color=nvgRGBA(tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*(opacity or 1)))
        nvgFillPaint(vg,nvgImagePatternTinted(vg,ox,oy,aw*sx,ah*sy,0,image,color))
    else
        nvgFillPaint(vg,nvgImagePattern(vg,ox,oy,aw*sx,ah*sy,0,image,opacity or 1))
    end
    nvgFill(vg)
end

-- key 可为图集帧名或原图像素矩形。style=nil 恢复彩色，矩形仍可复用。
function Gray.bind(node,style,key)
    if node.grayStyle==style and node.grayKey==key then return end
    node.grayStyle,node.grayKey=style,key
    node.RenderBackgroundImage=(style or type(key)=="table") and draw or nil
    if style then prepare(style) end
end

function Gray.shutdown()
    for style in pairs(live) do
        if style.batch then style.batch:Destroy() end
        style.batch,style.regions,style.retry,style.warned=nil,nil,nil,nil
    end
    live={}
end
return Gray
