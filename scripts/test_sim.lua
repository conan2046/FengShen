-- ============================================================================
-- test_sim.lua  无画面战斗模拟验证（设计文档 18.17）
-- 用法：作为入口直接跑（引擎 headless），验证波次推进/击杀/掉落/通关链路
-- ============================================================================
local GD = require("gamedata")
local Battle = require("battle")

function Start()
    GD.LoadAll()
    GD.LoadSaves()

    -- 技能构筑回归：20技能、6槽、目标品质池、重复装备保护。
    assert(#GD.cfg.skills.list == 20, "技能首版应为20个")
    assert(GD.skillSlotCount() == 6, "角色应有6个技能槽")
    assert(GD.skillPoolByQuality.q8 and #GD.skillPoolByQuality.q8 > 0, "Q8必须有技能池")
    assert(GD.atkSpeed(500) > GD.atkSpeed(50), "速度必须提高出手频率")
    assert(#GD.attrList == 12, "战斗属性应包含5个策略属性")
    assert(GD.effectRate(300) > 0 and GD.controlResistRate(300) > 0, "效果命中/控制抵抗公式必须生效")
    assert(GD.lifestealRate(300) > 0 and GD.comboRate(300) > 0 and GD.counterRate(300) > 0,
        "吸血/连击/反击公式必须生效")

    local testRun = {
        bestLayer = 240, bag = {}, equip = GD.defaultEquip(), locked = {}, dex = {},
        alloc = {}, free = 0,
    }
    GD.addSkillToBag(testRun, "sk_slash")
    assert(GD.equipSkill(testRun, "sk_slash", 1), "首次装备应成功")
    GD.addSkillToBag(testRun, "sk_slash")
    local bagBeforeDuplicate = #testRun.bag
    assert(not GD.equipSkill(testRun, "sk_slash", 2), "同技能不可重复装备")
    assert(#testRun.bag == bagBeforeDuplicate, "重复装备失败不得吞技能书")

    for _ = 1, 3 do GD.addSkillToBag(testRun, "sk_god") end
    local synthRng = { range = function(_, a) return a end }
    local synthOk, consumed, produced = GD.batchSynthesize(testRun, "q7", synthRng, true)
    assert(synthOk and consumed == 3 and produced[1] == "sk_samsara", "Q7合成必须稳定产出Q8技能")

    -- 品质上限：掉落/直接产出不得越过 QualityUnlock。
    local qualityRun = { bestLayer = 1, bag = {}, dex = {}, free = 0, alloc = {} }
    assert(not GD.itemQualityAllowed(qualityRun, 2001), "第1层不得产出Q3道具")
    assert(GD.itemQualityAllowed(qualityRun, 2002), "第1层允许产出Q1道具")
    local blockedGrant = {}
    local firstRng = { range = function(_, a) return a end }
    GD.grantItem(qualityRun, 2001, 1, firstRng, 0, blockedGrant)
    assert(#blockedGrant == 0 and #qualityRun.bag == 0, "越级品质道具不得落地")

    -- Buff 通用字段：百分比、控制、作用域、持续回合与 Maxlayer 叠层上限均由表驱动。
    local buffRun = { bestLayer = 1, bag = {}, dex = {}, free = 0, alloc = {} }
    GD.applyItemBuff(buffRun, 203, 2)
    GD.applyItemBuff(buffRun, 203, 2)
    GD.applyItemBuff(buffRun, 301, 1)
    local _, pct, controls = GD.buffModifiers(buffRun)
    assert(buffRun.buffState[203].stacks == 3 and math.abs(pct.def - 0.3) < 0.0001,
        "百分比 Buff 必须按层数叠加且受 Maxlayer 限制")
    assert(buffRun.buffState[203].remaining == 4 and controls[301],
        "控制 Buff 与 Param2 持续回合必须可读")
    assert(GD.hasBuff(buffRun, GD.cfg.types.buff.stun), "眩晕 Buff 必须进入通用控制查询")
    assert(#GD.activeSustainEffects(buffRun) == 0, "未配置持续特效时不得伪造特效数据")
    GD.advanceBuffs(buffRun)
    assert(buffRun.buffState[203].remaining == 3, "本场 Buff 每轮应递减持续回合")

    -- 掉落开启条件：过滤后再计算单抽权重/独立掉落。
    local lowDropRun = { layer = 9, bestLayer = 9, bag = {}, dex = {}, free = 0, alloc = {} }
    local lowDrops = GD.rollDropBox(firstRng, lowDropRun, 1002, 0)
    assert(#lowDrops == 1 and lowDrops[1].itemId == 2015,
        "未到10层时，DropUnlock=1;10 的条目不得进入掉落池")
    local highDropRun = { layer = 10, bestLayer = 10, bag = {}, dex = {}, free = 0, alloc = {} }
    local highDrops = GD.rollDropBox(firstRng, highDropRun, 1002, 0)
    assert(#highDrops == 2 and highDrops[1].itemId == 2001 and highDrops[2].itemId == 2002,
        "到达10层后，受限的独立掉落和单抽条目都应进入掉落池")

    local run = GD.session.run
    print("[SIM] 初始层=" .. run.layer .. " 自由点=" .. run.free)

    -- 战斗中增加生命：只提高上限，不赠送当前生命；治疗可恢复到新上限。
    local hpAllocBefore = run.alloc.hp or 0
    local hpBattle = Battle.new(run)
    hpBattle:applyPassives()
    hpBattle:setup()
    local oldMaxHp = hpBattle.player.maxHp
    local oldCurrentHp = hpBattle.player.hp
    run.alloc.hp = hpAllocBefore + 1
    hpBattle:applyPassives()
    assert(hpBattle.player.maxHp > oldMaxHp, "战斗中加生命应立即提高最大生命")
    assert(hpBattle.player.hp == oldCurrentHp, "提高最大生命不应直接恢复当前生命")
    hpBattle:doCastEffects(1, assert(GD.skillsById.sk_heal), nil, hpBattle.wave)
    assert(hpBattle.player.hp > oldMaxHp, "治疗应能恢复到加点后的新生命上限")
    assert(hpBattle.player.hp <= hpBattle.player.maxHp, "治疗不得超过当前最大生命")
    run.alloc.hp = hpAllocBefore
    hpBattle:applyPassives()
    assert(hpBattle.player.maxHp == oldMaxHp, "撤销生命加点后应恢复原生命上限")
    assert(hpBattle.player.hp == oldMaxHp, "生命超过降低后的上限时应被截断")

    local b = Battle.new(run)
    b:applyPassives()

    -- 模拟 1：默认加点，跑 30s，应有击杀/掉血
    local simT = 0
    local dt = 1 / 30
    local maxIter = 30 * 30 * 2
    while simT < 30 and maxIter > 0 and run.kills < 3 do
        b:Update(dt); simT = simT + dt; maxIter = maxIter - 1
    end
    print("[SIM] 30s: 波=" .. b.wave .. " 击杀=" .. run.kills .. " 玩家HP=" .. b.player.hp .. "/" .. b.player.maxHp)
    assert(run.kills >= 1, "应有击杀")

    -- 模拟 2：重分配大量属性（验证加点收益与通关推进）
    for _, a in ipairs(GD.attrList) do run.alloc[a.id] = 0 end
    run.free = run.free + 300   -- 注入测试点数
    run.alloc.atk = run.free - 40
    run.alloc.hp = 20
    run.alloc.def = 20
    run.free = 0
    run.equip = { "sk_slash", "sk_flame", "", "", "", "" }
    b = Battle.new(run)
    b:applyPassives()
    local layerStart = run.layer
    simT = 0
    while simT < 600 and run.layer == layerStart and b.state ~= "dead" do
        b:Update(dt); simT = simT + dt
    end
    print("[SIM] 高攻模拟: 耗时=" .. string.format("%.1f", simT) .. "s 波=" .. b.wave ..
          " 层=" .. run.layer .. " 击杀=" .. run.kills .. " 状态=" .. b.state ..
          " 背包=" .. #run.bag .. " 自由点=" .. run.free)
    local wc = GD.resolveLayer("main", 1).waveCount
    assert(run.kills >= wc * 2, "推进应足够深")

    -- 模拟 3：存档往返
    GD.SaveNow()
    local st2 = GD.main
    print("[SIM] 存档: bestLayer=" .. st2.bestLayer .. " bag=" .. #st2.bag .. " free=" .. run.free)
    assert(st2.bestLayer >= 1)

    print("[SIM] PASS")
    engine:Exit()
end

function Stop() end
