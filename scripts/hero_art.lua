-- 资源名作为图集帧标识。配置编号与封神存档里的装备实例编号分开。
local config=require("hero_art_config")
local lookup=require("hero_config_pages")(config.pages)
---@type table<string,table<number,table<number,integer>>>
local legacy=require("hero_legacy_art_config")
local root="image/hero_equipment/"
local M={}
local kinds={weapon="weapon",chest="weapon",helmet="helmet",gloves="helmet",shoulder="helmet",
    boots="helmet",bracer="glove",legs="glove",amulet="belt",belt="belt",charm="amulet",ring="amulet",wing="wing"}
local fallback={weapon="weapon_02",chest="chest_03",helmet="helmet_10",boots="boots_23",
    gloves="gloves_15",bracer="bracer_11",legs="legs_09",shoulder="shoulder_16",
    amulet="amulet_01",belt="belt_10",charm="charm_02",ring="ring_02",wing="wing"}

local spiritRequested=false
function M.icon(slot,configId)
    -- 器灵表直接引用封神装备帧。未进入装备常用页的款式只在首次显示时加载。
    local key=type(configId)=="string" and configId or type(configId)=="number" and lookup(configId)
    if not key or key:match("^(%a+)_")~=slot then key=fallback[slot] end
    if key and key:find("_spirit_",1,true) then
        if not spiritRequested and cache and cache.DownloadResources then
            spiritRequested=true
            require("ui_atlas_images").prefetch({"hero_spirit"})
        end
        return "atlas:hero_spirit:"..key
    end
    return key and root..key..".png"
end

-- 未迁移的装备按当前武将外观表取图。实例尾号仅在同档候选中选款，不作配置编号。
function M.itemIcon(item)
    local id=item.configId
    ---@type table<number,integer>|nil
    local pool=legacy[item.slot] and legacy[item.slot][item.quality]
    if not id and pool then
        local serial=tonumber(tostring(item.id):match("^eq(%d+)$")) or 0
        id=pool[1+serial%#pool]
    end
    return M.icon(item.slot,id)
end

function M.frame(slot,quality)
    local kind=kinds[slot]
    if not kind then return end
    local q=tonumber(quality) or 0
    if kind=="wing" and q~=1 and q~=3 and q~=4 and q~=5 and q~=6 then q=1 end
    local prefix=config.prefixes[q] or config.prefixes[0]
    local m=({glove=13,amulet=12,belt=13})[kind] or 19
    return {backgroundImage=root..prefix..kind..".png",backgroundFit="sliced",
        backgroundSlice={m,m,m,m}}
end
return M
