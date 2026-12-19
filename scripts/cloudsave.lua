-- ============================================================================
-- cloudsave.lua  玩家存档云端推送
-- ============================================================================
local GD = require("gamedata")

local M = {}
local CLOUD_SAVE_KEY = "killtogrow_player_save_v1"
local active = false
local queued = nil
local identityInitialized = false
local currentUserId = nil
local isGM = false

-- 仅 Maker 本地窗口的桌面平台 + -skip_login 启用 GM。
local function isLocalPreview()
    if type(GetPlatform) ~= "function" or type(GetArguments) ~= "function" then return false end
    local okPlatform, platform = pcall(GetPlatform)
    if not okPlatform or (platform ~= "Windows" and platform ~= "Linux" and platform ~= "Mac") then return false end
    local okArgs, args = pcall(GetArguments)
    if not okArgs or type(args) ~= "table" then return false end
    for _, argument in ipairs(args) do
        if argument == "-skip_login" then return true end
    end
    return false
end

local function readCurrentUserId()
    local getUserId = rawget(_G, "GetUserId")
    if type(getUserId) == "function" then
        local ok, value = pcall(getUserId)
        if ok and value ~= nil then return value end
    end
    if clientCloud then
        local ok, value = pcall(function() return clientCloud.userId end)
        if ok then return value end
    end
    return nil
end

function M.InitializeUser()
    currentUserId = readCurrentUserId()
    isGM = isLocalPreview()
    identityInitialized = true
    if isGM and isLocalPreview() then print("[cloudsave] 本地预览已启用 GM") end
    return currentUserId, isGM
end

function M.GetUserId()
    if not identityInitialized then M.InitializeUser() end
    return currentUserId
end

local function notifyCallbacks(request, ok, message)
    for _, callback in ipairs(request.callbacks or {}) do
        pcall(callback, ok, message)
    end
end

-- 云存档走 移动端平台 SDK，引擎没有暴露字节数接口，这里按序列化后的载荷长度
-- 估算上行流量。只算上行：下行响应体和协议开销量不到，所以这是个下界。
-- 要拿到真值需要引擎侧提供云变量传输统计，当前版本没有这个 API。
local function accountUploadBytes(snapshot)
    local ok, encoded = pcall(cjson.encode, snapshot)
    if ok and type(encoded) == "string" then
        GD.AddTrafficBytes(#encoded)
    else
        print("[cloudsave] 存档序列化失败，本次云存档流量未计入统计")
    end
end

local submit
submit = function(request)
    if not clientCloud then
        notifyCallbacks(request, false, "云存档服务当前不可用")
        active = false
        return
    end

    active = true
    local finished = false
    local function finish(ok, message)
        if finished then return end
        finished = true
        if not ok then
            print("[cloudsave] 推送失败: " .. tostring(message or "未知错误"))
        elseif request.reason == "manual" then
            print("[cloudsave] 手动云存档推送成功")
        end
        notifyCallbacks(request, ok, message)
        active = false
        if queued then
            local nextRequest = queued
            queued = nil
            submit(nextRequest)
        end
    end

    -- 计在真正发包这一步，被合并掉的旧请求不应计入（它从未离开本机）。
    accountUploadBytes(request.snapshot)
    local called, err = pcall(function()
        clientCloud:Set(CLOUD_SAVE_KEY, request.snapshot, {
            ok = function() finish(true) end,
            error = function(code, reason)
                finish(false, string.format("%s (%s)", tostring(reason), tostring(code)))
            end,
            timeout = function() finish(false, "云存档请求超时") end,
        })
    end)
    if not called then finish(false, err) end
end

function M.Push(reason, callback)
    if GD.previewProfile then
        if callback then pcall(callback,false,"本地测试档不上传云端") end
        return false
    end
    if not GD.SaveNow() then
        print('[cloudsave] 本地保存失败，取消云存档推送')
        if callback then pcall(callback, false, '本地存档保存失败') end
        return false
    end
    local request = {
        reason = reason == "manual" and "manual" or "auto",
        snapshot = GD.BuildCloudSaveSnapshot(),
        callbacks = callback and { callback } or {},
    }
    if active then
        if queued then
            for _, oldCallback in ipairs(queued.callbacks) do
                request.callbacks[#request.callbacks + 1] = oldCallback
            end
        end
        queued = request -- 合并进行中的推送，只保留最新完整快照。
        return true
    end
    submit(request)
    return true
end

function M.Reconcile(callback)
    if GD.previewProfile then
        if callback then callback("preview") end
        return
    end
    local finished = false
    local function complete(source)
        if finished then return end
        finished = true
        if callback then pcall(callback, source) end
    end
    local function uploadLocal()
        if GD.main.localSaveExists or (GD.main.saveUpdatedAt or 0) > 0 then
            if (GD.main.saveUpdatedAt or 0) <= 0 then GD.SaveNow() end
            M.Push("auto")
        end
        complete("local")
    end

    if not clientCloud then
        print("[cloudsave] 云服务不可用，继续使用本地存档")
        complete("local")
        return
    end

    local called, err = pcall(function()
        clientCloud:Get(CLOUD_SAVE_KEY, {
            ok = function(values)
                local cloudSnapshot = values and values[CLOUD_SAVE_KEY]
                if type(cloudSnapshot) ~= "table" then
                    uploadLocal()
                    return
                end
                local cloudAt = tonumber(cloudSnapshot.savedAt) or 0
                if cloudSnapshot.schemaVersion ~= 1 or cloudAt <= 0 then
                    print("[cloudsave] 云存档格式或时间戳无效，保留本地存档")
                    complete("local")
                    return
                end

                local localAt = tonumber(GD.main.saveUpdatedAt) or 0
                if cloudAt > localAt then
                    local ok, reason = GD.ApplyCloudSaveSnapshot(cloudSnapshot)
                    if ok then
                        print(string.format("[cloudsave] 已恢复较新的云存档，时间=%d", cloudAt))
                        complete("cloud")
                    else
                        print("[cloudsave] 恢复云存档失败: " .. tostring(reason))
                        complete("local")
                    end
                else
                    -- 时间相同也以本地为准，再推送一次，保证云端内容与本机一致。
                    uploadLocal()
                end
            end,
            error = function(code, reason)
                print(string.format("[cloudsave] 登录存档检查失败 (%s): %s；继续使用本地存档",
                    tostring(code), tostring(reason)))
                complete("local")
            end,
            timeout = function()
                print("[cloudsave] 登录存档检查超时，继续使用本地存档")
                complete("local")
            end,
        })
    end)
    if not called then
        print("[cloudsave] 登录存档检查异常: " .. tostring(err))
        complete("local")
    end
end

function M.IsGM()
    return identityInitialized and isGM
end

function M.IsLocalPreview()
    return identityInitialized and isLocalPreview()
end

return M
