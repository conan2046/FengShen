-- 按原版战力横幅的位图字体、箭头及两层 Spine 素材绘制。
local M = {}
local TextBatch=require('ui_atlas_batch')
local inset=require("gameui_layout").TEXT_SAFE
local path='image/effects/combat_power/glyphs/'
-- BMFont 的 width、height、xoffset、yoffset、xadvance。
local glyphs={
    [43]={28,27,-2,12,25},[45]={26,10,-1,21,25},[46]={13,13,-1,30,11},
    [48]={29,36,-2,7,25},[49]={20,35,-2,7,17},[50]={30,35,-3,7,25},
    [51]={30,36,-3,7,25},[52]={30,35,-3,7,25},[53]={30,36,-3,7,25},
    [54]={29,36,-2,7,25},[55]={27,35,-2,7,23},[56]={30,36,-3,7,25},
    [57]={29,36,-2,7,25},[19975]={48,41,-3,5,42},[20140]={48,43,-3,3,42},
    [20159]={43,45,-2,2,39},[20806]={46,43,-3,3,40},
}
local size=1.3

local function installBatch(holder)
    -- Web 首次提交离屏字形网格会阻塞渲染。直接用下方同一组图集字形，保留布局与动画。
    if GetPlatform and GetPlatform()=="Web" then return end
    if holder.textBatch_ then return end
    local batch=TextBatch.New(holder,{sheet='common',pad=0,blendGlyphs=true})
    if not batch then return end
    holder.textBatch_=batch
    local render,update,destroy=holder.Render,holder.Update,holder.Destroy
    function holder:Render(nvg)
        render(self,nvg)
        if batch.ready and not batch:Draw(nvg,self:GetAbsoluteLayout()) then
            for _,child in ipairs(self:GetChildren()) do child:SetVisible(true) end
        end
    end
    function holder:Update(dt)
        if update then update(self,dt) end
        local previous=batch.ready;batch:Update()
        if previous~=batch.ready then
            for _,child in ipairs(self:GetChildren()) do child:SetVisible(not batch.ready) end
        end
    end
    function holder:Destroy()
        batch:Destroy();self.textBatch_=nil
        destroy(self)
    end
end

local function drawNumber(ui, holder, text, color)
    holder:ClearChildren()
    local width=0
    local left,right,top,bottom=0,0,0,44*size
    local frames={}
    for _,code in utf8.codes(text) do
        local g=glyphs[code]
        if g then
            if color=='gold' and code>=10000 and width>0 then width=width-4*size end
            local pad=color=='gold' and 0 or 3
            frames[#frames+1]={key=color..'_'..code,x=width+(g[3]-pad)*size,
                y=(g[4]-pad)*size,w=(g[1]+2*pad)*size,h=(g[2]+2*pad)*size}
            local f=frames[#frames]
            left,right=math.min(left,f.x),math.max(right,f.x+f.w)
            top,bottom=math.min(top,f.y),math.max(bottom,f.y+f.h)
            width=width+(g[5]+(color=='gold' and 0 or 4.5))*size
        end
    end
    -- 步进仅用于排字，实际包围盒还包含负偏移、单位字和描边。
    -- 合批与回退使用完全相同的位置，避免万、亿等字底部被固定行高截断。
    width=math.ceil(right-left+2*inset)
    for _,f in ipairs(frames) do
        f.x,f.y=f.x-left+inset,f.y-top+1
        holder:AddChild(ui.Panel {position='absolute',left=f.x,top=f.y,width=f.w,height=f.h,
            backgroundImage=path..f.key..'.png',backgroundFit='fill',pointerEvents='none'})
        f.key='image__effects__combat_power__glyphs__'..f.key
    end
    holder:SetStyle({width=width,height=math.ceil(bottom-top)+2,flexShrink=0})
    installBatch(holder)
    if holder.textBatch_ then holder.textBatch_:SetFrames(frames,width) end
end

function M.New(ui, root, width, height, format)
    return {ui=ui,root=root,width=width,height=height,format=format}
end

function M.SetPower(self, value, previous, zIndex)
    local old=previous or self.target
    self.target=value
    if old == nil or old == value then return end
    local wasPlaying=self.widget~=nil
    if self.widget then self.widget:Destroy() end
    local UI=self.ui
    local rising=value>old
    -- 原场景 720×1280：中心 y=640-373.498，按屏幕高度等比例定位。
    local panel=UI.Panel {position='absolute',left=(self.width-760)/2,top=self.height*(266.502/1280)-65,
        width=760,height=130,zIndex=zIndex or 550,pointerEvents='none',justifyContent='center',alignItems='center'}
    self.widget=panel
    panel:AddChild(UI.Spine {src='image/effects/combat_power/efx_main_zhanlitisheng_down.skel',
        animation='efx_main_zhanlitisheng_down',loop=true,pma=false,objectFit='fill',
        position='absolute',left=130,top=0,width=500,height=160,pointerEvents='none'})
    local row=UI.Panel {flexDirection='row',alignItems='center',justifyContent='center',gap=0,pointerEvents='none'}
    self.upper=UI.Spine {src='image/effects/combat_power/efx_main_zhanlitisheng_up.skel',
        animation='efx_main_zhanlitisheng_up',loop=false,pma=false,objectFit='contain',
        width=68,height=68,pointerEvents='none'}
    self.upper:SetVisible(wasPlaying); row:AddChild(self.upper)
    self.total=UI.Panel {height=44*size,pointerEvents='none'}
    drawNumber(UI,self.total,self.format(old),'gold'); row:AddChild(self.total)
    self.delta=UI.Panel {flexDirection='row',alignItems='center',pointerEvents='none'}
    local number=UI.Panel {height=44*size,pointerEvents='none'}
    drawNumber(UI,number,(rising and '+' or '-')..self.format(math.abs(value-old)),rising and 'green' or 'red')
    self.delta:AddChild(number)
    self.delta:AddChild(UI.Panel {width=48,height=64,marginLeft=2,backgroundImage=path..(rising and 'arrow_green.png' or 'arrow_red.png'),
        backgroundFit='contain',pointerEvents='none'})
    row:AddChild(self.delta); panel:AddChild(row); self.root:AddChild(panel)
    self.start=old; self.elapsed=0; self.lastText=self.format(old)
    self.countingFrom=wasPlaying and 0 or 0.3
    self.upperDelay=wasPlaying and 0 or 0.4
end

function M.Update(self, dt)
    if not self.widget then return end
    self.elapsed=self.elapsed+dt
    local t=self.elapsed
    local count=t-self.countingFrom
    local function circ(x) return 1-math.sqrt(1-math.min(1,math.max(0,x))^2) end
    local scale=self.countingFrom==0 and 1 or (1.6/1.8)
    if count<0 then
        scale=t<0.2 and circ(t/0.2) or 1-(0.2/1.8)*circ((t-0.2)/0.1)
    end
    if self.upperDelay>0 and t>=self.upperDelay then
        self.upper:SetVisible(true); self.upper:SetAnimation('efx_main_zhanlitisheng_up',false)
        self.upperDelay=0
    end
    local steps=math.max(1,math.ceil(math.min(5,math.abs(self.target-self.start))))
    local exitAt=1+(steps-1)*0.2/steps
    local fraction=math.max(0,math.min(1,(count-0.8)/0.2))
    local step=count>=0.8 and math.min(steps,1+math.floor((count-0.8)*steps/0.2)) or 0
    local shown=self.format(math.floor(self.start+(self.target-self.start)*step/steps+0.5))
    if shown~=self.lastText then drawNumber(self.ui,self.total,shown,'gold'); self.lastText=shown end
    self.delta:SetStyle({opacity=1-fraction,translateX=-55*fraction})
    local exit=count-exitAt
    local opacity=1
    if exit>=0 then
        opacity=math.max(0,1-exit/0.15)
        scale=exit<0.05 and (scale+(1-scale)*circ(exit/0.05)) or (1-circ((exit-0.05)/0.1))
    end
    self.widget:SetStyle({scale=scale,opacity=opacity})
    if exit>=0.15 then self.widget:Destroy(); self.widget=nil end
end

return M
