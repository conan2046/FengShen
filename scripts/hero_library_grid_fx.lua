-- 书格重绘只换父节点，正在播放的翻格特效仍按原进度播完。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local L=require("hero_library")
local M={}
local base="image/effects/library/efx_library_grid"
local clean=base.."bomb_clean"
local thunderSpeed=5/3

local function render(self,nvg)
    local inst=self.spineInstance_
    if not inst then return end
    local l=self:GetAbsoluteLayout()
    local w,h=l.w/5,l.h/6
    if w<=0 or h<=0 then return end
    -- 原预制体以 114 像素书格中心为骨架原点。
    local scale=math.min(w,h)/114
    inst:SetScale(scale,-scale)
    -- 雷符的 g 槽单独绘制原版问号牌，保留 hz1 火光。动画每帧会重写槽色。
    if self.path==clean and self:GetTrackTime()<.14 then
        self:FindSlot("g"):SetColor(1,1,1,0)
    end
    -- 同一次施法共享姿势。改位置后立刻同步骨骼，避免首帧绘制到左上角或十格重叠。
    for _,index in ipairs(self.targets) do
        inst:SetPosition(l.x+((index-1)%5+.5)*w,l.y+((index-1)//5+.5)*h)
        inst:UpdateWorldTransform()
        nvgSpineRender(nvg,inst)
    end
end

local function play(host,targets,path,cracked)
    local fx=UI.Spine{animation="animation",loop=false,defaultMix=0,pma=false,speed=path==clean and thunderSpeed or 1,
        position="absolute",left=0,top=0,width="100%",height="100%",pointerEvents="none"}
    fx.path,fx.targets,fx.cracked=path,targets,cracked
    fx.Render=render
    host:AddChild(fx)
end

local function start(fx)
    if not fx:LoadSpine(fx.path..".skel") then fx:Destroy();return end
    if fx.path==base then
        -- za 开启了 Spine 双色染色。暗部跟随揭开前的蓝格或金格，裂光保留亮色。
        local slot=fx:FindSlot("za")
        if fx.cracked then slot:SetDarkColor(.97,.64,.22)
        else slot:SetDarkColor(.27,.61,.90) end
    end
    -- 跳过单格首帧的问号牌和十字起手的空帧。
    fx:Update(fx.path==clean and .04 or 1/30)
end

local function update(self,dt)
    for i=#self.children,1,-1 do
        local fx=self.children[i]
        if fx:IsLoaded() then
            if fx:IsAnimationComplete() then fx:Destroy() end
        elseif self.ready[fx.path] then
            start(fx)
        else
            fx.waited=(fx.waited or 0)+dt
            if self.ready[fx.path]==false or fx.waited>1 then fx:Destroy() end
        end
    end
end

function M.clear(v)
    if v.gridFx then v.gridFx:Destroy();v.gridFx=nil end
end

function M.attach(v,p,cw,ch,cy,req)
    if v.gridFx and v.gridFx.floor~=v.p.floor then M.clear(v) end
    if v.p.skip==1 then M.clear(v);return end
    if not v.gridFx then
        local ready={}
        for _,path in ipairs({base,clean}) do
            if cache and cache.DownloadResource then
                cache:DownloadResource(path..".png",function(ok)ready[path]=ok end)
            else ready[path]=true end
        end
        local host=UI.Panel{id="yx_grid_fx",pointerEvents="none"}
        host.ready,host.floor,host.Update=ready,v.p.floor,update
        v.gridFx=host
    end
    D.put(p,v.gridFx,360,cy,cw*5,ch*6)
    if not req or req.op~="cell" then return end
    local cells=v.p.board.cells
    local cell=cells[req.index]
    if req.left==1 and cell.left==0 then
        play(v.gridFx,{req.index},base,L.cfg.cards[cell.id].cost>1)
    elseif req.left==0 and cell.used==1 and L.cfg.cards[cell.id].kind==3 then
        local targets={}
        for i=1,#cells do
            if L.inThunderCross(req.index,i) then targets[#targets+1]=i end
        end
        play(v.gridFx,targets,clean)
    end
end
return M
