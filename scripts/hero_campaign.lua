-- 一关包含若干普通流程房间和一个独立首领房间。仅供新主线使用。
local config=require("hero_campaign_config")
local stage=require("hero_config_pages")(config.pages)
local M={last=config.pages[#config.pages].last}

function M.get(layer)
    local row=assert(stage(layer),"主线房间未配置")
    return row,config.patterns[row.pattern]
end

function M.count(layer)
    local _,rooms=M.get(layer)
    return #rooms
end

-- 旧客户端可能跳过了无首领的关卡。只回到第一个缺口，不改最高纪录、不补发。
function M.current(requested,cleared)
    return math.min(requested,cleared+1,M.last)
end

function M.progress(g,layer)
    if layer==g.cleared+1 then return g.room or 0 end
    return g.stage==layer and g.replayRoom or 0
end

-- 波组用于封神外观和掉落。战斗面板按房间取独立配置。
function M.plan(data,layer,boss,seed)
    local row,rooms=M.get(layer)
    local base=data.resolveLayer("main",layer)
    ---@type table<string,integer[]>
    local groups={normal={},elite={},boss={}}
    for _,id in ipairs(data.cfg.waveSets[base.theme]) do
        local pool=groups[data.cfg.waves[id].type]
        if pool then pool[#pool+1]=id end
    end
    local ids={}
    if boss then
        local id=groups.boss[1]
        -- 保留新手首领外观。
        for _,original in ipairs(base.waveIds) do
            if data.cfg.waves[original].type=="boss" then id=original;break end
        end
        ids[1]=assert(id,"缺少首领波")
    else
        local rng=require("hero_random")((seed+layer-2)%0xffffffff+1)
        local index={normal=0,elite=0}
        for i,w in ipairs(rooms) do
            -- 类型 8 的事件仍用普通战斗承接，不额外投放事件奖励。
            local roll=rng:nextInt(w[1]+w[2]+w[3])
            local kind=roll>=w[1] and roll<w[1]+w[2] and "elite" or "normal"
            local pool=groups[kind]
            assert(#pool>0,"主线主题缺少"..kind.."波")
            index[kind]=index[kind]%#pool+1
            ids[i]=pool[index[kind]]
        end
    end
    return setmetatable({combat=require("hero_campaign_combat").stage(layer),waveIds=ids,waveCount=#ids,bossRoom=boss and row.boss or nil},{__index=base})
end
return M
