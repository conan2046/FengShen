-- 技能树规则与机制成长；数值由技能树成长源表导出。
local M = {}
M.maxLevel, M.cost, M.prerequisiteLevel = 5, 1, 3
-- BEGIN GENERATED SKILL TREE GROWTH
M.mechanics = {
    [1] = {kind='execute_threshold', stepBp=200, capBp=5000},
    [2] = {kind='burn_rate', stepBp=500, capBp=5000},
    [3] = {kind='low_hp_lifesteal', stepBp=200, capBp=800},
    [4] = {kind='shield_duration', stepBp=10000, capBp=40000},
    [5] = {kind='sword_pierce', stepBp=10000, capBp=40000},
    [6] = {kind='thorns_cap', stepBp=100, capBp=2000},
    [7] = {kind='heal_threshold', stepBp=200, capBp=7000},
    [8] = {kind='secondary_target', stepBp=500, capBp=7500},
    [9] = {kind='basic_crit_mark', stepBp=200, capBp=800},
    [10] = {kind='boss_threshold', stepBp=200, capBp=7000},
    [11] = {kind='boss_threshold', stepBp=300, capBp=8000},
    [12] = {kind='secondary_target', stepBp=500, capBp=2000},
    [13] = {kind='shield_damage', stepBp=500, capBp=2000},
    [14] = {kind='stun_nonboss', stepBp=500, capBp=2000},
    [15] = {kind='basic_speed_charge', stepBp=500, capBp=2000},
    [16] = {kind='execute_multiplier', stepBp=500, capBp=0},
    [17] = {kind='secondary_target', stepBp=500, capBp=2000},
    [18] = {kind='missing_hp_cap', stepBp=200, capBp=9000},
    [19] = {kind='armor_duration', stepBp=10000, capBp=40000},
    [20] = {kind='boss_threshold', stepBp=200, capBp=6000},
}
-- END GENERATED SKILL TREE GROWTH
M.groups = {
    {name='斩杀爆发', ids={1,16,11,14}, pos={{.50,65},{.27,205},{.73,205},{.73,345}}, edges={{1,2},{1,3},{3,4}}, bridge=2},
    {name='疾风连击', ids={15,5,2,12}, pos={{.50,65},{.25,205},{.75,205},{.50,345}}, edges={{1,2},{1,3},{2,4},{3,4}}, bridge=4, any={[4]=true}},
    {name='会心反制', ids={9,8,19,17}, pos={{.30,65},{.30,190},{.68,315},{.68,440}}, edges={{1,2},{2,3},{3,4}}, bridge=4},
    {name='玄甲生存', ids={4,6,7,13}, pos={{.50,65},{.28,205},{.72,205},{.50,345}}, edges={{1,2},{1,3},{2,4},{3,4}}, bridge=4},
    {name='血魂续战', ids={3,18,10,20}, pos={{.50,65},{.50,190},{.25,315},{.75,315}}, edges={{1,2},{2,3},{2,4}}, bridge=3},
}
function M.NewState(saved)
    saved=type(saved)=='table' and saved or {}
    return {points=math.max(0,math.floor(tonumber(saved.points) or 0)),
        levels=type(saved.levels)=='table' and saved.levels or {},
        updated=type(saved.updated)=='table' and saved.updated or {},
        sequence=math.max(0,math.floor(tonumber(saved.sequence) or 0))}
end
function M.Level(state,id)
    return math.max(0,math.min(M.maxLevel,math.floor(tonumber((state.levels or {})[id]) or 0)))
end

-- 快照仅保存等级，避免战斗中升级修改本波技能数据。
function M.Snapshot(state)
    local levels={}
    for id,level in pairs(state and state.levels or {}) do levels[id]=level end
    return {levels=levels}
end

-- 每个品质节点独立成长；不原地修改共享技能或已有品质、进化数据。
function M.ApplyMechanics(skill, snapshot)
    local config=skill and M.mechanics[skill.familyId]
    local level=skill and M.Level(snapshot or {levels={}},skill.id) or 0
    local steps=math.max(0,level-1)
    if not config or steps==0 then return skill end
    local copy={}; for key,value in pairs(skill) do copy[key]=value end
    if config.kind=='boss_threshold' then
        copy.treeBossThresholdBp=steps*config.stepBp
        copy.treeBossThresholdCapBp=config.capBp
    elseif config.kind=='sword_pierce' then
        copy.treeSwordPierce=math.floor(math.min(config.capBp,steps*config.stepBp)/10000)
    elseif config.kind=='shield_damage' then
        copy.treeShieldDamage=math.min(config.capBp,steps*config.stepBp)/10000
    elseif config.kind=='basic_crit_mark' then
        copy.treeBasicCritMark=math.min(config.capBp,steps*config.stepBp)/10000
    elseif config.kind=='basic_speed_charge' then
        copy.treeBasicSpeedCharge=math.min(config.capBp,steps*config.stepBp)/10000
    elseif config.kind=='missing_hp_cap' then
        copy.treeMissingHpCapBp=steps*config.stepBp
        copy.treeMissingHpCapMaxBp=config.capBp
    elseif config.kind=='heal_threshold' and skill.trigger and skill.trigger.type=='hp_below' then
        copy.trigger={}; for key,value in pairs(skill.trigger) do copy.trigger[key]=value end
        local base=skill.trigger.threshold
        copy.trigger.threshold=math.max(base,math.min(config.capBp,base+steps*config.stepBp))
    end
    copy.effects={}
    for i,effect in ipairs(skill.effects or {}) do
        local out={}; for key,value in pairs(effect) do out[key]=value end
        if effect.targetHpBelow and effect.bonusMultiplier then
            if config.kind=='execute_threshold' then
                local base=effect.targetHpBelow
                out.targetHpBelow=math.max(base,math.min(config.capBp/10000,base+steps*config.stepBp/10000))
            elseif config.kind=='execute_multiplier' then
                out.bonusMultiplier=effect.bonusMultiplier+steps*config.stepBp/10000
            end
        end
        if config.kind=='armor_duration' and effect.type=='armor_break' then
            out.duration=(effect.duration or 1)+math.floor(math.min(config.capBp,steps*config.stepBp)/10000)
        elseif config.kind=='shield_duration' and effect.type=='shield' then
            out.duration=(effect.duration or 1)+math.floor(math.min(config.capBp,steps*config.stepBp)/10000)
        elseif config.kind=='thorns_cap' and effect.type=='thorns' and effect.roundCapTargetHpRate then
            local base=effect.roundCapTargetHpRate
            out.roundCapTargetHpRate=math.max(base,math.min(config.capBp/10000,base+steps*config.stepBp/10000))
        elseif config.kind=='secondary_target' and effect.type=='direct_damage' then
            local base=effect.secondaryLowestHpRate or 0
            out.secondaryLowestHpRate=math.max(base,math.min(config.capBp/10000,base+steps*config.stepBp/10000))
        elseif config.kind=='low_hp_lifesteal' and effect.type=='lifesteal_damage' then
            out.treeLowHpLifesteal=math.min(config.capBp,steps*config.stepBp)/10000
        elseif config.kind=='burn_rate' and effect.type=='direct_damage' then
            local base=effect.burnRate or 0
            out.burnEveryNthHit=effect.burnEveryNthHit or 2
            out.burnDuration=effect.burnDuration or 1
            out.burnRate=math.max(base,math.min(config.capBp/10000,base+steps*config.stepBp/10000))
        end
        copy.effects[i]=out
    end
    if config.kind=='stun_nonboss' then
        copy.effects[#copy.effects+1]={type='apply_control',control='stun',duration=1,
            baseChance=math.min(config.capBp,steps*config.stepBp)/10000,treeExcludeBoss=true}
    end
    return copy
end

-- 只复制需要改变的规则，避免污染同家族的其他品质和共享配置。
function M.ApplySkillRule(skill, rule)
    if not skill then return rule end
    if skill.treeMissingHpCapBp and rule.missingHpAmpCap then
        local copy={}; for key,value in pairs(rule) do copy[key]=value end
        local byQuality={}; for key,value in pairs(rule.missingHpAmpCapByQuality or {}) do byQuality[key]=value end
        local base=byQuality[skill.quality] or rule.missingHpAmpCap
        byQuality[skill.quality]=math.max(base,math.min(skill.treeMissingHpCapMaxBp/10000,
            base+skill.treeMissingHpCapBp/10000))
        copy.missingHpAmpCapByQuality=byQuality
        return copy
    end
    if not skill.treeBossThresholdBp or not rule.bossHpFallback then return rule end
    local copy={}; for key,value in pairs(rule) do copy[key]=value end
    local fallback={}; for key,value in pairs(rule.bossHpFallback) do fallback[key]=value end
    local base=fallback.threshold
    fallback.threshold=math.max(base,math.min(skill.treeBossThresholdCapBp/10000,
        base+skill.treeBossThresholdBp/10000))
    copy.bossHpFallback=fallback
    return copy
end
function M.Find(data,id)
    local skill=data.skillsById[id]
    if not skill then return nil end
    local qi=data.qOrder[skill.quality]
    if not qi then return nil end
    for _,g in ipairs(M.groups) do
        for i,family in ipairs(g.ids) do
            if family==skill.familyId then return g,i,qi end
        end
    end
end
function M.SkillId(data,family,quality)
    for _,s in ipairs(data.cfg.skills.list) do
        if s.familyId==family and s.quality==quality then return s.id end
    end
end
function M.RequirementText(data,id)
    local g,i,qi=M.Find(data,id)
    if not g then return '解锁条件未配置' end
    local requirements={}
    for _,edge in ipairs(g.edges) do
        if edge[2]==i then
            local parentId=M.SkillId(data,g.ids[edge[1]],data.qList[qi].id)
            local parent=parentId and data.skillsById[parentId]
            if parent then requirements[#requirements+1]=parent.name..' Lv'..M.prerequisiteLevel end
        end
    end
    if #requirements>0 then
        local any=g.any and g.any[i]
        return '解锁：'..table.concat(requirements,any and ' 或 ' or ' 且 ')
    end
    if i==1 and qi>1 then
        local q=data.qList[qi-1]
        local parentId=M.SkillId(data,g.ids[g.bridge],q.id)
        local parent=parentId and data.skillsById[parentId]
        return parent and ('解锁：'..q.name..parent.name..' 满级') or '解锁条件未配置'
    end
    return '解锁：消耗 '..M.cost..' 技能点'
end
function M.Prerequisites(data,state,id)
    local g,i,qi=M.Find(data,id)
    if not g then return false,'技能配置不存在' end
    local checks={}
    for _,edge in ipairs(g.edges) do
        if edge[2]==i then
            local parent=M.SkillId(data,g.ids[edge[1]],data.qList[qi].id)
            checks[#checks+1]=parent~=nil and M.Level(state,parent)>=M.prerequisiteLevel
        end
    end
    if #checks>0 then
        local ok=g.any and g.any[i] and false or true
        if g.any and g.any[i] then
            ok=false; for _,v in ipairs(checks) do if v then ok=true end end
        else
            for _,v in ipairs(checks) do if not v then ok=false end end
        end
        if not ok then return false,'同品质前置技能需达到 3 级' end
    end
    if i==1 and qi>1 then
        local prior=M.SkillId(data,g.ids[g.bridge],data.qList[qi-1].id)
        if not prior or M.Level(state,prior)<M.maxLevel then return false,'前一品质的前置技能需满级' end
    end
    return true
end
function M.CanUpgrade(data,state,id)
    if not data.skillsById[id] then return false,'技能不存在' end
    if M.Level(state,id)>=M.maxLevel then return false,'技能已满级' end
    local ok,reason=M.Prerequisites(data,state,id)
    if not ok then return false,reason end
    if state.points<M.cost then return false,'技能点不足' end
    return true
end
return M
