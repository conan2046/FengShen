-- ItemPrefab/spineNode。道具框按 720 宽传入，配置开关独立于品质和领取状态。
local UI=require("urhox-libs/UI")
local M={}
local function render(self,nvg)
    local l=self:GetAbsoluteLayout()
    if l.w<=0 or l.h<=0 then return end
    -- 背包和预览长列表按首次绘制加载，复用格子时随旧图标销毁。
    if not self.spineInstance_ then
        if not self:LoadSpine("image/effects/item_frame_fx/1.skel") then
            self:SetVisible(false)
            return
        end
        self.spineInstance_:Update(0)
    end
    -- 骨架导出的画布是 720×1280。原道具中心在骨架原点，基准格为 100。
    local scale=math.min(l.w,l.h)/100
    local inst=self.spineInstance_
    inst:SetScale(scale,-scale)
    inst:SetPosition(l.x+l.w/2,l.y+l.h/2)
    nvgSpineRender(nvg,inst)
end
function M.attach(host,item,size,x,y)
    if item.spineBox~=1 then return end
    local half=size*.75
    local node=UI.Spine{animation="animation",loop=true,pma=false,pointerEvents="none",
        position="absolute",left=x and x*1.5 or "50%",top=y and y*1.5 or "50%",
        marginLeft=-half,marginTop=-half,
        width=size*1.5,height=size*1.5}
    -- 由 UI.Spine 持续更新，格子销毁时统一释放，数量层独立绘制。
    node.Render=render
    node.itemEffectId=item.id
    host:AddChild(node)
    return node
end
-- 征战装备常驻光效。沿用 iconSpine 分组，按真实槽位宽高定位，不复用方形道具框。
local tones={
    {255,189,252,153,99,222},{161,215,255,186,152,248},{154,252,255,88,142,255},
    {255,242,172,255,137,206},{255,193,146,255,90,156},
}
local function equipmentRender(self,c)
    local l=self:GetAbsoluteLayout()
    local w,h=l.w-12,l.h-12
    if w<=0 or h<=0 then return end
    local a=tones[self.effect]
    local t=time:GetElapsedTime()+self.offset
    local pulse=(math.sin(t*2.4)+1)*.5
    nvgSave(c)
    nvgTranslate(c,l.x+6,l.y+6)
    nvgBeginPath(c)
    nvgRoundedRect(c,0,0,w,h,4)
    nvgFillPaint(c,nvgLinearGradient(c,0,0,w,h,
        nvgRGBA(a[1],a[2],a[3],math.floor(188+42*pulse)),nvgRGBA(a[4],a[5],a[6],193)))
    nvgFill(c)
    nvgStrokeWidth(c,2)
    nvgStrokeColor(c,nvgRGBA(255,255,255,math.floor(96+105*pulse)))
    nvgStroke(c)
    -- 上下边缘轮流闪烁，避开右下角等级。直接绘制，逐帧不创建控件。
    for i=1,4 do
        local f=(t*.51+i*.27)%1
        local v=math.sin(math.pi*f)^3
        if v>.035 then
            local r=math.min(11,w*.12,h*.12)*v
            local x=w*(i==1 and .13 or i==2 and .82 or i==3 and .22 or .55)
            local y=h*(i==1 and .14 or i==2 and .21 or i==3 and .79 or .10)
            local glow=math.min(r*2.6,x,y,w-x,h-y)
            nvgBeginPath(c);nvgCircle(c,x,y,glow)
            nvgFillPaint(c,nvgRadialGradient(c,x,y,0,glow,nvgRGBA(247,253,255,190),nvgRGBA(202,251,255,0)))
            nvgFill(c)
            nvgBeginPath(c)
            for j=0,7 do
                local angle=j*math.pi/4
                local len=j%2==0 and r or r*.27
                local px,py=x+math.cos(angle)*len*.74,y+math.sin(angle)*len
                if j==0 then nvgMoveTo(c,px,py) else nvgLineTo(c,px,py) end
            end
            nvgClosePath(c);nvgFillColor(c,nvgRGBA(255,255,255,245));nvgFill(c)
        end
    end
    nvgRestore(c)
end

function M.equipment(host,w,h,order)
    local node=UI.Panel{id="worn_fx_"..order,position="absolute",left=0,top=0,width=w,height=h,
        pointerEvents="none",visible=false}
    node.offset=order*.41
    node.Render=equipmentRender
    host:AddChild(node)
    local effects=require("hero_world_view_config").iconFx
    return function(quality)
        local id=effects[quality]
        if node.effect==id then return end
        node.effect=id
        node:SetVisible(id~=nil)
    end
end
return M
