-- ============================================================================
-- audio.lua  游戏音频：背景音乐循环 + 音效播放（多通道轮转池防互相打断）
-- ============================================================================
local GD = require("gamedata")
local M = {}

-- 音效变速倍率（战斗加速时由 gameui 同步；BGM 不受影响）
M.sfxRate = 1.0

local bgm_ = nil
local bgmSource_ = nil
local sfxScene_ = nil
local sfxSources_ = {}
local sfxIdx_ = 0
local adMuted_ = false
local wheelActive_ = false

-- 补充音频配置由数据表生成；常规音效表的同名配置优先。
local EXTRA_AUDIO = require("system_config_data").extraAudio

local function audioConfig(code)
    if adMuted_ then return nil end
    local cfg = (GD.cfg.audio and GD.cfg.audio[code]) or EXTRA_AUDIO[code]
    if not cfg then
        print("[audio] 未配置音频键: " .. tostring(code))
        return nil
    end
    if wheelActive_ and code ~= "wheel_tick" then return nil end
    local settings = GD.main and GD.main.audioSettings
    if settings then
        if cfg.mixer == "music" and settings.musicEnabled == false then return nil end
        if cfg.mixer == "sfx" and settings.sfxEnabled == false then return nil end
    end
    if cfg.enabled == false then return nil end
    return cfg
end

--- 初始化（Start 时调用一次）：建独立音频场景 + 常驻 BGM 循环
function M.Init()
    if sfxScene_ then return end
    sfxScene_ = Scene()
    -- 关键：独立场景不在引擎活动场景列表中，必须每帧手动 Update，
    -- 否则其 SoundSource 不会推进播放 → 全部无声（含 BGM）
    sfxScene_:CreateComponent("SoundListener")
    local root = sfxScene_:CreateChild("SoundRoot")
    local sfxChannels = assert(tonumber(GD.cfg.global.audioSfxChannels), "缺少 Config.audioSfxChannels")
    for i = 1, sfxChannels do
        local src = root:CreateComponent("SoundSource")
        pcall(function() src:SetSoundType(SOUND_EFFECT) end)
        sfxSources_[i] = src
    end
    bgmSource_ = root:CreateComponent("SoundSource")
    pcall(function() bgmSource_:SetSoundType(SOUND_MUSIC) end)
    -- Scene 只有 Update 方法（无 PostUpdate，调用会报 nil）；每帧 Update 即可推进 SoundSource 播放
    SubscribeToEvent("Update", function(_, eventData)
        sfxScene_:Update(eventData:GetFloat("TimeStep"))
    end)
    -- 预加载拨片声，避免第一次拨动时才开始下载资源。
    pcall(function() cache:GetResource("Sound", EXTRA_AUDIO.wheel_tick.path) end)
    M.PlayBgm("bgm_main")
    print("[audio] Init 完成，BGM 通道就绪")
end

--- 播放/重启 BGM（looped，低音量）
function M.PlayBgm(code)
    if not bgmSource_ then return end
    bgm_ = code
    local cfg = audioConfig(code)
    if not cfg then return end
    assert(cfg.mixer == "music", code .. " 必须配置为 music 混音组")
    local ok, snd = pcall(function() return cache:GetResource("Sound", cfg.path) end)
    if not ok or not snd then print("[audio] BGM 加载失败: " .. cfg.path) return end
    pcall(function()
        snd:SetLooped(cfg.loop == true)
        bgmSource_:Stop()
        bgmSource_:Play(snd, 0, cfg.volume)   -- frequency=0 → 用素材采样率
    end)
end

--- 首次用户交互解锁 Web 自动播放策略：重推 BGM（仅一次）
function M.UnlockBgm()
    if bgmUnlocked_ then return end
    bgmUnlocked_ = true
    if bgm_ then M.PlayBgm(bgm_) end
end

--- 停止 BGM
function M.StopBgm()
    if bgmSource_ then pcall(function() bgmSource_:Stop() end) end
end

--- 转盘独占音频；只改变临时播放状态，不修改玩家的音乐/音效设置。
function M.SetWheelActive(active)
    active = active == true
    if wheelActive_ == active then return end
    wheelActive_ = active
    for _, source in ipairs(sfxSources_) do pcall(function() source:Stop() end) end
    if active then
        M.StopBgm()
    elseif bgm_ then
        M.PlayBgm(bgm_)
    end
end

--- 广告临时静音，不修改玩家保存的音乐/音效开关。
function M.SetAdMuted(muted)
    muted = muted == true
    if adMuted_ == muted then return end
    adMuted_ = muted
    if muted then
        M.StopBgm()
        for _, source in ipairs(sfxSources_) do pcall(function() source:Stop() end) end
    elseif bgm_ then
        M.PlayBgm(bgm_) -- 按当前音乐设置决定是否恢复；音效由后续事件正常播放。
    end
end

function M.SetMusicEnabled(enabled)
    GD.main.audioSettings.musicEnabled = enabled == true
    if enabled then
        if bgm_ then M.PlayBgm(bgm_) end
    else
        M.StopBgm()
    end
    GD.SaveSettingsNow()
end

function M.SetSfxEnabled(enabled)
    GD.main.audioSettings.sfxEnabled = enabled == true
    GD.SaveSettingsNow()
end

--- 播放一次性音效（轮转通道，重叠播放互不打断）
function M.PlaySfx(code, gain)
    if not sfxScene_ then return end
    local cfg = audioConfig(code)
    if not cfg then return end
    assert(cfg.mixer == "sfx", code .. " 必须配置为 sfx 混音组")
    local ok, snd = pcall(function() return cache:GetResource("Sound", cfg.path) end)
    if not ok or not snd then print("[audio] 音效加载失败: " .. cfg.path) return end
    sfxIdx_ = sfxIdx_ % #sfxSources_ + 1
    local src = sfxSources_[sfxIdx_]
    local volume = gain or cfg.volume
    pcall(function() snd:SetLooped(cfg.loop == true) end)
    -- sfxRate ≠ 1 时按素材采样率 × 倍率变速播放（加速时音效同步变调）
    local rate = cfg.fixedRate and 1.0 or M.sfxRate
    if rate ~= 1.0 then
        local base = snd:GetFrequency()
        pcall(function() src:Play(snd, base * rate, volume) end)
    else
        pcall(function() src:Play(snd, 0, volume) end)
    end
end

return M
