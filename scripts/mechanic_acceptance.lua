local GD = require("gamedata")
local Battle = require("battle")

function Start()
    GD.LoadAll()
    GD.LoadSaves()
    assert(GD.slotUnlockLayer(1) == 6, "前5层必须没有技能槽")
    assert(#GD.attrList == 12, "战斗属性应包含5个策略属性")
    assert(GD.effectRate(300) > 0 and GD.controlResistRate(300) > 0, "效果命中/控制抵抗公式必须生效")
    assert(GD.lifestealRate(300) > 0 and GD.comboRate(300) > 0 and GD.counterRate(300) > 0,
        "吸血/连击/反击公式必须生效")

    local run = {
        layer = 1, bestLayer = 1, bestWave = 0, free = 0, bag = {}, locked = {}, dex = {}, kills = 0,
        alloc = { hp = 0, atk = 0, def = 0, spd = 0, crit = 0, acc = 1000, evasion = 0,
            effectHit = 1000, controlResist = 1000, lifesteal = 1000, combo = 1000, counter = 1000 },
        equip = { "sk_storm", "sk_wind", "sk_breaker", "", "", "" }, simSeed = 7,
    }
    local b = Battle.new(run)
    b:applyPassives(); b:setup(); b:startNextWave()
    b.rng.float = function() return 0.1 end
    local m = b.monsters[1]
    m.hp = 1000000000; m.maxHp = m.hp
    b:doCastEffects(1, GD.skillsById.sk_storm, nil, b.wave)
    assert((m.stunRounds or 0) > 0, "技能眩晕必须写入目标状态")
    b:doCastEffects(2, GD.skillsById.sk_wind, nil, b.wave)
    assert((m.confuseRounds or 0) > 0, "技能混乱必须写入目标状态")
    b:doCastEffects(3, GD.skillsById.sk_breaker, nil, b.wave)
    assert((m.accDebuff or 0) > 0 and (m.accDebuffRounds or 0) > 0, "技能降命中必须生效")
    b:rebuildTurnQueue()
    local playerActions = 0
    for _, unit in ipairs(b.turnQueue) do if unit.__isPlayer then playerActions = playerActions + 1 end end
    assert(playerActions >= 2, "连击属性达到阈值后必须增加行动次数")
    local monsterHp = m.hp
    b:applyDamage(b.player, 1, "验收攻击", false, m)
    assert(m.hp < monsterHp, "反击属性达到阈值后必须反击")
    local hp = b.player.hp
    b:healFromDamage(100, b:playerStats(), 0)
    assert(b.player.hp > hp, "吸血属性达到阈值后必须恢复生命")
    print("[MECHANIC] PASS control/stun/confuse/accuracy-down/combo/counter/lifesteal")
    engine:Exit()
end

function Stop() end
