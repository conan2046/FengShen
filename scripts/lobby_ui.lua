-- 封神只用后台单人匹配。项目模板在首屏构建前注册，切屏时同样生效。
-- 大厅模板只传 message；只消化 SystemNotification 中的临时连接提示。
local quiet={
    ["与服务器断开连接，正在检查..."]=true,
    ["正在重新连接..."]=true,
    ["连接失败，正在重试..."]=true,
    ["无法发起与游戏服务器的连接。"]=true,
    ["加入中途局失败，请重试"]=true,
}
Lobby.DefineDialog("error",function(ctx)
    if not quiet[ctx.message] then return false end
    if ctx.close then ctx.close() end
    return true
end)

local function hideLobbyScreen()
    local screen = LobbyState.screen
    LobbyUI[screen].background.visible = false
    print("[lobby_ui] hidden " .. screen)
end

for _, name in ipairs({ "main", "quick_match_waiting", "room_list", "room_waiting", "connecting" }) do
    Lobby.DefineScreen(name, { enter = hideLobbyScreen })
end
