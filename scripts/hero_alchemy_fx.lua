-- 只处理入炉表现。奖励已经入账，关闭或跳过动画不会再次扣料或发奖。
local UI=require("urhox-libs/UI")
local put=require("hero_dialog").put
local ornament=require("hero_realm_skin").ornament
local M={}

-- 保底道具只有暖色背光，其他奖品保留本身品质颜色。
function M.halo(parent,side)
    ornament(parent,side/2,side/2,162,162,function(_,_,vg)
        nvgBeginPath(vg)
        nvgCircle(vg,81,81,81)
        nvgFillPaint(vg,nvgRadialGradient(vg,81,81,44,81,
            nvgRGBA(255,183,58,205),nvgRGBA(255,82,11,0)))
        nvgFill(vg)
    end)
end

-- 炉身来自洞府 df_ys_06。图内 106 至 115 行是透明间隙，分别裁显炉盖与炉身。
-- fx_ui_LuZi 按炼丹窗口原位置模拟，独立拍摄粒子层，6×6 帧以加色叠到炉膛。
local function furnace(stage)
    local images=require("urhox-libs/UI/Core/ImageCache")
    local width=298
    local scale=width/526
    local height=545*scale
    local top=508-height/2
    local function part(id,start,finish)
        local clip=put(stage,UI.Panel{id=id,overflow="hidden",pointerEvents="none"},
            316,top+(start+finish)*scale/2,width,(finish-start)*scale)
        put(clip,UI.Panel{pointerEvents="none",backgroundImage="image/effects/alchemy/df_ys_06.png",
            backgroundFit="fill"},width/2,height/2-start*scale,width,height)
        return clip
    end
    part("alchemy_pot",110,545)
    local lid=part("alchemy_lid",0,110)
    local elapsed=0
    local node=ornament(stage,316,508-87*scale,272,384,function(_,_,vg)
        local handle=images.Get("image/effects/alchemy/fx_ui_LuZi.png")
        if not handle or handle<=0 then return end
        local frame=math.floor(elapsed*12)%36
        nvgGlobalCompositeOperation(vg,NVG_LIGHTER)
        nvgBeginPath(vg)
        nvgRect(vg,1,1,270,382)
        nvgFillPaint(vg,nvgImagePattern(vg,-(frame%6)*272,-(frame//6)*384,1632,2304,0,handle,1))
        nvgFill(vg)
    end,"alchemy_fire")
    function node:Update(dt) elapsed=(elapsed+dt)%3 end
    return lid
end

-- TrialShopWindow.playGetAni 每 0.1 秒收一件，0.5 秒按 sineIn 飞至炉口。
-- 收完即交给通用领奖窗，不播放倒药、喷发或二次飞出。
function M.mount(stage,slots)
    local lid=furnace(stage)
    local elapsed,done
    local interval,flight=.1,.5
    local duration=#slots*interval+flight
    function stage:Update(dt)
        if not done then return end
        elapsed=elapsed+dt
        local lift=math.max(0,math.min(1,elapsed/.2,(duration+.12-elapsed)/.12))
        lid:SetStyle{translateY=-54*lift}
        for i,s in ipairs(slots) do
            local t=(elapsed-i*interval)/flight
            if t>=1 then
                if s.node:IsVisible() then s.node:SetVisible(false) end
            elseif t>0 then
                local u=(1-math.cos(t*math.pi*.5))*1.5
                s.node:SetStyle{translateX=(316-s.x)*u,translateY=(425-s.y)*u,scale=1-.7*t}
            end
        end
        if elapsed>=duration+.12 then
            local finish=done
            done=nil
            for _,s in ipairs(slots) do
                s.node:SetStyle{translateX=0,translateY=0,scale=1}
                s.node:SetVisible(true)
            end
            finish()
        end
    end
    return function(finish) elapsed,done=0,finish end
end
return M
