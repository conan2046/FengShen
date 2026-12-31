-- 封神只用后台单人匹配。项目模板在首屏构建前注册，切屏时同样生效。
-- 只隐藏本屏容器，保留宿主的断线重连、错误和系统通知。
local function hideLobbyScreen()
    local screen = LobbyState.screen
    LobbyUI[screen].background.visible = false
    print("[lobby_ui] hidden " .. screen)
end

for _, name in ipairs({ "main", "quick_match_waiting", "room_list", "room_waiting", "connecting" }) do
    Lobby.DefineScreen(name, { enter = hideLobbyScreen })
end
