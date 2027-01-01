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
local sfxBase_ = {}
local battleVisible_ = false
local battleSources_ = {}
local battleSounds = {attack_basic=true, player_hit=true, skill_cast=true}
local musicBase_ = 0
local adMuted_ = false

-- 补充音频配置由数据表生成；常规音效表的同名配置优先。
local EXTRA_AUDIO = require("system_config_data").extraAudio

-- 0 使用旧开关静音，保留上次非零音量，旧设置页重新打开时恢复。
function M.Volume(kind)
    local s=GD.main and GD.main.audioSettings or {}
    return s[kind.."Enabled"]==false and 0 or (s[kind.."Volume"] or 100)
end

function M.PreviewVolume(kind,n)
    if kind=="music" then
        if bgmSource_ then bgmSource_:SetGain(musicBase_*n/100) end
    else
        for src,base in pairs(sfxBase_) do src:SetGain(base*n/100) end
    end
end

local function audioConfig(code)
    if adMuted_ then return nil end
    local cfg = (GD.cfg.audio and GD.cfg.audio[code]) or EXTRA_AUDIO[code]
    if not cfg then
        print("[audio] 未配置音频键: " .. tostring(code))
        return nil
    end
    if code == "wheel_tick" then return nil end
    local settings = GD.main and GD.main.audioSettings
    if settings then
        if cfg.mixer == "music" and settings.musicEnabled == false then return nil end
        if cfg.mixer == "sfx" and settings.sfxEnabled == false then return nil end
    end
    if cfg.enabled == false then return nil end
    return cfg
end

-- 边玩边下的 Sound 首次请求可能是静音占位，提前触发下载和热替换。
local function warmSfx()
    for code, cfg in pairs(GD.cfg.audio) do
        if (battleSounds[code] or code == "ui_click") and audioConfig(code) then
            cache:GetResource("Sound", cfg.path)
        end
    end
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
    warmSfx()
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
        musicBase_=cfg.volume
        bgmSource_:Play(snd, 0, musicBase_*M.Volume("music")/100)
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

function M.SetVolume(kind,n)
    assert(kind=="music" or kind=="sfx")
    n=math.max(0,math.min(100,math.floor(n+.5)))
    local s=GD.main.audioSettings
    local key,flag=kind.."Volume",kind.."Enabled"
    local old,enabled,stamp,configured=s[key],s[flag],GD.main.saveUpdatedAt,s.volumeConfigured
    s.volumeConfigured=true
    s[flag]=n>0
    if n>0 then s[key]=n end
    if not GD.SaveSettingsNow() then
        s[key],s[flag],GD.main.saveUpdatedAt=old,enabled,stamp
        s.volumeConfigured=configured
        M.PreviewVolume(kind,M.Volume(kind))
        return false
    end
    if kind=="sfx" and n>0 and not enabled then warmSfx() end
    if kind=="music" and n==0 then M.StopBgm()
    elseif kind=="music" and not enabled and bgm_ then M.PlayBgm(bgm_)
    else M.PreviewVolume(kind,n) end
    return true
end

function M.SetMusicEnabled(enabled)
    return M.SetVolume("music",enabled and (GD.main.audioSettings.musicVolume or 100) or 0)
end

function M.SetSfxEnabled(enabled)
    return M.SetVolume("sfx",enabled and (GD.main.audioSettings.sfxVolume or 100) or 0)
end

-- 战斗仍会在后台推进。离开征战只停当前仍归战斗占用的通道。
function M.SetBattleVisible(visible)
    if battleVisible_ == visible then return end
    battleVisible_ = visible
    if not visible then
        for src in pairs(battleSources_) do
            src:Stop()
            battleSources_[src] = nil
        end
    end
end

--- 播放一次性音效（轮转通道，重叠播放互不打断）
function M.PlaySfx(code, gain)
    if not sfxScene_ then return end
    local battleSound = battleSounds[code]
    if battleSound and not battleVisible_ then return end
    local cfg = audioConfig(code)
    if not cfg then return end
    assert(cfg.mixer == "sfx", code .. " 必须配置为 sfx 混音组")
    local ok, snd = pcall(function() return cache:GetResource("Sound", cfg.path) end)
    if not ok or not snd then print("[audio] 音效加载失败: " .. cfg.path) return end
    sfxIdx_ = sfxIdx_ % #sfxSources_ + 1
    local src = sfxSources_[sfxIdx_]
    battleSources_[src] = battleSound
    sfxBase_[src]=gain or cfg.volume
    local volume = sfxBase_[src]*M.Volume("sfx")/100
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
