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
local function itemView(item)
    local spec=assert(gear.item(item.configId))
    return {id=item.id,configId=item.configId,level=item.level,slot=spec.slot,
        quality=spec.quality,attrs=item.attrs}
end

function M.state()
    local st=save.read(GD.main)
    if not st or not st.gear then return end
    local model={source=st,items={},equipped={},pending={}}
    for key,v in pairs(st.gear.worn) do
        table.insert(model.items,itemView(v))
        model.equipped[key]=v.id
    end
    for _,v in ipairs(st.gear.pending) do
        local item=itemView(v)
        table.insert(model.pending,item)
        table.insert(model.items,item)
    end
    return model
end

function M.card(item)
    if not item then return end
    local slot,palette=cfg.slots[item.slot],cfg.palette[item.quality]
    local name=palette.prefix..slot.suffix
    if item.quality==0 and item.slot=="weapon" then name="练武兵刃" end
    local view={name=name,slotName=slot.label,quality=item.quality,palette=palette,qualityName=palette.name,
        icon=art.itemIcon(item),level=item.level,rows={},values={}}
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
    return gear.compare(model.source,id).delta
end

function M.change(action,id,oldId)
    local ok,receipt=require("hero_gear_battle").change({action=action,id=id,oldId=oldId})
    if not ok then return false,receipt end
    local message=action=="dismantle" and "已分解" or (action=="equip" and "已穿戴" or "已替换")
    if receipt.gained>0 then
        local rules=require("hero_resources_config").rules
        message=message.."，"..require("hero_resources").item(rules.crystalItemId).nameCN.." +"..receipt.gained
    end
    return true,message
end

return M
