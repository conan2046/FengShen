-- 仅 Maker 桌面窗口使用。正式存档、自动验收与试跑各自独立。
local M={page="skill"}

function M.interactive(localPreview)
    if not localPreview then return false end
    local ok,args=pcall(GetArguments)
    if not ok or type(args)~="table" then return false end
    for _,arg in ipairs(args) do
        local key=tostring(arg):lower()
        if key:match("^%-+validate") or key:match("^%-+surfaceless") or key:match("^%-+screenshot") then
            return false
        end
    end
    return true
end

function M.seed(gd)
    assert(gd.previewProfile,"仅允许初始化独立测试档")
    local main=gd.main
    assert(not main.heroResources and not main.localSaveExists,"测试档已有进度")
    local save=require("hero_resource_save")
    local cfg=require("hero_rune_config")
    local skills=require("hero_skill_config")
    local st=save.read({heroResources=require("hero_gear_battle").fresh(skills.job,"fengshen-preview-v1")})
    st.actor.title,st.actor.level,st.actor.experience=10,103,0
    st.gear.cleared,st.gear.taskIndex=29,137
    st.items[tostring(cfg.pool.single[1])]=300
    st.items[tostring(cfg.pool.coin[1])]=30000
    local x={
        active={["1"]=1010,["2"]=1050,["3"]=1080,["4"]=1090,["5"]=1130},
        passive={["1"]=1000,["2"]=1002,["3"]=1007,["4"]=1003},
        chosen={},points={},runes={},artifact=50,seenActive=103,seenPassive=103,
        resonance={copies={["1011"]=6},claimed={["1"]=1}},
    }
    for _,s in ipairs(skills.active) do
        x.chosen[tostring(s.id)]=s.variants[1]
        for _,id in ipairs(s.variants) do
            x.runes[tostring(id)]={lv=3,q=4,asc=0}
            st.items[tostring(cfg.tiers[id*10+4].card)]=12
            st.items[tostring(id)]=300
        end
    end
    st.skills,st.sequence.skills=x,1
    main.heroResources=save.stage({},st).heroResources
    main.newPlayerGuideDone=true
    main.curLayer,main.bestLayer=st.gear.cleared+1,st.gear.cleared+1
    -- LoadSaves 已用初始层构造过会话，必须与新进度一同更新。
    gd.session.run=gd.BuildMainRun()
end
return M
