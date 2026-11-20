-- 博物馆 font_flash 的三层贴图：属性行点击时播放一次，复用实例。
local UI = require("urhox-libs/UI")
local M = {}

local DURATION = 0.65
local LINE = "image/effects/attr_flash/guangxian_43_rgba.png"
local STAR = "image/effects/attr_flash/soraka_heal_sparkle_rgba.png"
local GLOW = "image/effects/attr_flash/glow_point2_yellow_rgba.png"

---@class AttrFlashPanel : Panel
---@field elapsed number
---@field pendingLabel Label?
---@field pendingText string?
---@field valueDelay number?
---@field Play fun(self: AttrFlashPanel)
---@field Stop fun(self: AttrFlashPanel)
---@field UpdateValue fun(self: AttrFlashPanel, label: Label, text: string, animate: boolean)

---@param flash AttrFlashPanel
local function flushValue(flash)
    local label, text = flash.pendingLabel, flash.pendingText
    flash.pendingLabel, flash.pendingText, flash.valueDelay = nil, nil, nil
    if label then label:SetText(text) end
end

---@return AttrFlashPanel
function M.Attach(row, id)
    local flash = UI.Panel {
        id = "attr_flash_" .. tostring(id), position = "absolute",
        left = 0, right = 0, top = 0, bottom = 0,
        pointerEvents = "none", zIndex = 5,
    }
    ---@cast flash AttrFlashPanel
    flash.elapsed = DURATION

    function flash:Play()
        ---@cast self AttrFlashPanel
        self.elapsed = 0
    end

    function flash:Stop()
        ---@cast self AttrFlashPanel
        self.elapsed = DURATION
        flushValue(self)
    end

    -- 只延迟数字的显示；连续加点合并为最新值，不因重播闪光而无限推迟。
    function flash:UpdateValue(label, text, animate)
        ---@cast self AttrFlashPanel
        if animate or self.pendingLabel then
            if not self.pendingLabel then self.valueDelay = DURATION * 0.5 end
            self.pendingLabel, self.pendingText = label, text
        else
            label:SetText(text)
        end
    end

    function flash:Update(dt)
        ---@cast self AttrFlashPanel
        if self.elapsed < DURATION then
            self.elapsed = math.min(DURATION, self.elapsed + dt)
        end
        if self.valueDelay then
            self.valueDelay = self.valueDelay - dt
            if self.valueDelay <= 0 then flushValue(self) end
        end
    end

    function flash:Render(nvg)
        ---@cast self AttrFlashPanel
        if self.elapsed >= DURATION then return end
        local l = self:GetAbsoluteLayout()
        if l.w <= 0 or l.h <= 0 then return end
        local t = self.elapsed / DURATION
        local alpha = math.min(1, t / 0.12) * (1 - t) ^ 1.4
        local cy = l.y + l.h * 0.5
        local expansion = 0.72 + t * 0.38
        -- 黑底加色图转为直通道 RGBA，透明混合避免浅色底上过曝发白。
        nvgSave(nvg)
        nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)
        nvgGlobalCompositeOperation(nvg, NVG_SOURCE_OVER)
        -- 贴图只有中间一小条亮部，按行高直铺会被压成细线；放大纵向光晕后仍裁在本行内。
        local lineW, lineH = l.w, l.h * 3.6
        self:RenderBackgroundImage(nvg, LINE, {
            x = l.x + (l.w - lineW) * 0.5, y = cy - lineH * 0.5,
            w = lineW, h = lineH,
        }, "fill", nil, 0, {255, 180, 42, 255}, alpha * 0.28)
        local glowW, glowH = l.w * 0.8, l.h * (2 + t * 0.5)
        self:RenderBackgroundImage(nvg, GLOW, {
            x = l.x + l.w * 0.48 - glowW * 0.5, y = cy - glowH * 0.5,
            w = glowW, h = glowH,
        }, "fill", nil, 0, {255, 180, 42, 255}, alpha * 0.38)
        for i = 1, 4 do
            -- 四颗星错峰亮起和熄灭，避免同时淡出后看不出闪烁。
            local phase = (self.elapsed - (i - 1) * 0.07) / 0.36
            local pulse = phase > 0 and phase < 1 and math.sin(phase * math.pi) or 0
            local size = l.h * (1.1 + (i % 2) * 0.18) * expansion
            local x = l.x + l.w * (0.12 + (i - 1) * 0.25)
            local y = cy + ((i % 2) * 2 - 1) * l.h * 0.16
            self:RenderBackgroundImage(nvg, STAR, {
                x = x - size * 0.5, y = y - size * 0.5, w = size, h = size,
            }, "fill", nil, 0, {255, 180, 42, 255}, pulse * 0.95)
            -- 保留加大的四角星核，中心也用金色，避免亮部再次发白。
            if pulse > 0 then
                local radius = l.h * (0.13 + pulse * 0.11)
                local inner = radius * 0.22
                nvgSave(nvg)
                nvgGlobalCompositeOperation(nvg, NVG_SOURCE_OVER)
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, x, y - radius)
                nvgLineTo(nvg, x + inner, y - inner)
                nvgLineTo(nvg, x + radius * 0.72, y)
                nvgLineTo(nvg, x + inner, y + inner)
                nvgLineTo(nvg, x, y + radius)
                nvgLineTo(nvg, x - inner, y + inner)
                nvgLineTo(nvg, x - radius * 0.72, y)
                nvgLineTo(nvg, x - inner, y - inner)
                nvgClosePath(nvg)
                nvgFillColor(nvg, nvgRGBA(255, 185, 35, math.floor(pulse * 255)))
                nvgFill(nvg)
                nvgStrokeWidth(nvg, 1.5)
                nvgStrokeColor(nvg, nvgRGBA(210, 140, 35, math.floor(pulse * 230)))
                nvgStroke(nvg)
                nvgRestore(nvg)
            end
        end
        nvgRestore(nvg)
    end

    row:AddChild(flash)
    return flash
end

return M
