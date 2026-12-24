-- 转盘停用。保留旧接口，调用时不加载素材、不扣次数、不发放奖励。
local function disabled() return false end
return {
    Config=function() return nil end,
    Claim=disabled, ClaimGM=disabled, Open=disabled, Close=function() end,
}
