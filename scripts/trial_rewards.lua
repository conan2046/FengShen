-- 极限试炼不再累计或结算转盘。保留旧接口，避免旧调用方触发重试。
return {
    Earn=function() return false end,
    Settle=function() return true,0 end,
    Retry=function() return 0 end,
    Reset=function() end,
}
