-- ============================================================================
-- cloudsave.lua  玩家存档云端推送
-- ============================================================================
local GD = require("gamedata")

local M = {}
local CLOUD_SAVE_KEY = "killtogrow_player_save_v1"
local LOCAL_RESUME_SECONDS = 5
local FIRST_SYNC_SECONDS = 16 -- 首次登录给 SDK 的 15 秒超时留出回调时间。
local active = false
local queued = nil
local identityInitialized = false
local isGM = false
local syncBlocked = false
local combatSync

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
    local function valid(value)
        return (tonumber(value) or 0) > 0
    end
    local getUserId = rawget(_G, "GetUserId")
    if type(getUserId) == "function" then
        local ok, value = pcall(getUserId)
        if ok and valid(value) then return value end
    end
    if clientCloud then
        local ok, value = pcall(function() return clientCloud.userId end)
        if ok and valid(value) then return value end
    end
    return nil
end

function M.InitializeUser()
    isGM = isLocalPreview()
    identityInitialized = true
    if isGM and isLocalPreview() then print("[cloudsave] 本地预览已启用 GM") end
    return readCurrentUserId(), isGM
end

function M.GetUserId()
    -- 登录可能晚于游戏初始化。只缓存预览权限，身份以当前登录为准。
    if not identityInitialized then return (M.InitializeUser()) end
    return readCurrentUserId()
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

local function push(reason,callback,saved)
    if syncBlocked then
        if callback then pcall(callback,false,"云存档尚未确认，请重新进入游戏") end
        return false
    end
    if GD.previewProfile then
        if callback then pcall(callback,false,"本地测试档不上传云端") end
        return false
    end
    if not saved and not GD.SaveNow() then
        print('[cloudsave] 本地保存失败，取消云存档推送')
        if callback then pcall(callback, false, '本地存档保存失败') end
        return false
    end
    combatSync=nil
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

function M.Push(reason,callback)
    return push(reason,callback,false)
end

function M.RequestCombatSync()
    if GD.previewProfile or syncBlocked then return end
    if GetPlatform and GetPlatform()=="Web" then combatSync=GD.main
    else M.Push("auto") end
end

function M.FinishFrame(dt,phase,work,reserved)
    if combatSync~=GD.main then combatSync=nil end
    local due,saved=GD.StepCombatSave(dt,phase,work,combatSync~=nil,reserved)
    if due then push("auto",nil,saved) end
end

-- 切后台与退出回调已同步保存成功，使用刚落盘的状态，避免再次写盘。
function M.FlushSavedCombat()
    if combatSync and combatSync==GD.main then return push("auto",nil,true) end
end

function M.Reconcile(callback)
    combatSync=nil
    syncBlocked=false
    if GD.previewProfile then
        if callback then callback("preview") end
        return
    end
    local finished = false
    local function complete(source,syncAfterStart)
        if finished then return end
        finished = true
        if callback then
            local ok,reason=pcall(callback,source,syncAfterStart)
            if not ok then print("[cloudsave] 启动回调失败",tostring(reason)) end
        end
    end
    local function uploadLocal()
        -- 先备份并成功写入新主线，再同步。不能抢先将旧的资源段推回云端。
        complete("local",GD.main.localSaveExists or (GD.main.saveUpdatedAt or 0)>0)
    end
    local function hasLocalHero()
        local h=GD.main.heroResources
        return type(h)=="table" and type(h.gear)=="table"
    end
    local function unverified()
        if finished then return end
        syncBlocked=true
        -- 未取得可信云档时，不把缺少主档的设备当作新玩家，也不上传覆盖。
        complete(hasLocalHero() and "local" or "unverified")
    end

    if not clientCloud then
        print("[cloudsave] 云服务不可用，继续使用本地存档")
        complete("offline")
        return
    end

    local called, err = pcall(function()
        clientCloud:Get(CLOUD_SAVE_KEY, {
            ok = function(values)
                if finished then return end
                local cloudSnapshot = values and values[CLOUD_SAVE_KEY]
                if cloudSnapshot==nil then
                    uploadLocal()
                    return
                end
                if type(cloudSnapshot)~="table" then unverified();return end
                local cloudAt = tonumber(cloudSnapshot.savedAt) or 0
                if cloudSnapshot.schemaVersion ~= 1 or cloudAt <= 0
                    or type(cloudSnapshot.main)~="table" or type(cloudSnapshot.settings)~="table"
                    or type(cloudSnapshot.trial)~="table" then
                    print("[cloudsave] 云存档格式或时间戳无效，保留本地存档")
                    unverified()
                    return
                end

                local localAt = tonumber(GD.main.saveUpdatedAt) or 0
                local remoteSection=cloudSnapshot.main.heroResources
                if remoteSection~=nil and type(remoteSection)~="table" then unverified();return end
                local remoteNew=remoteSection and remoteSection.gear~=nil or false
                local localNew=GD.main.heroResources and GD.main.heroResources.gear~=nil or false
                -- 换设备时，时间较新的旧缓存不能压过已经重开的主线。
                if (remoteNew and not localNew) or (remoteNew==localNew and cloudAt > localAt) then
                    local ok, reason = GD.ApplyCloudSaveSnapshot(cloudSnapshot)
                    if ok then
                        print(string.format("[cloudsave] 已恢复较新的云存档，时间=%d", cloudAt))
                        local section=GD.main.heroResources
                        complete("cloud",not (section and section.gear))
                    else
                        print("[cloudsave] 恢复云存档失败: " .. tostring(reason))
                        unverified()
                    end
                else
                    -- 同代同时间以本地为准，云端旧版也由本机新版替换。
                    uploadLocal()
                end
            end,
            error = function(code, reason)
                if finished then return end
                print(string.format("[cloudsave] 登录存档检查失败 (%s): %s；暂停云端写入",
                    tostring(code), tostring(reason)))
                unverified()
            end,
            timeout = function()
                if finished then return end
                print("[cloudsave] 登录存档检查超时，暂停云端写入")
                unverified()
            end,
        })
    end)
    if not called then
        print("[cloudsave] 登录存档检查异常: " .. tostring(err))
        unverified()
    end
    -- 只由本次加载页驱动。超时后迟到的成功回调也不能替换已开局的角色。
    if not finished then
        local limit=hasLocalHero() and LOCAL_RESUME_SECONDS or FIRST_SYNC_SECONDS
        return function(elapsed)
            if finished or elapsed<limit then return end
            print("[cloudsave] 登录存档检查未响应，暂停云端写入",limit)
            unverified()
        end
    end
end

function M.IsGM()
    return identityInitialized and isGM
end

function M.CanSyncMail()
    return identityInitialized and not syncBlocked and not GD.previewProfile and clientCloud~=nil
end

function M.IsLocalPreview()
    return identityInitialized and isLocalPreview()
end

return M
