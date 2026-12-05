-- 上阵技能与技能宝石的常驻属性；参数与成长曲线由调用方提供。
local M={}
local GemSlots=require('gem_slots')

function M.Calculate(run,equipment,data,balance,rules,growth)
    local result={hp=0,atk=0,def=0,acc=0,evasion=0,lifesteal=0}
    if not run or not equipment or not data or not rules or not growth or #growth==0 then return result end
    local maxSlots=rules.skillSlots
    local holes=rules.gemSlotsPerSkill
    local maxQuality=rules.maxQuality
    local current=growth[math.max(1,math.min(#growth,math.floor(tonumber(equipment.realm) or 1)))]
    local growthRate=math.max(0,math.min(1,current.gBp/growth[#growth].gBp))
    local skillWeight,gemWeight=0,0
    local unlock=data.cfg.gems.settings.unlockLayer
    local gemsEnabled=not unlock or (run.bestLayer or 0)>=unlock
    for slot=1,maxSlots do
        local skillId=(run.equip or {})[slot]
        local skill=skillId and data.skillsById[skillId]
        if skill and data.isSlotUnlocked(run,slot) then
            local quality=math.max(0,math.min(maxQuality,data.qOrder[skill.quality] or 0))
            skillWeight=skillWeight+quality/maxQuality
            if gemsEnabled then
                local validHoles=math.min(holes,GemSlots.socketCount(run.bestLayer,data.cfg.gems.settings))
                local sockets=(run.gemSlots or {})[tostring(slot)] or {}
                local seen={}
                for position=1,validHoles do
                    local gem=data.gemsById[GemSlots.gemId(sockets[position])]
                    if gem and gem.kind and not seen[gem.kind] and data.gemAppliesToSkill(gem,skill) then
                        seen[gem.kind]=true
                        gemWeight=gemWeight+math.max(0,math.min(maxQuality,data.qOrder[gem.quality] or 0))/maxQuality
                    end
                end
            end
        end
    end
    local allocation=growthRate*(rules.skillShareBp/10000*skillWeight/maxSlots
        +rules.gemShareBp/10000*gemWeight/(maxSlots*holes))
    for _,attr in ipairs({'hp','atk','def','acc','evasion','lifesteal'}) do
        local spec=balance.primary[attr] or balance.ratings[attr]
        result[attr]=math.floor(spec.skill*allocation+0.5)
    end
    return result
end

return M
