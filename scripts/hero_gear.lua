-- 主线装备仅存实例、来源配置编号和已掷出的属性。部位与品质由配置确定。
local cfg=require("hero_gear_config")
local pages=require("hero_config_pages")
local drops=require("hero_drops")
local random=require("hero_random")
local origin=require("hero_origin")
local power=require("hero_power")
local worldView=require("hero_world_view_config")
local M={item=pages(cfg.pages),stage=pages(cfg.stages),worlds=cfg.worlds}
local mainJob=require("hero_skill_config").job
-- 按有收益的原编制抽取计数，跨波次、读档保留。兼容旧档最多七次落空。
local openingItems,maxMisses=120,7

local function int(n,min,max)
    assert(type(n)=="number" and math.tointeger(n) and n>=min and n<=(max or 9007199254740991),"装备数值越界")
    return math.tointeger(n)
end

-- 权重表有三种形状，保持行顺序、单项随机数消耗和零基抽签边界。
local function pick(rng,list,column,step)
    local total=0
    for i=1,#list,step do
        total=total+(step==1 and list[i][column] or list[i+column-1])
    end
    local draw=rng:nextInt(total)
    for i=1,#list,step do
        draw=draw-(step==1 and list[i][column] or list[i+column-1])
        if draw<0 then return i end
    end
    error("装备权重无效")
end

local function value(rng,row,level,scales)
    local key,c,scale=row[1],row[3],10000
    for _,interval in ipairs(scales) do
        if interval[1]==key then
            for i,min in ipairs(interval[2]) do
                if level<min then break end
                scale=interval[3][i]
            end
            break
        end
    end
    local variation=rng:nextInt(row[4]*scale+1)
    if rng:nextInt(2)==1 then variation=-variation end
    local poly=((c[1]*level+c[2])*level+c[3])*level+c[4]
    local d=key>=4 and key<=6 and 100000000 or 10000
    -- 先拆商余再乘倍率，避免高等级中间值溢出或失去精度。
    return int(math.max(1,(poly//d)*scale+((poly%d)*scale+variation+d-1)//d),1)
end

function M.build(cid,level,rng,uid)
    local spec=assert(M.item(cid),"未知装备")
    level=int(level,1,3001)
    local attrs,index={},{}
    for _,id in ipairs({spec.base,spec.main}) do
        local g=cfg.attributes[id]
        local count=g.counts[pick(rng,g.counts,2,2)]
        local remaining={table.unpack(g.rows)}
        for _=1,count do
            local row=table.remove(remaining,pick(rng,remaining,2,1))
            local key=row[1]
            index[key]=index[key] or #attrs+1
            attrs[index[key]]={key,value(rng,row,level,g.scales)}
        end
    end
    return {id=uid,configId=cid,level=level,attrs=attrs}
end

-- 只在已经命中掉落时选教学部位。待拾取也占位，避免一波连出同一空槽。
local function openingPool(list,g,uid)
    if uid>16 or uid%2~=0 then return list end
    local taken={}
    for slot,item in pairs(g.worn) do
        if item.id~=0 then taken[slot]=true end
    end
    for _,item in ipairs(g.pending) do taken[M.item(item.configId).slot]=true end
    -- 天命一没有地品，不跨池抬品质。第八件仍在用初始兵刃时优先换武器。
    local quality=uid==2 and 3 or uid==6 and 4
    local weapon=uid==8 and not taken.weapon
    local preferred,empty={},{}
    for _,row in ipairs(list) do
        local spec=M.item(row[3])
        if weapon and spec.slot=="weapon" or quality and spec.quality==quality and not taken[spec.slot] then
            preferred[#preferred+1]=row
        end
        if not taken[spec.slot] and not g.worn[spec.slot] then empty[#empty+1]=row end
    end
    if #preferred>0 then return preferred end
    return #empty>0 and empty or list
end

function M.roll(world,kind,job,level,rng,uid,firstWorn,protect,openingGear)
    assert(job==mainJob,"未支持的主线职业")
    local ids=assert(cfg.worlds[world].groups[kind],"未配置怪物类型")
    local result={}
    for _,id in ipairs(ids) do
        local group=assert(drops.group(id))
        local list=group.randomFalling
        local tutorial=firstWorn and #result==0
        if tutorial then
            -- 首次有效击杀只从本池的空部位中抽取，保留原品质权重与等级偏移。
            local empty={}
            for _,e in ipairs(list) do
                if not firstWorn[M.item(e[3]).slot] then empty[#empty+1]=e end
            end
            if #empty>0 then list=empty else tutorial=false end
        end
        if rng:nextInt(10000)<group.probability or tutorial or (protect and #result==0 and group.probability>0) then
            if openingGear then list=openingPool(list,openingGear,uid+#result) end
            local entry=list[pick(rng,list,2,1)]
            assert(entry[1]==4 and entry[4]==1,"主线装备候选无效")
            local range=entry[5]
            local offset=range[pick(rng,range,1,2)+1]
            result[#result+1]=M.build(entry[3],math.max(1,level+offset),rng,uid+#result)
        end
    end
    return result
end

function M.init(state,seed)
    assert(state.actor and not state.gear and not state.random.gear,"需未启用装备的职业档")
    local g={world=cfg.initial,nextId=1,worn={},pending={},seen={},run=0,cleared=0,profile={titles=0}}
    for _,v in ipairs(origin.seed(state.actor.profession).gear) do
        local spec=assert(M.item(v[1]))
        assert(not g.worn[spec.slot] and spec.quality==v[4])
        g.worn[spec.slot]={id=0,configId=v[1],level=v[3],attrs=v[5]}
    end
    state.gear,state.random.gear=g,random(seed).state
end

local function equipmentRows(worn,preview)
    local rows={}
    local slot=preview and M.item(tonumber(preview.configId)).slot
    local function append(item)
        for _,v in ipairs(item.attrs) do
            rows[#rows+1]={type=tonumber(v[1]),up=tonumber(v[2]),uid=item.id}
        end
    end
    for name,item in pairs(worn) do if name~=slot then append(item) end end
    if preview then append(preview) end
    return rows
end

-- 玲珑塔只沿用职业、主线装备、上阵灵宠、神通及符文。限级按原词条曲线折算，不重掷。
function M.towerPanel(state,cap,petState)
    local rows={}
    local fixed={nextInt=function()return 0 end}
    for _,item in pairs(state.gear.worn) do
        local spec=M.item(item.configId)
        local ratio={}
        if item.level>cap then
            for _,id in ipairs({spec.base,spec.main}) do
                local g=cfg.attributes[id]
                for _,r in ipairs(g.rows) do
                    ratio[r[1]]=math.min(1,value(fixed,r,cap,g.scales)/value(fixed,r,item.level,g.scales))
                end
            end
        end
        for _,r in ipairs(item.attrs) do
            rows[#rows+1]={type=r[1],up=math.floor(r[2]*(ratio[r[1]] or 1)+.5),uid=item.id}
        end
    end
    local _,_,formation=require("hero_pet_roster").effects(petState,state)
    local panel=origin.panel(state.actor,{equip=rows,
        peakLevel=state.skills and require("hero_skill").attributes(state),
        talentSkill=state.skills and state.skills.runes and require("hero_rune").attributes(state)})
    panel.formation=formation
    return panel
end

function M.panel(state,preview,trace,scoring,petState,arena,context)
    local rows=equipmentRows(state.gear.worn,preview)
    local bonuses,flags
    if state.skills and state.skills.powerSlots or state.powers and state.powers.training then
        bonuses,flags=require("hero_skill").powerAttributes(state,scoring)
    end
    if state.gear.rift and (state.gear.rift.markSlots or state.gear.rift.masterySteps) then
        local _,attrs,skills=require("hero_rift_marks").effects(state.gear.rift)
        if next(skills) and not scoring then
            flags=flags or {}
            flags.markSkills=skills
            for id in pairs(skills) do flags[id*10]=true end
        end
        bonuses=bonuses or {}
        for _,row in ipairs(attrs) do bonuses[#bonuses+1]=row end
    end
    local collection,halo,formation=require("hero_pet_roster").effects(petState,state)
    local jade,pot,parts,array=require("hero_duobao").attributes(state)
    local relic,relicLevel
    if state.relic then relic,relicLevel=require("hero_relic").attributes(state.relic) end
    local mount,trinket=require("hero_mount").attributes(state,arena)
    local panel=origin.panel(state.actor,{equip=rows,gem=require("hero_gems").attributes(state),
        attendant=collection,attendantSkill=halo,
        sqFragment=jade,sqTemple=pot,godEquip=parts,Sanctuary=array,
        relic=relic,relicLevel=relicLevel,
        wing=require("hero_wing").attributes(state,arena),
        bless=state.gear.juling and require("hero_juling").attributes(state.gear.juling),
        Mount=mount,
        appearance=require("hero_profile").attributes(state.gear),
        fragment=state.gear.yuxu and require("hero_yuxu").attributes(state),
        sage=state.gear.library and require("hero_library").attributes(state),
        CardBag=state.gear.scrolls and require("hero_scrolls").attributes(state,nil,arena==true),
        AttendantBook=require("hero_pet_roster").bookAttributes(state.companions),
        peakLevel=state.skills and require("hero_skill").attributes(state),
        sqPassSkill=state.skills and state.skills.artifact and require("hero_skill").artifactAttributes(state),
        equipPower=bonuses,
        talentSkillBook=state.skills and state.skills.resonance and require("hero_synergy").attributes(state),
        talentSkill=state.skills and state.skills.runes and require("hero_rune").attributes(state)},trace,context)
    panel.trinket=trinket
    panel.spirits=flags
    panel.formation=formation
    return panel
end

-- 空闲帧可直接读已发布的十进制装备字段，结算帧用正式解码的事务副本。
-- 不改原面板和来源，保留每组舍入、作用域、封顶与最终倍率。
function M.previewPanel(context,base,worn,item)
    local sources={equip=equipmentRows(worn,item)}
    for name,rows in pairs(context.sources) do sources[name]=rows end
    local panel=require("hero_attributes").calculate(context.initial,sources)
    panel.roleId,panel.professionId,panel.propId=base.roleId,base.professionId,base.propId
    panel.level,panel.title=base.level,base.title
    panel.spirits,panel.formation=base.spirits,base.formation
    panel.trinket=base.trinket
    return panel
end

local function find(g,id)
    for i,item in ipairs(g.pending) do
        if item.id==id then return item,i end
    end
    error("待处理装备已变化")
end

function M.compare(state,id,petState,before,preview,previewPower)
    local item=find(state.gear,id)
    local old=state.gear.worn[M.item(item.configId).slot]
    -- 阵容在主档，比较前后必须与首页使用同一份持有和上阵加成。
    before=before or power.calculate(M.panel(state,nil,nil,nil,petState))
    local panel=preview or M.panel(state,item,nil,nil,petState)
    local after=preview and previewPower or power.calculate(panel)
    return {new=item,worn=old,delta=after-before,before=before,after=after},panel
end

-- 用首个恢复时刻推算离线充能，界面读秒不写档，连续使用不推迟下一次恢复。
function M.worldCharges(g,now)
    local c=g.worldCharge
    if not c or c.remaining==worldView.limit then return worldView.limit,0 end
    if now<c.nextAt then return c.remaining,c.nextAt end
    local interval=worldView.recoverMinutes*60000
    local gained=1+(now-c.nextAt)//interval
    if c.remaining+gained>=worldView.limit then return worldView.limit,0 end
    return c.remaining+gained,c.nextAt+gained*interval
end

function M.validate(state)
    local g=state.gear
    require("hero_auto").validate(g)
    assert(state.actor and cfg.worlds[g.world] and state.random.gear and state.sequence.gear,"装备段不完整")
    int(state.sequence.gear,1)
    int(g.run,0)
    if g.arenaChallenges~=nil then int(g.arenaChallenges,0) end
    if g.run>0 then int(g.stage,1) end
    if g.endsAt then assert(cfg.worlds[g.world+1]) int(g.endsAt,1) end
    if g.worldCharge then
        local c=g.worldCharge
        int(c.remaining,0,worldView.limit)
        int(c.nextAt,0)
        assert((c.remaining==worldView.limit)==(c.nextAt==0),"天命等级充能时间无效")
    end
    int(g.nextId,1)
    if g.openingMisses~=nil then int(g.openingMisses,1,maxMisses) end
    if g.openingRoomDrop~=nil then int(g.openingRoomDrop,1,1) end
    if g.jumpTo then assert(g.jumpTo==g.cleared+1 and M.stage(g.jumpTo),"跳关目标无效") end
    if g.poolFactor then
        local allowed=false
        for _,rule in ipairs(require("hero_auto_config").costs) do
            if rule.cost==g.poolFactor and g.world>=rule.world then allowed=true end
        end
        assert(allowed,"掉落倍率无效")
    end
    assert(int(g.cleared,0)==0 or M.stage(g.cleared))
    if g.room or g.replayRoom or g.bossRoom then
        local campaign=require("hero_campaign")
        if g.room then int(g.room,1,campaign.count(g.cleared+1)) end
        if g.replayRoom then int(g.replayRoom,1,campaign.count(g.stage)) end
        if g.bossRoom then assert(g.bossRoom==campaign.get(g.stage).boss,"首领房间无效") end
    end
    for uuid,v in pairs(g.seen) do assert(type(uuid)=="string" and #uuid>0 and #uuid<=256 and v==1) end
    local ids={}
    local seed=origin.seed(state.actor.profession).gear[1]
    local function check(item,slot)
        local spec=assert(M.item(item.configId),"无效装备编号")
        assert(not slot or slot==spec.slot,"装备错位")
        int(item.id,slot and 0 or 1,g.nextId-1)
        int(item.level,1,3001)
        if item.id==0 then
            assert(item.configId==seed[1] and item.level==seed[3],"初始装备不匹配")
        else
            local job=state.actor.profession
            local allowedJob=false
            for _,j in ipairs(spec.jobs) do
                if j==job then allowedJob=true end
            end
            assert(allowedJob,"装备职业不匹配")
        end
        assert(not ids[item.id] and #item.attrs>0,"装备实例冲突")
        ids[item.id]=true
        local allowed={}
        for _,group in ipairs({spec.base,spec.main}) do
            for _,row in ipairs(cfg.attributes[group].rows) do allowed[row[1]]=true end
        end
        for _,v in ipairs(item.attrs) do
            assert(allowed[v[1]],"重复或非法装备属性")
            allowed[v[1]]=nil
            int(v[2],1)
        end
        assert(not allowed[4] and not allowed[5] and not allowed[6],"装备基础属性缺失")
    end
    for slot,item in pairs(g.worn) do check(item,slot) end
    local count=0
    for i,item in pairs(g.pending) do
        int(i,1,#g.pending)
        check(item)
        count=count+1
    end
    assert(count==#g.pending,"装备队列有空洞")
end

-- 同场同槽位只能记一次，扩编怪和原编制共用去重记录。
local function markKill(g,key)
    assert(type(key)=="string" and #key>0 and #key<=256 and not g.seen[key],"击杀记录重复")
    g.seen[key]=1
end

function M.markExtraKills(g,req)
    assert(req.run==g.run and g.run>0 and #req.extraKills>0,"战斗批次过期")
    for _,uuid in ipairs(req.extraKills) do markKill(g,uuid) end
    return #req.extraKills
end

-- 仅原编制参与装备抽取。
function M.kill(draft,req,receipt)
    local g=draft.gear
    assert(req.run==g.run and g.run>0 and #req.monsters>0,"战斗批次过期")
    local rng=random(draft.random.gear)
    receipt.items={}
    for _,mon in ipairs(req.monsters) do
        markKill(g,mon.uuid)
        local kind=mon.roleId and assert(cfg.monsters[mon.roleId],"未知怪物") or mon.kind
        assert(cfg.worlds[g.world].groups[kind],"非法怪物类型")
        for _=1,receipt.gained>0 and (receipt.multiplier or 1) or 0 do
            local first=g.nextId==1 and g.cleared==0 and g.worn
            local misses=g.openingMisses or 0
            local opening=g.nextId<=openingItems and M.stage(g.stage).chapter<=1002
            local limit=g.nextId<=48 and 5 or maxMisses
            -- 前三章首次推进多批普通房时，首个有效抽取至少出一件。
            -- 重试沿用当前房间标记，已经通关的波次和扩编怪不参与。
            local room=req.crowdWave and not g.openingRoomDrop and g.stage==g.cleared+1
                and req.crowdWave==(g.room or 0)+1 and M.stage(g.stage).chapter<=1002
            local items=M.roll(g.world,kind,draft.actor.profession,draft.actor.level,rng,g.nextId,first,
                room or opening and misses>=limit,opening and g)
            if room and #items>0 then g.openingRoomDrop=1 end
            g.openingMisses=opening and #items==0 and math.min(maxMisses,misses+1) or nil
            for _,item in ipairs(items) do
                g.nextId=g.nextId+1
                table.insert(g.pending,item)
                table.insert(receipt.items,item)
            end
        end
    end
    draft.random.gear=rng.state
end

-- 在同一次穿戴事务中留下快照。存档只接受非负整数，下降方向单独保存。
local function recordEquip(g,c,now)
    g.autoLog=g.autoLog or {}
    table.insert(g.autoLog,1,{
        old=c.worn and c.worn.configId or 0,oldLevel=c.worn and c.worn.level,
        new=c.new.configId,level=c.new.level,time=now and now//1000,
        delta=math.abs(c.delta),loss=c.delta<0 and 1 or nil,
    })
    local limit=require("hero_auto_config").logSize
    while #g.autoLog>limit do table.remove(g.autoLog) end
    if c.worn then g.autoUnread=1 end
end

function M.resolve(draft,req,comparison,petState)
    local g=draft.gear
    local item,i=find(g,req.id)
    local slot=M.item(item.configId).slot
    local worn=g.worn[slot]
    assert((worn and worn.id)==req.oldId,"穿戴位置已变化")
    assert(req.action=="dismantle" or req.action==(worn and "replaceDrop" or "equip"),"无效装备操作")
    if req.action~="dismantle" then recordEquip(g,comparison or M.compare(draft,req.id,petState),req.now) end
    table.remove(g.pending,i)
    if req.action~="dismantle" then
        g.worn[slot]=item
        if g.lessonId then require("hero_main_task").equipped(g) end
    end
    return req.action~="equip"
end

return M
