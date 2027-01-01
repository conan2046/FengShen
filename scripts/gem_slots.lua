-- 宝石孔规则。宝石实体和技能槽分别持久化，技能更换不会改变宝石。
local M = {}
local DEFAULT_SETTINGS = {secondSocketLayer = 10, thirdSocketLayer = 50, fourthSocketLayer = 50}

function M.socketCount(bestLayer, settings)
    settings = settings or DEFAULT_SETTINGS
    if bestLayer >= settings.fourthSocketLayer then return 4 end
    if bestLayer >= settings.thirdSocketLayer then return 3 end
    if bestLayer >= settings.secondSocketLayer then return 2 end
    return 1
end

function M.gemId(entry)
    if type(entry) == "table" then return entry.gemId end
    return entry
end

-- definitions 以 gemId 为键；同类型不同品质也视为同一类型。
function M.canInsert(slotUnlocked, bestLayer, sockets, gemId, definitions, settings,mode)
    if not slotUnlocked then return false, "技能槽尚未解锁" end
    local gem = definitions[gemId]
    if not gem or not gem.kind then return false, "宝石数据无效" end
    local count = 0
    for _, entry in pairs(sockets or {}) do
        local existingId = M.gemId(entry)
        if existingId and existingId ~= "" then
            local existing = definitions[existingId]
            if not existing or not existing.kind then return false, "已镶嵌宝石数据无效" end
            if existing.kind == gem.kind then return false, "同一技能槽不能镶嵌相同类型的宝石" end
            count = count + 1
        end
    end
    local openCount = M.socketCount(bestLayer, settings)
    if count >= openCount then
        settings = settings or DEFAULT_SETTINGS
        local progress=require("hero_campaign").label
        if openCount == 1 then return false, "当前宝石孔已满，"..progress(settings.secondSocketLayer,mode).." 解锁第2孔" end
        if openCount == 2 then
            local holes = settings.thirdSocketLayer == settings.fourthSocketLayer and "第3、4孔" or "第3孔"
            return false, "当前宝石孔已满，"..progress(settings.thirdSocketLayer,mode).." 解锁"..holes
        end
        if openCount == 3 then return false, "当前宝石孔已满，"..progress(settings.fourthSocketLayer,mode).." 解锁第4孔" end
        return false, "当前宝石孔已满"
    end
    return true
end

return M
