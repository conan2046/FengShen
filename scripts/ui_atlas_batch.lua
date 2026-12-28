-- UI 图集批量渲染：同一图集的多个图块合为一个离屏网格，再作为一个 UI 图片绘制。
-- 任意资源不可用时返回 nil，由调用方沿用原控件绘制。
local SpriteSheet=require('urhox-libs/Sprite/SpriteSheet')
require('ui_atlas_images').Install(require('urhox-libs/UI'))
---@type any
local M={}
local DEFAULT_W,DEFAULT_H,DEFAULT_PAD=512,96,8
local retiredTextures={}

function M.New(holder,options)
    options=options or {}
    local W,H,PAD=math.ceil(options.width or DEFAULT_W),math.ceil(options.height or DEFAULT_H),options.pad or DEFAULT_PAD
    local ok,batch=pcall(function()
        local sheet,image,atlasW,atlasH
        if options.source then
            image,atlasW,atlasH=table.unpack(options.source)
        else
            sheet=assert(SpriteSheet.Load(options.sheetPath or ('image/ui_atlases/'..(options.sheet or 'common')..'.json')))
            image,atlasW,atlasH=sheet:GetPageForFrame(1)
        end
        local atlas=assert(cache:GetResource('Texture2D',image))
        assert(atlas:GetWidth()==atlasW and atlas:GetHeight()==atlasH, 'glyph atlas is not ready')
        local scene=Scene();scene:CreateComponent('Octree')
        local cameraNode=scene:CreateChild('atlas-camera')
        cameraNode.position=Vector3(W/200,-H/200,-1)
        local camera=cameraNode:CreateComponent('Camera')
        camera.orthographic=true;camera.orthoSize=H/100;camera.nearClip=.01;camera.farClip=30
        local object=scene:CreateChild('atlas-glyphs')
        local geometry=object:CreateComponent('CustomGeometry');geometry:SetDynamic(true)
        local material,technique
        if options.createMaterial then
            material=assert(options.createMaterial(atlas))
            technique=assert(material:GetTechnique(0))
        else
            local original=assert(cache:GetResource('Technique','Techniques/DiffVColUnlitAlpha.xml'))
            technique=assert(original:Clone())
            material=Material();material:SetTechnique(0,technique);material:SetTexture(TU_DIFFUSE,atlas)
            material:SetShaderParameter('MatDiffColor',Variant(Color(1,1,1,1)))
        end
        material:SetCullMode(CULL_NONE)
        -- 字形之间会叠印，透明边不能清掉上一字的描边。普通图块仍按原模式覆盖。
        for _,pass in ipairs(technique:GetPasses()) do
            pass:SetBlendMode(options.blendGlyphs and BLEND_ALPHA or BLEND_REPLACE)
            pass:SetDepthWrite(false)
        end
        local texture=Texture2D();texture:SetNumLevels(1)
        assert(texture:SetSize(W,H,Graphics:GetRGBAFormat(),TEXTURE_RENDERTARGET));texture:SetFilterMode(FILTER_BILINEAR)
        local viewport=Viewport(scene,camera)
        ---@type any
        local forward=assert(cache:GetResource('XMLFile','RenderPaths/Forward.xml'))
        viewport:SetRenderPath(forward)
        local path=viewport:GetRenderPath()
        for i=0,path:GetNumCommands()-1 do
            local command=path:GetCommand(i)
            if command.type==CMD_CLEAR then command.useFogColor=false;command.clearColor=Color(0,0,0,0) end
        end
        local surface=texture:GetRenderSurface();surface:SetViewport(0,viewport);surface:SetUpdateMode(SURFACE_MANUALUPDATE)
        return {sheet=sheet,aw=atlasW,ah=atlasH,scene=scene,camera=camera,geometry=geometry,
            material=material,technique=technique,texture=texture,viewport=viewport,surface=surface,holder=holder,
            targetW=W,targetH=H,pad=PAD,rejectOverlap=options.rejectOverlap}
    end)
    if not ok then return nil,batch end
    return setmetatable(batch,{__index=M})
end

function M:SetFrames(frames,width)
    self.ready=false;self.pending=0
    if width+self.pad*2>self.targetW or width<=0 then return false end
    local items={}
    for _,item in ipairs(frames) do
        local frame=item.sourceFrame or self.sheet:GetFrameByKey(item.key)
        if not frame then return false end
        local src,off,f=frame.sourceSize,frame.offset,frame.frame
        local x=item.x+item.w*off.x/src.w+self.pad;local y=item.y+item.h*off.y/src.h
        local w=item.w*f.w/src.w;local h=item.h*f.h/src.h
        if x<0 or y<0 or x+w>self.targetW or y+h>self.targetH then return false end
        if self.rejectOverlap then
            for _,other in ipairs(items) do
                if x<other.x+other.w and x+w>other.x and y<other.y+other.h and y+h>other.y then return false end
            end
        end
        items[#items+1]={frame=f,x=x,y=y,w=w,h=h,color=item.color}
    end
    local geo=self.geometry
    local function vertex(x,y,u,v,color)
        geo:DefineVertex(Vector3(x/100,-y/100,0));geo:DefineColor(color);geo:DefineTexCoord(Vector2(u,v))
    end
    geo:Clear();geo:SetNumGeometries(1);geo:BeginGeometry(0,TRIANGLE_LIST)
    for _,item in ipairs(items) do
        local f=item.frame;local u0,v0=f.x/self.aw,f.y/self.ah
        local u1,v1=(f.x+f.w)/self.aw,(f.y+f.h)/self.ah
        local x,y,w,h=item.x,item.y,item.w,item.h
        local c=item.color or {255,255,255,255}
        local color=Color(c[1]/255,c[2]/255,c[3]/255,(c[4] or 255)/255)
        vertex(x,y,u0,v0,color);vertex(x+w,y,u1,v0,color);vertex(x+w,y+h,u1,v1,color)
        vertex(x,y,u0,v0,color);vertex(x+w,y+h,u1,v1,color);vertex(x,y+h,u0,v1,color)
    end
    geo:Commit();geo:SetMaterial(self.material)
    if geo:GetNumVertices(0)~=#items*6 then return false end
    self.width=width;self.pending=3
    return true
end

function M:Update()
    if self.pending and self.pending>0 then
        self.surface:QueueUpdate();self.pending=self.pending-1
        if self.pending==0 then self.ready=true end
    end
end

function M:Draw(nvg,l)
    if not self.ready then return false end
    if not self.handle then self.context=nvg;self.handle=nvgCreateVideo(nvg,self.texture) end
    if not self.handle or self.handle==0 then self.ready=false;return false end
    local x=l.x-self.pad
    nvgBeginPath(nvg);nvgRect(nvg,x,l.y,self.width+self.pad*2,l.h)
    nvgFillPaint(nvg,nvgImagePattern(nvg,x,l.y,self.targetW,self.targetH,0,self.handle,1));nvgFill(nvg)
    return true
end

function M:Destroy()
    if self.handle and self.handle~=0 and self.context then nvgDeleteVideo(self.context,self.handle) end
    -- RenderSurface 的原生对象持有父纹理的裸指针。必须先释放 Lua 对
    -- surface 的引用，再销毁纹理；否则延迟 GC 会访问已经回收的纹理。
    if self.surface then
        self.surface:SetNumViewports(0)
        self.surface=nil
    end
    if self.texture then retiredTextures[#retiredTextures+1]=self.texture end
    self.handle=nil;self.scene=nil;self.camera=nil;self.geometry=nil;self.material=nil
    self.technique=nil;self.texture=nil;self.viewport=nil;self.surface=nil;self.sheet=nil;self.holder=nil
end

-- 合并一帧内的释放：先让渲染面 userdata 回收，再销毁仍被保活的父纹理。
function M.CollectRetired()
    if #retiredTextures==0 then return end
    local textures=retiredTextures
    retiredTextures={}
    collectgarbage('collect')
    for _,texture in ipairs(textures) do texture:Dispose() end
end
return M
