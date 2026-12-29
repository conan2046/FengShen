-- 推荐只读取真实装配与实例。器灵和铭印同一部位有任一备选即满足。
local C=require("hero_recommend_config")
local S=require("hero_skill")
local R=require("hero_rune")
local Spirits=require("hero_spirit")
local Gear=require("hero_gear_view_config")
local Book=require("hero_marks_config").book
local Marks=require("hero_rift_config").marks
local Pet=require("hero_companions").items
local M={plans=C.plans}
local slots={[0]="核心","控制","强化","精通","掌控"}
local grades={[0]="优秀","稀有","史诗","传说","神话"}

function M.lock(st)
    local left=require("hero_main_task").remaining(st,C.tasks)
    local low=tonumber(st.actor.level)<C.level
    if left>0 or low then
        local parts={}
        if left>0 then parts[#parts+1]="再完成 "..left.." 条主线任务" end
        if low then parts[#parts+1]="角色达到 "..C.level.." 级" end
        return table.concat(parts,"，").."后开放推荐"
    end
end

function M.index(st,pets)
    local index={st=st,pet={},power={},mark={},petSlots={},powerSlots={},markSlots={}}
    local roster=require("hero_pet_roster").read(pets,st)
    for _,v in ipairs(roster.all) do index.pet[v.s.item]=true end
    for i,v in pairs(roster.slots) do index.petSlots[i]=v.s.item end
    local worn,_,_,owned=Spirits.index(st)
    index.power=owned
    for slot,v in pairs(worn) do index.powerSlots[slot]=v.id end
    local r=st.gear.rift or {}
    for _,m in ipairs(r.marks or {}) do
        index.mark[m.id]=true
        if require("hero_rift_marks").equipped(r,m) then index.markSlots[Marks[m.id].slot]=m.id end
    end
    return index
end

local function label(kind,id)
    if not id or id==0 then return "未装配" end
    if kind=="pet" then return Pet[id].name end
    if kind=="mark" then return grades[Marks[id].quality].."·"..Book[id].nameCN end
    if kind=="power" then
        local v=Spirits.cfg.items[id]
        return Gear.palette[v.quality].name.."·"..v.nameCN
    end
    return S.byId[id].name
end

function M.compare(index,plan)
    local st=index.st
    local x=st.skills or {}
    local view={plan=plan,rows={},missing=0,matched=0}
    local function add(row)
        view.rows[#view.rows+1]=row
        if row.missing then view.missing=view.missing+1 end
        if row.match then view.matched=view.matched+1 end
    end
    for i,rune in ipairs(plan.runes) do
        local id=R.cfg.runes[rune].parent
        local current=(x.active or {})[tostring(i)]
        local now=R.equipped(st,current)
        local status=not R.open(st) and "符文未开" or R.info(st,rune)==0 and "缺符文"
        if st.actor.level<S.byId[id].level then status="未解锁" end
        add{kind="active",slot=i,id=id,rune=rune,name=R.name(rune),title="主动 "..i,
            current=now and R.name(now) or label("active",current),match=current==id and now==rune,
            missing=status~=nil,status=status}
    end
    for i,id in ipairs(plan.passives) do
        local current=(x.passive or {})[tostring(i)]
        local locked=not S.slot(st,i) or st.actor.level<S.byId[id].level
        add{kind="passive",id=id,slot=i,title="被动 "..i,name=label("passive",id),
            current=label("passive",current),match=current==id,missing=locked,status=locked and "未解锁" or nil}
    end
    local function group(kind,slot,ids,title)
        local current=index[kind.."Slots"][slot]
        local best,options=nil,{}
        for _,id in ipairs(ids) do
            local option={id=id,name=label(kind,id),match=id==current,owned=index[kind][id]}
            if option.match or not best and option.owned then best=option end
            options[#options+1]=option
        end
        local shown=best or options[1]
        add{kind=kind,slot=slot,title=title,id=shown.id,name=shown.name,current=label(kind,current),
            match=shown.match,missing=not best,options=options}
    end
    for i,id in ipairs(plan.pets) do group("pet",i,{id},"灵宠 "..i) end
    for _,row in ipairs(plan.powers) do
        group("power",row[1],row[2],Gear.slots[Spirits.slots[row[1]]].label)
    end
    for _,row in ipairs(plan.marks) do group("mark",row[1],row[2],slots[row[1]].."铭印") end
    return view
end
return M
