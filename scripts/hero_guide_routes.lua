-- 入口编号保留来源索引。只注册已有落点的引导。* 只匹配可见列表中的第一项。
local M={order={},routes={},manual={}}
local function add(id,...)
    local row={...}
    assert(not M.routes[id] and #row%2==0)
    M.routes[id]=row
    M.order[#M.order+1]=id
end
local camp,town,adv,skill="tab_camp","tab_town","tab_adventure","tab_skill"
local boss="hero_boss_entry"
local task="hero_task"
local world="hero_world"
-- 侧栏只指入口，点开或略过即结束，不强制领取或切页。
M.activityHints={33,24,48}
add(33,"activity_entry","点活动，查看功能预告和签到")
add(24,"activity_entry","点活动，查看每日功课")
add(48,"activity_entry","点活动，查看七日目标")
local realm="hero_advance"
local function travel(id,key,name,...)
    add(id,adv,"点开历练，前往"..name,"adventure_"..key,"进入"..name,...)
end
local function building(id,tab,key,name,...)
    add(id,tab,(tab==camp and "到洞府查看" or "到主城查看")..name,
        (tab==camp and "camp_icon_" or "town_icon_")..key,"点开"..name,...)
end
add(110,"equipment_recommend_confirm","比较属性，合适再穿戴或替换")
add(109,task,"任务已完成，点这里领取奖励")
local bosses={120,130,140,147,701,703,705,707,709,711}
M.bosses=bosses
for stage,id in ipairs(bosses) do
    add(id,boss,require("hero_campaign").label(stage).." 首领已现身，点击挑战")
end
add(101,"tab_battle","点击出战，遇敌后点击攻击")
add(104,"battle_skill_slot_*","神通会自动施放，点此查看招式")
add(901,task,"跟随主线征战，任务完成后点此领奖")
add(903,task,"继续征战，升到2级后领取奖励")
add(115,world,"提升天命等级，改善装备掉落",
    "hero_world_upgrade","确认灵晶消耗后开始提升","hero_world_speed","可用加速卷轴缩短等待时间")
add(123,"hero_auto","打开自动设置，选择征战方式","auto_start","只选低战力分解，可手动换装")
-- 封神独立教学，紧接原 123–125。选项勾选后按当前草稿指向次数或提交按钮。
M.autoOptions={[126]="equip",[127]="task",[128]="boss"}
add(126,"hero_auto","自动换装已解锁，可跳过装备对比","auto_equip","勾选自动替换高战力装备")
add(127,"hero_auto","已解锁自动任务，点这里设置","auto_task","勾选自动完成任务")
add(128,"hero_auto","已解锁自动挑战首领，点这里设置","auto_boss","勾选自动挑战首领")
add(150,skill,"点这里装配神通","shentong_1050","点开回天剑舞，查看招式效果",
    "skill_equip","装配回天剑舞","shentong_1010","装上金光斩，攻击回复灵韵",
    "skill_equip","装配基础神通金光斩","shentong_back","返回征战，试试新神通")
travel(160,"pasture","灵兽牧场","pasture_challenge","点击挑战，守住牧场")
travel(161,"invasion","天魔入侵","invasion_challenge","挑战天魔，获取灵宠养成材料")
travel(190,"crusade","首领讨伐","crusade_challenge","挑战首领，破条得灵宠精魄")
travel(162,"abyss","归墟深渊","abyss_challenge","查看本层挑战与密钥消耗")
building(163,camp,"mark","铭印","rift_mark_slot_0","点开铭印位，查看可装备的铭印")
building(164,camp,"pet","灵宠","pet_tab_3","查看已集齐的灵宠图鉴")
add(165,skill,"悟道已开放","shentong_tab_2","查看悟道点与加成")
add(166,skill,"查看神通搭配","skill_plan_open","保存常用的神通方案")
building(180,camp,"pet","灵宠","pet_slot_1","点选主战位，安排灵宠出战",
    "pet_pick_*","选择一只灵宠","pet_confirm","确认出战阵容","pet_tab_2","在招募页寻找更多灵宠")
-- 后续教学仅在对应任务生效，不提前引导消耗招募材料。
building(1668,camp,"pet","灵宠","pet_slot_1","点选主战位")
building(1669,camp,"pet","灵宠","pet_tab_2","进入招募")
building(1670,camp,"pet","灵宠","pet_card_*","选择要升级的灵宠")
building(1671,camp,"pet","灵宠","pet_card_*","选择可升星的灵宠")
for id=1668,1671 do
    M.routes[id].petTask=id
end
add(210,skill,"神通符文已开放","shentong_1010","点开金光斩，查看符文",
    "rune_1011","选择符文查看激活条件","rune_activate","消耗同名符文激活",
    "rune_1011","再次查看已激活的符文","rune_bind","装备已激活的符文",
    "shentong_close","返回神通列表","shentong_rune_1","在这里召唤符文")
travel(220,"arena","封神擂台","arena_challenge","查看可挑战的对手",
    "arena_fight*","点击挑战，参与一次封神擂台")
add(230,"hero_slot_wing","羽翼已开放，查看培养方式","wing_train","核对材料后培养羽翼")
travel(250,"rift","器灵秘境","rift_challenge","查看门票消耗，开始挑战")
building(270,camp,"power","器灵","spirit_bag_*","点选背包中的器灵","spirit_equip","装配器灵，激活对应属性")
building(280,camp,"gem","宝石","gem_socket_1","点击已开放的宝石孔","gem_candidate_*","选择适合的宝石",
    "gem_install","确认镶嵌宝石","gem_synthesis","多余的同类宝石可以合成")
building(300,camp,"relic","封神灵宝","relic_tab_2","前往寻宝，收集灵宝碎片")
building(310,town,"library","藏经楼","yx_library_tab2","到仙师结缘页拜访仙师",
    "yx_sage*","点选仙师查看结缘条件","yx_invite","满足条件后可邀约仙师","yx_gift1","选择礼物可提升好感")
building(348,town,"palace","玉虚宫","yx_visit","查看祈愿消耗，获取古籍",
    "yx_goto","前往研读刚获得的古籍","yx_read","研读古籍，积累修为")
building(358,town,"tower","玲珑塔","tower_points","点击天赋查看主修和辅修",
    "tower_cancel","返回玲珑塔","tower_start","准备好后挑战当前层")
building(369,town,"relic","多宝殿","duobao_card_1","选择开天印","duobao_enter","进入神器修炼")
add(372,"duobao_card_1","开天印能强化被动神通")
add(373,"duobao_card_1","选择开天印，查看神器效果")
add(374,"duobao_upgrade","材料充足时，可提升神器等级")
add(376,"duobao_card_2","点开万灵幡，查看灵宠加成")
add(905,"duobao_card_3","点开天机玉简，查看典籍加成")
for _,id in ipairs({381,385}) do
    add(id,skill,id==381 and "开天印已解开第四被动位的封印" or "开天印已强化被动神通",
        id==381 and "passive_4" or "passive_1","查看被动神通和装配条件")
end
add(389,"passive_1","查看开天印对被动神通的加成")
-- 沿用三次新槽位教学的存档键，其他招式以技能编号区分。
M.newSkills={}
local slotGuides={[1070]=601,[1090]=602,[1150]=603}
local skills=require("hero_skill_config")
-- 被动只推荐空位。玩家可选别的招式，按实际草稿决定何时提示确认。
M.passiveLessons={[604]=1,[605]=2}
for id,slot in pairs(M.passiveLessons) do
    add(id,skill,"被动神通有空位，点此装配","passive_"..slot,"选择第"..slot.."个被动位",
        "passive_equip_"..(slot==1 and 1007 or 1002),slot==1 and "试试莲心诀，消耗灵韵回血" or "试试战意诀，持续作战增伤",
        "passive_confirm","点确认，被动神通才会生效")
end
for _,sk in ipairs(skills.active) do
    if sk.level>skills.level then
        local id=slotGuides[sk.id] or 10000+sk.id
        M.newSkills[id]=sk
        add(id,skill,"查看新神通「"..sk.name.."」","shentong_"..sk.id,"点开"..sk.name.."，查看招式与装配条件")
    end
end
for i=1,2 do
    local base=80000001+i*100
    add(base+10,world,"灵晶充足，可以提升天命等级")
    add(base+20,world,"卷轴充足，可以加速天命等级提升")
    add(base+30,realm,"进阶条件已满足，前往晋升")
    add(base+40,realm,"等级已达上限，查看进阶任务")
end
for _,id in ipairs({909,914,919}) do
    building(id,town,"palace","玉虚宫","yx_tab3","查看天机玉简对供奉位的加成")
end
for _,id in ipairs({924,926,928,930,932}) do
    add(id,"duobao_features","查看天机玉简新解锁的特性")
end
-- sQLibraryBook.guide2 由特性窗口点名。90 级有行提示，110 级只有入口提示。
M.jadeDetails={[20]=925,[30]=927,[40]=933,[80]=931,[90]=929}
for _,level in ipairs({20,30,40,80,90}) do
    add(M.jadeDetails[level],"duobao_feature_"..level,"点此查看"..level.."级特性效果")
end
building(339,camp,"power","器灵","spirit_forge","铸造太古器灵，解锁词条")
building(934,camp,"power","器灵","spirit_train","洗炼、铸造积累熟练度")
building(939,camp,"mark","铭印","rift_mark_mastery","打开专精，查看部位与技能效果")
building(948,town,"library","藏经楼","yx_library_tab3","收集绘卷，集齐领奖")
building(952,camp,"mount","坐骑","mount_tab_bag","进入仙乘阁","mount_unlock","领取并解锁首只坐骑",
    "mount_tab_equip","返回坐骑页","mount_food","喂养可提升坐骑共享等级")
add(1016,"camp_icon_juling","进入五行聚灵阵，打理灵田")
add(14,"rift_back","已选好猎物，返回秘境","rift_challenge","挑战秘境有机会遇到猎物")
table.sort(M.order)

-- 由真实人数和投影库存决定下一步。离线回来材料已经足够时，直接指向升阵。
local assignments={
    {1,"点加号，派一名仆役到兽场产粮"},
    {2,"派两名仆役去林场采集木材"},
    {1,"派一名仆役去药园采集灵草"},
    {1,"派一名仆役去矿场采集玄铁"},
}
function M.julingTarget(state,at)
    if not state or not state.farmAt then return "farm" end
    local J=require("hero_juling")
    local v=J.view(state,at)
    if v.level==1 then
        if J.ready(v,at) then return "juling_upgrade","升级聚灵阵，提高灵根上限" end
        local F=require("hero_farm")
        local cost=J.cfg.levels[1].cost
        for i,goal in ipairs(assignments) do
            local n=v["men"..i]
            if n<goal[1] and (i==1 or J.material(v,i-1)<cost[i-1]) then
                if F.idle(v)==0 then
                    for j,other in ipairs(assignments) do
                        if v["men"..j]>other[1] then return "farm_minus_"..j,"点减号调回一名仆役" end
                    end
                    return
                end
                return "farm_plus_"..i,n==0 and goal[2] or "再派一名仆役采木"
            end
        end
    end
    for i in ipairs(J.cfg.roots) do
        if J.rank(v,i)>0 then return end
    end
    if v.qi>=J.cfg.ranks[0].cost then
        return "juling_root_1","用灵气提升金灵根，增加伤害"
    end
end

-- 主动点击只在本次界面有效，重复查看不受一次性引导影响。
M.manual={
    [1]={"tab_battle","出战后点击攻击，消耗封神石斩妖"},
    [2]={realm,"查看进阶任务和境界奖励"},[3]={world,"查看天命等级与提升条件"},
    [4]={boss,"点击挑战首领，通关后继续征战"},
    [5]={adv,"选择已开放的历练"},[6]={"hero_slot_wing","前往培养羽翼"},
    [7]={camp,"前往洞府，查看养成入口"},[8]={skill,"前往神通，查看招式"},
    [9]={task,"查看当前主线任务"},[10]=M.routes[220],
    [11]={town,"前往主城"}
}
M.tutorials={
    [1008]={task,"征战或分解装备可获得灵晶"},
    [1030]={task,"穿戴绿色灵品或更高品质的装备"},
    [1052]=M.routes[220],
    [1668]=M.routes[1668],[1669]=M.routes[1669],
    [1670]=M.routes[1670],[1671]=M.routes[1671],
}
for _,id in ipairs({1057,1666,1667}) do M.tutorials[id]=M.routes[230] end

-- 主动指路和自动教学分开。按当前任务的源编号安排教学，补做任务不占常规游标。
-- 首领、首件装备、进阶卡级由主界面根据实际战斗和角色状态判断。
M.main={
    -- 开场先看战斗，任务可领取时由 109 接手，首件比较由 110 接手。
    [1005]=903,[1006]=115,[1007]=123,
    [1012]=104,
    [1037]=180,[1038]=180, -- 领取首宠后，已达到13级时先领等级任务
    [1052]=220,[1057]=230,[1062]=160,
    [1087]=190,
    [1206]=250,[1207]=270,[1238]=280,
    [1668]=1668,[1669]=1669,[1670]=1670,[1671]=1671,
}
-- 非主线教学仅在玩家已进入对应功能后，从功能内部接起，不回退到导航栏。
M.inside={
    [1016]=1,[166]=3,
    [210]=3,[300]=5,[310]=5,[348]=5,[358]=5,[369]=5,
    [381]=3,[385]=3,[909]=5,[914]=5,[919]=5,[339]=5,[934]=5,[939]=5,[948]=5,[952]=5,
}
-- 这些提示的首个节点本身就在功能内。
for _,id in ipairs({14,372,373,374,376,389,905,924,925,926,927,928,929,930,931,932,933}) do
    M.inside[id]=1
end
-- 进行中的主线按原始编号取例外项。一般通关任务 116821 起部分改为战斗入口。
local lessons=require("hero_main_task_config").lessons
function M.task(id,kind)
    if lessons[id] then return lessons[id].guide end
    if id==1062 or id==1206 then return 5 end
    if id==1207 or id==1238 then return 7 end
    return kind==5 and id<116821 and 4 or 1
end
return M
