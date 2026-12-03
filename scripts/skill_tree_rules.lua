-- 技能树样板规则：等级只决定学习与前置，不改变现有战斗效果。
local M = {}
M.maxLevel, M.cost, M.prerequisiteLevel = 5, 1, 3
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
