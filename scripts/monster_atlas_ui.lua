local UI = require('urhox-libs/UI')
local ImageSlices = require('evolution_image_slices')
local ImageCache = require('urhox-libs/UI/Core/ImageCache')
local SpriteSheet = require('urhox-libs/Sprite/SpriteSheet')
local GD = require('gamedata')
local Atlas = require('monster_atlas')
local C = Atlas.config
local T = C.text
local M = {}
M.Unlocked = Atlas.Unlocked
local ink, muted, green = {77,60,39,255}, {145,122,89,255}, {76,128,63,255}
local art = 'image/evolution/'
local GrayPiece = UI.Widget:Extend('AtlasGrayPiece')
---@type { path: string, nvg: NVGContextWrapper, handle: number, texture: Texture2D|nil }|nil
local grayPortrait

local function releaseGrayPortrait()
    local portrait = grayPortrait
    if portrait and portrait.handle > 0 and portrait.nvg == ImageCache.GetContext() then
        nvgDeleteVideo(portrait.nvg, portrait.handle)
    end
    grayPortrait = nil
end

local function grayImageHandle(nvg, path)
    local portrait = grayPortrait
    if portrait and portrait.path == path and portrait.nvg == nvg and portrait.handle > 0 then return portrait.handle end
    releaseGrayPortrait()
    local current = { path = path, nvg = nvg, handle = 0, texture = nil }
    grayPortrait = current
    local key=path and path:match('/display/(%d+)%.png$')
    local sheet=key and SpriteSheet.Load('image/ui_atlases/monster_icon.json')
    local frame=sheet and sheet:GetFrameByKey('portrait_'..key)
    local backdrop=sheet and sheet:GetFrameByKey('backdrop')
    if not frame or not backdrop then return 0 end
    local page,atlasWidth,atlasHeight=sheet:GetPageForFrame(1)
    local source = cache:GetResource('Image', page)
    if not source or source.width~=atlasWidth or source.height~=atlasHeight then return 0 end
    local f,b=frame.frame,backdrop.frame
    local image = Image()
    if not image:SetSize(b.w, b.h, 4) then return 0 end
    local gray = Color(0, 0, 0, 1)
    -- 与彩色详情复用同一裁切和偏移。仅对当前选中项合成一次，所有未收集碎片共享。
    local sx,sy=frame.sourceSize.w/b.w,frame.sourceSize.h/b.h
    for y = 0, b.h - 1 do
        local v=(y+.5)*sy-frame.offset.y
        for x = 0, b.w - 1 do
            local u=(x+.5)*sx-frame.offset.x
            local pixel = source:GetPixel(b.x+x, b.y+y)
            local luminance = pixel.r * 0.2126 + pixel.g * 0.7152 + pixel.b * 0.0722
            if u>=0 and u<f.w and v>=0 and v<f.h then
                local fg=source:GetPixelBilinear((f.x+u)/atlasWidth,(f.y+v)/atlasHeight)
                local light=fg.r*.2126+fg.g*.7152+fg.b*.0722
                luminance=luminance+(light-luminance)*fg.a
            end
            gray.r, gray.g, gray.b = luminance, luminance, luminance
            image:SetPixel(x, y, gray)
        end
    end
    local texture = Texture2D()
    if not texture:SetData(image, true) then return 0 end
    local handle = nvgCreateVideo(nvg, texture)
    if not handle or handle <= 0 then return 0 end
    current.handle, current.texture = handle, texture
    return handle
end

function GrayPiece:Render(nvg)
    local handle = grayImageHandle(nvg, self.props.sourceImage)
    if handle <= 0 then return end
    local l = self:GetAbsoluteLayout()
    local size = self.props.portraitSize
    nvgBeginPath(nvg)
    nvgRect(nvg, l.x, l.y, l.w, l.h)
    nvgFillPaint(nvg, nvgImagePattern(nvg, l.x - self.props.sourceX, l.y - self.props.sourceY, size, size, 0, handle, 1))
    nvgFill(nvg)
end

local function label(text, size, color)
    return UI.Label{text=text,fontSize=(size or 20)*0.75,fontColor=color or ink,fontFamily='sans',whiteSpace='nowrap',flexShrink=0}
end
local function place(parent, child, x, y, w, h)
    child:SetStyle{position='absolute',left=x,top=y,width=w,height=h}; parent:AddChild(child); return child
end
local function image(path, w, h, props)
    props=props or {}; props.width=w;props.height=h;props.backgroundImage=path;props.backgroundFit='fill';props.flexShrink=0
    return UI.Panel(props)
end
local function imageFit(path,w,h,props)
    local p=image(path,w,h,props);p:SetStyle{backgroundFit='contain'};return p
end
local function listIcon(path,size)
    local key=path and path:match('/icon/(%d+)%.png$')
    local sheet=key and SpriteSheet.Load('image/ui_atlases/monster_icon.json')
    local frame=sheet and sheet:GetFrameByKey(key)
    local w,h=frame and frame.sourceSize.w or 0,frame and frame.sourceSize.h or 0
    local fitW,fitH=size,size
    if w>0 and h>0 then
        local scale=size/math.max(w,h)
        fitW,fitH=w*scale,h*scale
    end
    local holder=UI.Panel{width=size,height=size,flexShrink=0,alignItems='center',justifyContent='center',pointerEvents='none'}
    holder:AddChild(image(path,fitW,fitH,{pointerEvents='none'}))
    return holder
end
local function state() return GD.main and GD.main.monsterAtlas end
function M.HasReward()
    if not state() then return false end
    for _,e in ipairs(C.entries) do if Atlas.LatestClaimable(Atlas.Progress(state(),e),e) then return true end end
    return false
end
function M.Build(opts)
    M.options=opts; M.page=opts.page
    -- 底板沿用主页面尺寸，内容保持原有的屏幕位置。
    M.page:SetStyle{padding=0,paddingHorizontal=0,paddingVertical=0,gap=0}
    M.summary=place(M.page,label('',38),67,35,650,48)
    local close=image(art..'Icon_Close_Default.png',40,40,{id='atlas_close'})
    close.props.onClick=function() opts.close() end;opts.bindPressFeedback(close)
    close:SetStyle{position='absolute',right=75,top=38};M.page:AddChild(close)
    local body=UI.Panel{position='absolute',left=66,right=66,top=108,bottom=71,flexDirection='row',gap=26};M.page:AddChild(body)
    local left=UI.Panel{width=246,flexShrink=0,minHeight=0};body:AddChild(left)
    left:AddChild(ImageSlices.Attach(image(art..'Divider_Columns_Default.png',2,'100%',{position='absolute',right=0,top=0,pointerEvents='none'}),'Divider_Columns_Default'))
    M.list=UI.ScrollView{id='atlas_list',position='absolute',left=0,right=22,top=0,bottom=0,scrollY=true,scrollX=false,showScrollbar=false}
    opts.setupScroll(M.list)
    M.listContent=UI.Panel{width=212,flexDirection='column',gap=10,paddingTop=2};M.list:AddChild(M.listContent);left:AddChild(M.list)
    M.detail=UI.Panel{width=674,flexGrow=1,flexBasis=0,minWidth=0,minHeight=0};body:AddChild(M.detail)
    return M.page
end
local function paintPieces(parent,entry,p)
    local size=350;local columns=C.tiers[entry.tier].columns;local rows=math.ceil(#entry.pieces/columns)
    local frame=UI.Panel{position='absolute',left=162,top=10,width=size,height=size,backgroundColor={233,219,187,255},borderColor={183,152,88,255},borderWidth=3,borderRadius=12,overflow='hidden'}
    parent:AddChild(frame)
    if p.activated then
        local scale=UI.GetScale() or 1
        M.pieceScale=scale>0 and scale or 1
        frame:AddChild(imageFit(entry.displayImage,size,size,{position='absolute',left=0,top=0,pointerEvents='none'}))
        return
    end
    local cw,ch=size/columns,size/rows
    local scale=UI.GetScale() or 1
    if scale<=0 then scale=1 end
    M.pieceScale=scale
    local gap=C.pieceGap/scale
    for i=1,#entry.pieces do
        local x=((i-1)%columns)*cw+gap/2;local y=math.floor((i-1)/columns)*ch+gap/2
        local tile=UI.Panel{position='absolute',left=x,top=y,width=cw-gap,height=ch-gap,overflow='hidden',borderWidth=1,borderColor={244,232,207,190},
            backgroundColor=not p.pieces[i] and {195,195,190,255} or nil,pointerEvents='none'}
        if p.pieces[i] then
            tile:AddChild(imageFit(entry.displayImage,size,size,{position='absolute',left=-x,top=-y,pointerEvents='none'}))
        else
            tile:AddChild(GrayPiece{position='absolute',left=0,top=0,width=cw-gap,height=ch-gap,pointerEvents='none',
                sourceImage=entry.displayImage,portraitSize=size,sourceX=x,sourceY=y})
        end
        frame:AddChild(tile)
    end
end
function M.Refresh(locate)
    if not M.page or not state() then return end
    local listX,listY=M.list:GetScroll()
    M.listContent:ClearChildren();M.detail:ClearChildren();M.rewardScroll=nil
    local activated=0
    for _,entry in ipairs(C.entries) do if Atlas.Progress(state(),entry).activated then activated=activated+1 end end
    M.summary:SetText(T.title..' ('..activated..'/'..#C.entries..')')
    for _,item in ipairs(M.order or {}) do
        local entry=item.entry;local p=Atlas.Progress(state(),entry);local selected=entry.id==M.selected
        local tier=C.tiers[entry.tier]
        local outline=GD.qById[tier.quality].rgba
        local normal=selected and 'Button_Skill_Selected.png' or 'Button_Skill_Normal.png'
        local row=image(art..normal,212,96,{id='atlas_entry_'..entry.id,flexDirection='row',alignItems='center',gap=8,paddingHorizontal=7,
            imageTint=tier.rowColor and (selected and tier.selectedRowColor or tier.rowColor) or nil})
        row:AddChild(listIcon(entry.image,71));local texts=UI.Panel{flexDirection='column',gap=7,minWidth=0}
        local nameText=label(entry.name,21,{0,0,0,255})
        local progressText=label(p.activated and T.activated or (Atlas.Count(p,entry)..' / '..#entry.pieces),17,{0,0,0,255})
        nameText:SetStyle{fontWeight='normal',letterSpacing=2,textStroke={width=0.8,color=outline}}
        progressText:SetStyle{fontWeight='normal',letterSpacing=1,textStroke={width=0.8,color=outline}}
        texts:AddChild(nameText);texts:AddChild(progressText);row:AddChild(texts)
        if Atlas.LatestClaimable(p,entry) then row:AddChild(UI.Panel{position='absolute',right=5,top=5,width=18,height=18,backgroundColor={245,87,81,255},borderColor={255,242,213,255},borderWidth=3,borderRadius=9,pointerEvents='none'}) end
        row.props.onClick=function()M.selected=entry.id;M.Refresh(true)end;M.options.bindPressFeedback(row);M.listContent:AddChild(row)
    end
    M.listContent:SetStyle{height=math.max(1,#(M.order or {}))*106};M.list:SetScrollDirect(listX or 0,listY or 0)
    local entry=Atlas.byId[M.selected] or C.entries[1];if not entry then return end
    local p=Atlas.Progress(state(),entry);local count=Atlas.Count(p,entry);local rewards=C.tiers[entry.tier].rewards
    local latest=Atlas.LatestClaimable(p,entry)
    if grayPortrait and (grayPortrait.path ~= entry.displayImage or count >= #entry.pieces) then releaseGrayPortrait() end
    paintPieces(M.detail,entry,p)
    local scroll=UI.ScrollView{id='atlas_rewards',position='absolute',left=7,top=370,width=660,height=110,scrollY=true,scrollX=false,showScrollbar=false}
    M.options.setupScroll(scroll)
    local rows=math.ceil(#rewards/3)
    local content=UI.Panel{width=660,height=math.max(110,rows*66-8),flexDirection='column',gap=8,justifyContent='center'};scroll:AddChild(content);M.detail:AddChild(scroll)
    local rewardRow
    for i,reward in ipairs(rewards) do
        if (i-1)%3==0 then rewardRow=UI.Row{width=660,height=58,gap=6,flexShrink=0,justifyContent='center'};content:AddChild(rewardRow) end
        local claimed=p.claimed[i];local ready=not claimed and count>=reward.pieces
        local color=claimed and {220,229,213,255} or ready and {250,232,173,255} or {218,215,207,255}
        local box=UI.Panel{width=216,height=58,flexShrink=0,borderRadius=8,borderWidth=ready and 2 or 1,borderColor=ready and {198,147,44,255} or {188,184,172,255},backgroundColor=color,paddingHorizontal=8,paddingVertical=6,gap=3,alignItems='center',justifyContent='center'}
        box:AddChild(label('奖励：'..reward.points..'点'..T.points,20,green))
        local progress=UI.Row{height=14,width=198,alignItems='center',justifyContent='center',gap=6,flexShrink=0}
        local track=UI.Panel{width=126,height=8,backgroundColor={192,183,165,255},borderRadius=4,overflow='hidden'}
        track:AddChild(UI.Panel{position='absolute',left=0,top=0,width=126*math.min(1,count/reward.pieces),height=8,backgroundColor={87,177,160,255},borderRadius=4})
        progress:AddChild(track);progress:AddChild(label(math.min(count,reward.pieces)..'/'..reward.pieces,15,muted));box:AddChild(progress)
        rewardRow:AddChild(box)
    end
    if locate and latest then scroll:SetScrollDirect(0,math.max(0,math.min(math.floor((latest-1)/3)*66,rows*66-8-110))) end
    local disabled=p.activated or not latest
    local btn=UI.Button{id='atlas_action',text=p.activated and T.activated or latest and T.claim or T.unclaimed,
        width=520,height=70,fontSize=22,fontFamily='sans',textColor={255,243,182,255},backgroundImage=art..'Button_Evolve_Normal.png',
        disabledBackgroundImage=art..'Button_Skill_Normal.png',backgroundFit=disabled and 'sliced' or 'fill',
        backgroundSlice={16,16,16,16},backgroundGradient=false,borderWidth=0,disabled=disabled}
    if not disabled then ImageSlices.Attach(btn,'Button_Evolve_Normal') end
    btn.props.onClick=function()
        local ok,points
        if latest then ok,points=GD.ClaimMonsterAtlas(entry,latest) end
        if ok then
            local nextIndex
            -- 当前图鉴奖励领完后，沿用已显示的排序，查找首个仍有红点的条目。
            if not Atlas.LatestClaimable(Atlas.Progress(state(),entry),entry) then
                for i,item in ipairs(M.order or {}) do
                    if Atlas.LatestClaimable(Atlas.Progress(state(),item.entry),item.entry) then
                        M.selected=item.entry.id;nextIndex=i;break
                    end
                end
            end
            M.options.changed();M.Refresh(nextIndex~=nil)
            if nextIndex then
                local x,y=M.list:GetScroll()
                local height=M.list:GetLayout().h
                if height>0 then
                    local top=2+(nextIndex-1)*106
                    local bottom=top+96
                    if top<y then y=top elseif bottom>y+height then y=bottom-height end
                    M.list:SetScrollDirect(x,math.max(0,math.min(y,M.listContent.props.height-height)))
                end
            end
            if points then M.options.notify('碎片收集成功，获得'..points..'属性点奖励','success') end
        else M.options.notify(T.failure) end
    end
    M.options.bindPressFeedback(btn)
    place(M.detail,btn,77,490,520,70)
end
function M.UpdateScale()
    local scale=UI.GetScale() or 1
    if scale>0 and M.pieceScale and math.abs(scale-M.pieceScale)>0.0001 then M.Refresh(false) end
end
function M.OnShown()
    M.order=Atlas.Order(state()); M.selected=M.order[1] and M.order[1].entry.id
    M.list:SetScrollDirect(0,0);M.Refresh(true)
end
return M
