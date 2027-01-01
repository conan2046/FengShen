-- 修仙 HeroPowerComp 和 PowerTipComp 共用同一套底图和 FZCKJW 数字。
local UI=require("urhox-libs/UI")
local Sheet=require("urhox-libs/Sprite/SpriteSheet")
local Cache=require("urhox-libs/UI/Core/ImageCache")
local Theme=require("urhox-libs/UI/Core/Theme")
local Skin=require("hero_realm_skin")
local M={}
local sheet
local function texture()
    sheet=sheet or Sheet.Load("image/ui_atlases/hero_power.json")
    if not sheet then return end
    local page,w,h=sheet:GetPageForFrame(1)
    local image=Cache.Get(page)
    local iw,ih=Cache.GetSize(page)
    if image>0 and iw==w and ih==h then return image,w,h end
end

local function sprite(vg,image,aw,ah,key,x,y,w,h,angle,tint)
    local f=sheet:GetFrameByKey(key).frame
    local sx,sy=w/f.w,h/f.h
    nvgSave(vg)
    nvgTranslate(vg,x,y)
    if angle then nvgRotate(vg,angle) end
    local dx,dy=-w/2-f.x*sx,-h/2-f.y*sy
    nvgBeginPath(vg)
    nvgRect(vg,-w/2,-h/2,w,h)
    local paint=tint and nvgImagePatternTinted(vg,dx,dy,aw*sx,ah*sy,0,image,tint)
        or nvgImagePattern(vg,dx,dy,aw*sx,ah*sy,0,image,1)
    nvgFillPaint(vg,paint)
    nvgFill(vg)
    nvgRestore(vg)
end

-- Unity 原始坐标，原字号 24，数字平均步距 14.25。长数值按可用宽度等比缩放。
local advance=14.25
local function digits(vg,image,aw,ah,text,style,x,y,scale)
    for i=1,#text do
        sprite(vg,image,aw,ah,style..text:sub(i,i),x+advance*(i-.5)*scale,y,18*scale,25*scale)
    end
end
local function number(n) return string.format("%.0f",n) end

function M.Badge(parent,x,y,w,prefix,id)
    local h=w*64/229
    local host=UI.Panel{id=id and id.."_bar",position="absolute",left=(x-w/2)*1.5,
        top=(y-h/2)*1.5,width=w*1.5,height=h*1.5,pointerEvents="none"}
    parent:AddChild(host)
    local value=""
    local requirement=prefix=="战力要求:"
    Skin.ornament(host,w/2,h/2,229,64,function(_,_,vg)
        local image,aw,ah=texture()
        if not image then return end
        sprite(vg,image,aw,ah,"plate",114.5,32,229,64)
        local left=68
        if requirement then
            nvgFontFace(vg,Theme.FontFace(nil,"bold"))
            nvgFontSize(vg,16)
            nvgTextAlign(vg,NVG_ALIGN_LEFT+NVG_ALIGN_MIDDLE)
            nvgFillColor(vg,nvgRGBA(255,249,212,255))
            nvgText(vg,65,34,"要求")
            left=101
        end
        local s=math.min(1,(186-left)/(math.max(1,#value)*advance))
        digits(vg,image,aw,ah,value,"gold",(left+186-#value*advance*s)/2,34,s)
    end,id):SetStyle{left=0,top=0,width="100%",height="100%"}
    function host:SetPower(n)
        if self.power==n then return end
        self.power=n
        value=number(n)
    end
    return host
end

-- fx_ui_ZhanLi_Fire 的局部坐标转为向下正方向。网格火苗在平面上按投影角绘制。
local emitters={
    {key="flame",x=-53,y=16.1,w=9.2,h=43.2,angle=.683,delay=.4,g=83,b=37},
    {key="flame",x=25.3,y=11.3,w=9.4,h=44.4,angle=.683,delay=0,g=83,b=37},
    {key="flame",x=-94.3,y=13.8,w=11.7,h=50.4,angle=.13,delay=0,g=66,b=0,period=1},
    {key="spark",x=-54.4,y=-13.6,w=82.2,h=47.8,angle=-1.15,delay=0,g=175,b=131},
    {key="spark",x=82.5,y=-8.2,w=82.2,h=47.8,angle=-.717,delay=0,g=175,b=131},
}
local function fire(vg,image,aw,ah,t)
    nvgGlobalCompositeOperation(vg,NVG_LIGHTER)
    for i=0,math.min(3,math.floor(t*4)) do
        local age=t%0.25+i*.25
        local opacity=math.min(age/.52,(1-age)/.48)
        sprite(vg,image,aw,ah,"glow",113.5,48.9,183,81,nil,nvgRGBA(255,61,0,math.floor(136*opacity)))
    end
    nvgGlobalCompositeOperation(vg,NVG_SOURCE_OVER)
    for i,e in ipairs(emitters) do
        local age=t-e.delay
        local step=e.period or .5
        for k=math.floor(age/step),0,-1 do
            -- 复用 1~1.4 秒寿命区间，不占用游戏的随机序列。
            local f=(age-k*step)/(1+((i*7+k*3)%11)*.04)
            if f>=1 then break end
            local alpha=math.min(f/.17,.976,(1-f)/.25)
            local pos=e.key=="spark" and (.09+.91*f) or (.69*f)
            sprite(vg,image,aw,ah,e.key..math.floor(pos*16),114.5+e.x,32+e.y,e.w,e.h,
                e.angle,nvgRGBA(255,e.g,e.b,math.floor(alpha*255)))
        end
    end
end

local function drawTip(self,vg)
    local image,aw,ah=texture()
    if not image then return end
    sprite(vg,image,aw,ah,"plate",114.5,32,229,64)
    fire(vg,image,aw,ah,self.elapsed)
    local up=self.target>self.start
    local value,delta=self.shown,self.delta
    -- Tran_Main 由总战力、增减符号、变化量、方向箭头依次组成。
    local scale=math.min(1,226/((#value+#delta)*advance+54))
    local x=76.6
    digits(vg,image,aw,ah,value,"gold",x,34,scale)
    x=x+(#value*advance+12)*scale
    sprite(vg,image,aw,ah,up and "plus" or "minus",x+7*scale,34,14*scale,15*scale)
    x=x+16*scale
    digits(vg,image,aw,ah,delta,up and "green" or "red",x,34,scale)
    x=x+(#delta*advance+14)*scale
    sprite(vg,image,aw,ah,up and "rise" or "fall",x,34,24*scale,35*scale)
end

function M.New(ui,root,width,height)
    return {ui=ui,root=root,width=width,height=height}
end

function M.SetPower(self,value,previous,zIndex,centerY)
    local old=previous or self.target
    self.target=value
    if not old or old==value then return end
    if self.widget then self.widget:Destroy() end
    self.start,self.elapsed,self.shown,self.delta=old,0,number(old),number(math.abs(value-old))
    -- UIRoot 750 宽，底部中心锚点，PowerTipComp 自身放大 1.5 倍。
    local scale=1080/750
    local w,h=229*1.5*scale,64*1.5*scale
    local panel=self.ui.Panel{id="power_change",position="absolute",left=(self.width-w)/2,
        top=(centerY or self.height-317.5*scale)-h/2,width=w,height=h,zIndex=zIndex or 550,
        pointerEvents="none",overflow="visible"}
    self.root:AddChild(panel)
    self.widget=panel
    Skin.ornament(panel,0,0,229,64,function(_,_,vg)drawTip(self,vg)end)
        :SetStyle{left=0,top=0,width=w,height=h}
end

function M.Update(self,dt)
    if not self.widget then return end
    self.elapsed=self.elapsed+dt
    if self.elapsed>=2 then
        self.widget:Destroy()
        self.widget=nil
        return
    end
    -- DOCounter 默认 OutQuad 计数一秒，再保留最终值一秒。
    local remain=math.max(0,1-self.elapsed)
    self.shown=number(self.target+(self.start-self.target)*remain*remain)
end
return M
