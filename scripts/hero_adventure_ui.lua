-- 历练七项菜单。入口状态由宿主提供，底板和图标均按 720 宽定位。
local UI=require("urhox-libs/UI")
local skin=require("hero_adventure_skin")
local D=require("hero_dialog")
local tile=require("hero_icon")
local entries={
    {"arena","封神擂台",{255,202,145,255}},
    {"pasture","灵兽牧场",{204,228,168,255},"image/hero_camp/pet_unlocked.png"},
    {"leader","讨伐妖王",{255,187,139,255},"image/monster_atlas_spine/icon/010.png"},
    {"cross","九霄会武",{181,226,237,255},"image/monster_atlas_spine/icon/024.png"},
    {"rift","器灵秘境",{255,207,136,255},"image/hero_camp/power_unlocked.png"},
    {"invasion","天魔入侵",{217,198,238,255},"image/monster_atlas_spine/icon/038.png"},
    {"abyss","归墟深渊",{166,209,211,255},"image/monster_atlas_spine/icon/031.png"},
}
local function lock(parent)
    local crop=D.put(parent,UI.Panel{overflow="hidden",pointerEvents="none"},84,71,40,40)
    D.put(crop,UI.Panel{backgroundImage="image/ui_atlases/hero_skills.png",
        backgroundFit="fill",pointerEvents="none"},80,0,320,320)
end

return function(host,bottom,options)
    local height=#entries*107+13
    local panel=D.put(host,UI.Panel{id="adventure_panel",onClick=function()end},
        566,bottom/1.5-31-height/2,282,height)
    skin.panel(panel,504-425,options.renderSlices)
    for i,entry in ipairs(entries) do
        local id,name,tint,path=table.unpack(entry)
        local state=options.rows[id]
        local row=D.put(panel,UI.Panel{id="adventure_"..id,onClick=function()
            options.onSelect(id,name)
        end},141,60+(i-1)*107,262,100)
        skin.activity(row,tint,options.renderSlices)
        if path then
            D.put(row,UI.Panel{backgroundImage=path,backgroundFit="contain",pointerEvents="none"},
                54,50,(id=="pasture" or id=="rift") and 88 or 80,80)
        else
            D.put(row,tile("home",9,120),54,50,80,80)
        end
        D.put(row,D.label(name,33,{70,38,20,255}),180,33,152,44)
        local color=state.locked and {88,55,33,255} or state.empty and {180,54,35,255} or {36,128,77,255}
        D.put(row,D.label(state.label,22,color),180,72,151,34)
        if state.red then
            D.put(row,UI.Panel{backgroundImage=require("gamedata").cfg.assets.ui_red_dot,
                backgroundFit="contain",pointerEvents="none"},244,15,21,21)
        end
        if state.locked then
            D.rect(row,131,50,262,100,{44,38,32,94},nil,27)
            lock(row)
        end
        options.feedback(row)
    end
end
