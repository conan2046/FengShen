-- 抽取结果的两档背光。和图标共用父节点，不注册计时器，也不消费抽取随机数。
local ornament=require("hero_realm_skin").ornament
local M={}
-- 每个入场分组的直接子节点依序对应整行，仅绘制视口及入场位移内的行。
function M.clipRows(band,scroll,step)
    band.CustomRenderChildren=function(self,vg,render)
        local top=select(2,scroll:GetScroll())
        local children=self:GetRenderChildren()
        local first=math.max(1,math.floor((top-55*1.5)/step)+1)
        local last=math.min(#children,math.ceil((top+scroll:GetLayout().h)/step))
        for row=first,last do render(children[row],vg) end
    end
end
local star={0,-7,1.7,-1.6,6,0,1.7,1.6,0,7,-1.7,1.6,-6,0,-1.7,-1.6}
local tones={
    {255,184,32,0xffd34e,0xfff2a2},
    {255,78,28,0xff763c,0xffcd69}
}

-- 传入 1080 设计坐标和图标尺寸。tier 1 为天品/史诗，2 为神品/传奇。
function M.backlight(host,x,y,size,tier,index)
    local tone=tones[tier]
    if not tone then return end
    local side=size*1.47/1.5
    local phase=index*2.4
    return ornament(host,x/1.5,y/1.5,side,side,function(path,_,c)
        local t=time:GetElapsedTime()
        local pulse=.5+.5*math.sin(t*3.2+phase)
        nvgTranslate(c,side/2,side/2)
        nvgScale(c,side/100,side/100)
        nvgBeginPath(c)
        nvgCircle(c,0,0,50)
        nvgFillPaint(c,nvgRadialGradient(c,0,0,18,50,
            nvgRGBA(tone[1],tone[2],tone[3],math.floor(195+55*pulse)),nvgRGBA(tone[1],tone[2],tone[3],0)))
        nvgFill(c)
        nvgSave(c)
        nvgRotate(c,phase+t*(tier==2 and .42 or .30))
        for i=1,12 do
            local long=i%2==0
            local scale=(long and .93 or .78)+.07*pulse
            nvgSave(c)
            nvgScale(c,scale,scale)
            local color=long and tone[4] or tone[5]
            nvgBeginPath(c)
            nvgMoveTo(c,-7,-21)
            nvgLineTo(c,0,-47)
            nvgLineTo(c,7,-21)
            nvgLineTo(c,0,-15)
            nvgClosePath(c)
            nvgFillColor(c,nvgRGBA(color>>16,(color>>8)&255,color&255,long and 166 or 122))
            nvgFill(c)
            nvgRestore(c)
            nvgRotate(c,math.pi/6)
        end
        nvgRestore(c)
        for i=1,tier+1 do
            local a=phase+i*math.pi*2/(tier+1)-t*.26
            local k=.76+.3*math.sin(t*4+phase+2*i)
            nvgSave(c)
            nvgTranslate(c,37*math.cos(a),37*math.sin(a))
            nvgScale(c,k,k)
            path(star,0xfff9cc)
            nvgRestore(c)
        end
    end,"recruit_light_"..index)
end

return M
