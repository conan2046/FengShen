-- 本地技能特效专用入口：内存测试角色、不登录、不读取或写入玩家存档。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Demo={}

function HandleSkillEffectDemoUpdate(_,eventData)
    Demo.game.Update(eventData:GetFloat("TimeStep"))
end

function Start()
    UI.Init({scale=UI.Scale.DESIGN_RESOLUTION(1080,1920),fonts={
        {family="sans",weights={normal="Fonts/NotoSansSC-Black.ttf",bold="Fonts/NotoSansSC-Black.ttf"}}}})
    GD.LoadAll()
    -- 使用现有新档初始化，但明确屏蔽存档发现；不接触玩家的实际文件。
    local originalFs=fileSystem
    fileSystem={FileExists=function()return false end}
    local ok,err=pcall(GD.LoadSaves,false)
    fileSystem=originalFs
    assert(ok,err)
    GD.SaveNow=function()return true end
    GD.SaveSettingsNow=function()return true end
    GD.SaveTrial=function()return true end
    GD.main.newPlayerGuideDone=true
    GD.main.bestLayer=100
    GD.main.petGuideState="done"
    GD.main.skillEvolution.guideDone=true
    GD.main.audioSettings.musicEnabled=false
    GD.main.audioSettings.sfxEnabled=true
    local audio=require("audio")
    audio.Init()
    local hitSound=GD.cfg.audio and GD.cfg.audio.attack_basic
    if hitSound then pcall(function()cache:GetResource("Sound",hitSound.path)end) end
    GD.session.mode="main"
    GD.session.run=GD.BuildMainRun()
    GD.session.run.equip={}
    local cloud=require("cloudsave")
    cloud.Push=function()end
    cloud.Pull=function()end
    cloud.IsLocalPreview=function()return true end
    cloud.IsGM=function()return false end
    Demo.game=require("gameui")
    local root=UI.Panel{width="100%",height="100%",backgroundColor={16,26,36,255}}
    UI.SetRoot(root)
    Demo.battle=Demo.game.Build(root)
    Demo.battle:setup()
    Demo.battle:startNextWave()
    Demo.effects=Demo.game.ShowSkillEffectDemo()
    SubscribeToEvent("Update","HandleSkillEffectDemoUpdate")
    print("[SKILL_VFX_DEMO] ready: 10 buttons / meteor size 3x storm 2x other attacks 1.5x / attack speed 1.5x / heal 1.2x shield 1x / impact feedback + sound / memory only")
end

function Stop()
    if Demo.game then Demo.game.SkillEffects.Clear(Demo.effects) end
    UI.Shutdown()
end

return Demo
