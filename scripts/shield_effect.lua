-- 护盾特效：按实体（主角、每只怪）独立维护一套 widget；只读取护盾状态，不改变战斗或存档。
local M = {}
M.displayScale = 1 -- 用户要求玄冰盾恢复原尺寸；回春使用独立缩放。

function M.Amount(entity, round)
    if not entity then return 0 end
    round = round or 0
    local amount = 0
    if entity.shieldBonusExpiresAt or not entity.shieldExpiresAfterRound or round <= entity.shieldExpiresAfterRound then
        amount = math.max(0, entity.shield or 0)
    end
    if entity.petShield then amount = amount + math.max(0, entity.petShield.amount or 0) end
    if entity.iceShield then amount = amount + math.max(0, entity.iceShield.amount or 0) end
    for _, shield in ipairs(entity.gemShields or {}) do
        if round <= (shield.expiresAfterRound or -1) then
            amount = amount + math.max(0, shield.amount or 0)
        end
    end
    return amount
end

--- manager：entities[实体] = 该实体的特效状态；seq 用于分配唯一 widget id。
function M.New(ui, scene)
    return { ui = ui, scene = scene, entities = {}, seq = 0 }
end

-- 护盾与回春共用的位置基准；保留用户确认的下移目标 40%。
function M.Bounds(bodyCx, feetY, bodyHeight, hpBarTop, scaleOverride)
    local height = (bodyHeight or 300) * 1.08
    local width = height * 317 / 282
    local left, top = bodyCx - width / 2, feetY + 18 - height
    if hpBarTop then top = top + math.max(0, hpBarTop + 26 + 8 - top) * 0.4 end
    local scale = scaleOverride or M.displayScale
    return {x=left-width*(scale-1)/2,y=top-height*(scale-1)/2,w=width*scale,h=height*scale}
end

--- 销毁实体特效：fn(entity) 返回 true 的实体被移除。战斗/场景重建时全清（fn 恒 true）。
--- 换波时只清怪物（保留主角），避免主角护盾闪断一帧。
function M.RemoveWhere(state, fn)
    if not state then return end
    local keep = {}
    for entity, e in pairs(state.entities) do
        if fn(entity) then
            if e.widget then
                e.widget:SetVisible(false)
                e.widget:Stop()
                e.widget:Destroy()
            end
        else
            keep[entity] = e
        end
    end
    state.entities = keep
end

--- 隐藏指定实体（entity=nil 表示全部）的特效 widget。
local function hide(state, entity)
    for ent, e in pairs(state.entities) do
        if not entity or ent == entity then
            if e.visible and e.widget then
                e.widget:SetVisible(false)
                e.widget:Stop()
            end
            e.visible = false
        end
    end
end

--- 更新单个实体的护盾特效；hpBarTop 仅主角传入（血条下缘联动），怪物传 nil。
function M.Update(state, entity, round, bodyCx, feetY, bodyHeight, speed, hpBarTop)
    if not state then return end
    if not entity then hide(state, nil) return end   -- 战斗不存在：全部隐藏
    -- 实体完全没有护盾数据（当前怪物均为如此）：跳过无效计算。
    -- 注意用 ==nil 而非假值判断：shield=0（玩家破盾后）仍需走下面的隐藏流程。
    if entity.shield == nil and entity.gemShields == nil and entity.petShield == nil and entity.iceShield == nil then return end
    if not bodyCx or not feetY then hide(state, entity) return end
    local e = state.entities[entity]
    if not e then
        state.seq = state.seq + 1
        e = { visible = false, amount = 0, id = "shield_effect_" .. state.seq }
        state.entities[entity] = e
    end
    e.amount = M.Amount(entity, round)
    local visible = e.amount > 0 and (entity.hp or 0) > 0
    if not visible then
        if e.visible then
            e.widget:SetVisible(false)
            e.widget:Stop()
        end
        e.visible = false
        return
    end
    if not e.widget then
        e.widget = state.ui.Sprite {
            id = e.id, src = "image/skill/shield/skill_61_c.sprite.json",
            defaultAnimation = "effect", loop = true, position = "absolute",
            width = 317, height = 282, objectFit = "contain", opacity = 0.65,
            flipY = false, -- 新素材保留图集原始朝向；不继承旧光罩的专用翻转。
            zIndex = 1, pointerEvents = "none",
        }
        state.scene:AddChild(e.widget)
    end
    -- 使用身体尺寸而非包含武器的 Spine 大包围盒，避免光罩铺满战斗区。
    local bounds = M.Bounds(bodyCx, feetY, bodyHeight, hpBarTop)
    local left, top, width, height = bounds.x, bounds.y, bounds.w, bounds.h
    local widget = e.widget
    if e.left ~= left or e.top ~= top or e.height ~= height then
        widget:SetStyle({left = left, top = top, width = width, height = height})
        e.left, e.top, e.height = left, top, height
    end
    speed = speed or 1
    if e.speed ~= speed then widget:SetSpeed(speed); e.speed = speed end
    if not e.visible then
        widget:SetVisible(true)
        widget:Play("effect", {restart = true, loop = true})
    end
    e.visible = true
end

return M
