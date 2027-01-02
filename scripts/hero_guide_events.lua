-- 只读业务快照。这里的条件全为封神本地条件，原触发值保留在迁移评审。
local Routes=require("hero_guide_routes")
local M={}
local function num(n) return tonumber(n) or 0 end
local function owned(st,id) return num(st.items[tostring(id)]) end
local jade={[10]=909,[20]=924,[30]=926,[40]=928,[60]=914,[80]=930,[110]=932,[120]=919}
local function world(st)
    local g=st.gear
    local level=num(g.world)
    if g.endsAt then
        local config=require("hero_world_config")
        local left=num(g.endsAt)-require("hero_gear_battle").now()
        return false,left>0 and owned(st,config.itemId)*config.seconds*1000>=left
    end
    local rows=require("hero_gear_config").worlds
    local price=rows[level+1] and rows[level].cost
    return price and owned(st,price[1])>=price[2],false
end
function M.snapshot(st,pet,day,navigation)
    local g,a=st.gear,st.actor
    local n=num(g.taskIndex or 1)-1
    local level,title=num(a.level),num(a.title)
    local stage=num(g.cleared)+1
    local lesson=num(g.lessonId)
    local w=num(g.world)
    local skill=require("hero_skill_config")
    local tasks=require("hero_main_task")
    local auto=require("hero_auto")
    local progress=require("hero_progress")
    local flags={
        [33]=progress.activityUnlocked(st),
        [24]=progress.unlocked(st),
        [48]=require("hero_seven").visible(st),
        [101]=stage==1 and n==0 and num(g.room)==0,
        [104]=st.skills and next(st.skills.active or {})~=nil,
        [109]=n==0,
        [110]=g.pending and g.pending[1] and num(g.pending[1].id)==1,
        [115]=n>=3 and w==1,
        [123]=n>=4 and not auto.enabled(g),
        [150]=level>=skill.level,
        [160]=require("hero_pasture").unlocked(st),
        -- 阵位等级只表示可以上阵。领取第 8 关主线的首宠后再主动教上阵。
        [180]=pet and level>=require("hero_pet_roster").unlock[1] and tasks.claimed(st,1036),
        [1668]=pet and lesson==1668,
        [1669]=pet and lesson==1669 and num(g.lessonAmount)==0,
        [1670]=pet and lesson==1670 and num(g.lessonAmount)==0,
        [1671]=pet and lesson==1671 and num(g.lessonAmount)==0,
        [210]=require("hero_rune").open(st),
        [220]=require("hero_arena").unlocked(st),
        [230]=require("hero_wing").open(st),
        [250]=require("hero_rift").unlocked(st),
        [270]=tasks.claimed(st,1206) and require("hero_spirit").open(st),
        [280]=require("hero_gems").open(st),
        [300]=require("hero_relic").open(st),
        [310]=require("hero_library").unlocked(st,day),
        [348]=require("hero_yuxu").unlocked(st,day),
        [358]=require("hero_tower").unlocked(st,day),
        [369]=require("hero_duobao").open(st),
        [161]=require("hero_invasion").unlocked(st,day),
        [190]=require("hero_crusade").unlocked(st) and not g.crusade,
        [164]=pet and st.companions and next(st.companions.claimed or {})~=nil,
        [165]=level>=skill.peak,
        [166]=level>=skill.level,
        [901]=stage==1 and num(g.room)==0 and n==0,
        [903]=stage==2 and num(g.room)==0
    }
    for id,sk in pairs(Routes.newSkills) do flags[id]=level>=sk.level end
    for id,slot in pairs(Routes.passiveLessons) do
        flags[id]=level>=skill.gates[slot] and require("hero_skill").slot(st,slot)
            and not (st.skills and st.skills.passive and st.skills.passive[tostring(slot)])
    end
    for id,key in pairs(Routes.autoOptions) do flags[id]=not auto.lockReason(g,key) end
    -- 阵法与任一灵根均已提升时，存档自身即可证明教学完成。
    local j=g.juling
    flags[1016]=require("hero_juling").unlocked(g) and
        (not j or num(j.level)<2 or num(j.jin)+num(j.mu)+num(j.shui)+num(j.huo)+num(j.tu)==0)
    local b=Routes.bosses[stage]
    if b then flags[b]=true end
    flags[948]=require("hero_scrolls").availability(st,day)>0
    if g.rift and g.rift.first then
        if flags[270] then
            local forge=require("hero_forge")
            flags[339]=not forge.hint(st,day,false)
            flags[934]=not forge.hint(st,day,true)
        end
        flags[162]=require("hero_rift").seasonOpen(st,day)
        flags[163]=flags[162]
        if flags[270] and flags[162] then
            local masteryOpen=require("hero_rift_marks").masteryOpen
            flags[939]=masteryOpen and masteryOpen(st)
        end
    end
    -- 赠骑看日龄和任务数，不要求先通关器灵秘境。
    if navigation and navigation.campOpenState().mount then
        flags[952]=require("hero_mount").open(st,day)
    end
    if w==2 or w==3 then
        local base=80000001+(w-1)*100
        flags[base+10],flags[base+20]=world(st)
    end
    if title==1 or title==2 then
        local base=80000001+title*100
        local ready=st.realm and num(st.realm.claimed)==7
        flags[base+30]=ready
        flags[base+40]=not ready and level==require("hero_origin_config").titles[title].cap
    end
    if flags[369] then
        local relic=require("hero_duobao")
        local lv=relic.level(st,1)
        flags[372]=lv==0 and not relic.ready(st,1)
        flags[373]=lv==0 and relic.ready(st,1)
        flags[374]=lv==0 and relic.ready(st,1)
        flags[376]=relic.level(st,2)==0
        flags[905]=relic.level(st,3)==0
        flags[381]=lv>=20 and level>=skill.fourthLevel
        flags[385]=lv>=10 and lv<20
        flags[389]=lv>=10
        local jadeLevel=relic.level(st,3)
        local key=jade[jadeLevel]
        if key then flags[key]=true end
        local detail=Routes.jadeDetails[jadeLevel]
        if detail then flags[detail]=true end
    end
    return flags
end
return M
