-- 只读展示适配。待处理和穿戴共用同一件装备的编号、属性和外观。
local cfg=require("hero_gear_view_config")
local attrs=require("hero_attributes")
local art=require("hero_art")
local gear=require("hero_gear")
local save=require("hero_resource_save")
local GD=require("gamedata")
local M={}
local order={}
for i,def in ipairs(require("hero_stats_config").attributes) do order[def.atrType]=i end
function M.itemView(item)
    local spec=assert(gear.item(item.configId))
    return {id=item.id,configId=item.configId,level=item.level,slot=spec.slot,
        quality=spec.quality,attrs=item.attrs}
end

function M.state(snapshot)
    local st=snapshot or save.read(GD.main)
    if not st or not st.gear then return end
    local model={source=st,pets=GD.main.pets,items={},equipped={},pending={}}
    for key,v in pairs(st.gear.worn) do
        table.insert(model.items,M.itemView(v))
        model.equipped[key]=v.id
    end
    for _,v in ipairs(st.gear.pending) do
        local item=M.itemView(v)
        table.insert(model.pending,item)
        table.insert(model.items,item)
    end
    return model
end

function M.card(item,state)
    if not item then return end
    local slot,palette=cfg.slots[item.slot],cfg.palette[item.quality]
    local name=palette.prefix..slot.suffix
    if item.quality==0 and item.slot=="weapon" then name="练武兵刃" end
    local view={name=name,slotName=slot.label,quality=item.quality,palette=palette,qualityName=palette.name,
        icon=art.itemIcon(item),level=item.level,rows={},values={}}
    local worn=state and state.gear.worn[item.slot]
    if worn and worn.id==item.id and state.gear.gems then
        local gems=require("hero_gems")
        local spec=gems.bySlot[item.slot]
        if spec then
            for pos=1,3 do
                local id=gems.current(state,spec,pos)
                if id>0 then
                    view.gems=view.gems or {}
                    view.gems[#view.gems+1]=id
                end
            end
        end
    end
    local sorted={table.unpack(item.attrs)}
    table.sort(sorted,function(a,b)return order[a[1]]<order[b[1]] end)
    for _,v in ipairs(sorted) do
        local def=attrs.definition(v[1])
        local extra=def.type~=0
        local display=tostring(v[2])
        if def.viewType==1 then
            display=string.format(v[2]%100==0 and "%.0f%%" or "%.2f%%",v[2]/100)
        end
        table.insert(view.rows,{key=def.key,name=def.nameCN,value=v[2],display=display,
            extra=extra,firstExtra=extra and not view.hasExtra})
        view.values[def.key]=v[2]
        if extra then view.hasExtra=true end
    end
    return view
end

function M.delta(model,id)
    return gear.compare(model.source,id,model.pets).delta
end

function M.change(action,id,oldId,core)
    local battle=require("hero_gear_battle")
    local ok,result=battle.change({action=action,id=id,oldId=oldId})
    if ok then battle.equipmentChanged(core,action) end
    return ok,result
end

return M
