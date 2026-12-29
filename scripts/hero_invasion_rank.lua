-- 常驻历史榜，保留原存储键和伤害编码。
return require("hero_best_rank")("invasion_best","invasion_damage","天魔入侵历史最高",function(v)
    local best=0
    for _,n in pairs(v.p.records) do best=math.max(best,n) end
    return best
end)
