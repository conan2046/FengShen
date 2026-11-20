-- 本地一次性验收入口：正式 Battle + GameData，禁用存档与榜单外部写入。
local GD = require("gamedata")
local Battle = require("battle")

local function freshRun(layer, free)
    local alloc = {}
    for _, attr in ipairs(GD.attrList) do alloc[attr.id] = 0 end
    return {mode = "main", layer = layer, bestLayer = math.max(layer, 50), bestWave = 0,
            startWave = 1, free = free or 0, alloc = alloc, bag = {},
            equip = GD.defaultEquip(), locked = {}, dex = {}, kills = 0, simSeed = 12345}
end

local function advanceUntil(battle, predicate, maxFrames)
    for _ = 1, maxFrames do
        battle:Update(1 / 30)
        if predicate() then return true end
    end
    return false
end

function Start()
    GD.LoadAll()
    GD.SaveNow = function() end
    GD.UploadRank = function() end
    assert(GD.resolveLayer("main", 1).waveCount == 4)
    assert(GD.resolveLayer("main", 2).waveCount == 9)
    assert(GD.resolveLayer("main", 3).waveCount == 16)
    assert(GD.resolveLayer("main", 4).waveCount == 20)
    assert(GD.resolveLayer("main", 100001).waveCount == 20)
    for floor = 1, 3 do
        local layer = GD.resolveLayer("main", floor)
        for wave, id in ipairs(layer.waveIds) do
            local definition = GD.cfg.waves[id] --[[@as table<string, any>]]
            if wave == layer.waveCount then
                assert(definition.type == "boss" and definition.drop == 1002, "首层首领波或掉落不符")
            else
                assert(definition.type == "normal" and not definition.drop, "主线前三层普通波不应增加掉落")
            end
        end
    end
    local regular = GD.resolveLayer("main", 4)
    for slot, kind in pairs({[5] = "elite", [10] = "elite", [15] = "strong", [20] = "boss"}) do
        assert(GD.cfg.waves[regular.waveIds[slot]].type == kind, "常规层特殊波位置不符")
    end

    -- 指定层覆写走同一个运行时解析器，移除后不影响正式表。
    local fixtureLayer = 51
    for _, rule in ipairs(GD.cfg.layers.main.tune) do
        fixtureLayer = math.max(fixtureLayer, rule.startLayer + 1)
    end
    table.insert(GD.cfg.layers.main.tune, {
        startLayer = fixtureLayer, endLayer = fixtureLayer, themeCodes = {"t_normal"},
        waveCount = 3, wavePick = "normal", waveSwap = {{2, 21}}, add = {hp = 1000},
    })
    local base = GD.resolveLayer("main", fixtureLayer - 1).add.hp
    local tuned = GD.resolveLayer("main", fixtureLayer)
    assert(tuned.waveCount == 3 and tuned.waveIds[2] == 21)
    assert(tuned.add.hp > base)
    table.remove(GD.cfg.layers.main.tune)
    GD.LoadAll() -- 清掉单层缓存

    local early = freshRun(1, 0)
    early.bestLayer = 1
    GD.main = {curLayer = 1, bestLayer = 1, bestWave = 0, totalFree = 0,
               alloc = early.alloc, bag = early.bag, equip = early.equip,
               locked = early.locked, dex = early.dex}
    GD.session.mode, GD.session.run = "main", early
    local earlyBattle = Battle.new(early)
    earlyBattle:applyPassives()
    local earlyDrops = 0
    earlyBattle.events.onDrop = function(_, count) earlyDrops = earlyDrops + count end
    assert(not GD.hasEquipableSkill(early), "没有技能书时不应提示装备")
    assert(advanceUntil(earlyBattle, function() return earlyDrops > 0 end, 60000), "第1层首领未掉落")
    assert(earlyDrops == 1 and #early.bag == 0 and early.equip[1] ~= "",
        "第1层首领技能书应自动装备到空槽")
    assert(not early.skillBagUnread, "自动上阵不应产生背包红点")
    local nextSkill = early.equip[1] == "sk_slash" and "sk_flame" or "sk_slash"
    assert(GD.gainSkillBook(early, nextSkill) and #early.bag == 1 and early.skillBagUnread,
        "没有已解锁空槽时新技能书应进入背包并提示")
    assert(GD.unequipSkill(early, 1), "手动卸下技能失败")
    GD.ApplyAutoBuild(early, "attack_cycle")
    assert(early.equip[1] == "", "自动构筑不能立即装回手动卸下的技能")

    local lockedRun = freshRun(1, 0)
    lockedRun.bestLayer = 1
    assert(GD.addSkillToBag(lockedRun, "sk_slash"))
    assert(GD.isSlotUnlocked(lockedRun, 1), "第1层应解锁第1个技能槽")
    assert(not GD.equipSkill(lockedRun, "sk_slash", 2), "未解锁技能槽可提前装备")
    assert(GD.equipSkill(lockedRun, "sk_slash", 1), "第1层应能装备技能")
    for slot, layer in ipairs({1, 5, 10, 15, 20, 25, 30}) do
        assert(GD.slotUnlockLayer(slot) == layer, "技能槽解锁层配置不符")
        assert(GD.isSlotUnlocked({bestLayer = layer}, slot), "达到指定层数应解锁技能槽")
        if layer > 1 then
            assert(not GD.isSlotUnlocked({bestLayer = layer - 1}, slot), "技能槽提前解锁")
        end
    end
    local run = freshRun(1, 0)
    GD.main = {curLayer = 1, bestLayer = 50, bestWave = 0, totalFree = 0,
               alloc = run.alloc, bag = run.bag, equip = run.equip, locked = run.locked, dex = run.dex}
    GD.session.mode, GD.session.run = "main", run
    assert(GD.addSkillToBag(run, "sk_slash"))
    assert(GD.addSkillToBag(run, "sk_flame"))
    assert(GD.equipSkill(run, "sk_slash", 1))
    assert(GD.equipSkill(run, "sk_flame", 2))
    assert(run.equip[1] == "sk_slash" and run.equip[2] == "sk_flame")
    local b = Battle.new(run)
    b:applyPassives()
    local skills, waves = 0, 0
    b.events.onSkillCast = function() skills = skills + 1 end
    b.events.onWave = function() waves = waves + 1 end
    assert(advanceUntil(b, function() return run.kills >= 1 end, 12000), "第1层没有真实击杀")
    local earned = run.free
    assert(earned == run.killRewardAttrPoints, "击杀点数统计与实际奖励不一致")
    local oldAtk = b:playerStats().atk
    run.alloc.atk = earned
    run.free = 0
    assert(b:playerStats().atk > oldAtk, "加点未即时影响战斗属性")
    assert(advanceUntil(b, function() return run.layer >= 2 or b.state == "dead" end, 40000), "第1层未结束")
    assert(run.layer == 2 and b.state ~= "dead", "第1层未正常升层")
    assert(waves == 4 and skills > 0, "波数或技能触发未达到预期")
    print(string.format("[RULE_SMOKE] combat PASS kills=%d earned=%d spent=%d skills=%d waves=%d layer=%d",
        run.kills, earned, run.alloc.atk, skills, waves, run.layer))

    local retained = GD.KillRewardAttrPoints("normal")
    local hard = freshRun(50, retained)
    GD.main.curLayer, GD.main.bestLayer, GD.main.totalFree = 50, 50, retained
    GD.main.alloc, GD.main.bag, GD.main.equip, GD.main.locked, GD.main.dex =
        hard.alloc, hard.bag, hard.equip, hard.locked, hard.dex
    GD.session.run = hard
    local hb = Battle.new(hard)
    hb:applyPassives()
    assert(advanceUntil(hb, function() return hb.state == "dead" end, 40000), "弱构筑在第50层未战败")
    GD.main.totalFree = GD.allocUsed(hard) + hard.free
    local retry = GD.RestartCurrentRun()
    assert(retry.layer == 50 and retry.startWave == 1 and retry.free == hard.free,
        "死亡后未回当前层第1波或点数未保留")
    print(string.format("[RULE_SMOKE] retry PASS layer=%d free=%d wave=%d", retry.layer, retry.free, retry.startWave))
    print("[RULE_SMOKE] PASS")
end

function Stop() end
