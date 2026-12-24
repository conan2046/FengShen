-- ItemPrefab/spineNode。道具框按 720 宽传入，配置开关独立于品质和领取状态。
local UI=require("urhox-libs/UI")
local M={}
local function render(self,nvg)
    local l=self:GetAbsoluteLayout()
    if l.w<=0 or l.h<=0 then return end
    -- 背包和预览长列表按首次绘制加载，复用格子时随旧图标销毁。
    if not self.spineInstance_ then
        if not self:LoadSpine("image/item_frame_fx/1.skel") then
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
local function update(self,dt)
    local inst=self.spineInstance_
    if not inst then return end
    inst:Update(dt)
    if self:IsAnimationComplete(0) then
        self:SetVisible(false)
        self:UnloadSpine()
    end
end
function M.attach(host,item,size,x,y)
    if item.spineBox~=1 then return end
    local center=size/2
    local node=UI.Spine{animation="animation",loop=false,pma=false,pointerEvents="none",
        position="absolute",left=((x or center)-size/2)*1.5,top=((y or center)-size/2)*1.5,
        width=size*1.5,height=size*1.5}
    node.Render,node.Update=render,update
    node.itemEffectId=item.id
    host:AddChild(node)
    return node
end
return M
