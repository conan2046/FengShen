-- 装备栏强化候选配置与纯计算；与装备品质、基础属性和随机词条无关。
local M={maxLevel=500}
local scale={hp=25,atk=3,def=1}
local cumulative={[0]=0}
for level=1,M.maxLevel do
    cumulative[level]=cumulative[level-1]+math.max(1,math.floor(1.012^(level-1)))
end

function M.Cost(level)
    if level<100 then return 1 elseif level<200 then return 2 elseif level<300 then return 4
    elseif level<400 then return 7 else return 12 end
end

function M.TotalCost(level)
    local total=0
    for n=0,level-1 do total=total+M.Cost(n) end
    return total
end

function M.Bonus(slot,level,balance,slots)
    local current=math.max(0,math.min(M.maxLevel,math.floor(level or 0)))
    local points=cumulative[current]
    local result={hp=0,atk=0,def=0}
    for key,multiplier in pairs(scale) do
        if (slot[key..'WeightBp'] or 0)>0 then result[key]=points*multiplier end
    end
    if not balance then return result end

    -- 先保留首石对照的 +1～+30。后段沿既有累计成长节奏对齐新满级预算。
    if current>30 then
        local progress=((points-cumulative[30])/(cumulative[M.maxLevel]-cumulative[30]))^1.25
        for key,multiplier in pairs(scale) do
            if (slot[key..'WeightBp'] or 0)>0 then
                local count, position = 0, 0
                for _,row in ipairs(slots) do
                    if (row[key..'WeightBp'] or 0)>0 then
                        count=count+1
                        if row.id==slot.id then position=count end
                    end
                end
                local total=balance.primary[key].enhancement
                local terminal=math.floor(total*position/count)-math.floor(total*(position-1)/count)
                local early=cumulative[30]*multiplier
                result[key]=math.floor(early+(terminal-early)*progress+0.5)
            end
        end
    end
    for key,value in pairs(balance.SpecialEnhancement(slot.id,current,M.maxLevel)) do result[key]=value end
    return result
end

return M
