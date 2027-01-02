-- 分层首领共用正式战场和累计伤害阈值。外层玩法各自发放战斗凭据与奖励。
local c=require("hero_invasion_config")
local M={}
local function uint(n)
    assert(math.type(n)=="integer" and n>=0,"首领伤害无效")
    return n
end
function M.bars(tiers,damage)
    uint(damage)
    local low,high=0,#tiers
    while low<high do
        local mid=(low+high+1)//2
        if damage>=tiers[mid].hp then low=mid else high=mid-1 end
    end
    return low
end
function M.run(st,b,seconds,play,pets,attach)
    local tiers=c.tiers[b.template or b.id]
    local limit=tiers[#tiers].hp
    local damage,n=0,0
    local activity={pets=pets,roles={[b.id]={kind=4,attrs=c.attrs[b.template or b.id]}},seconds=seconds,
        scale={10000,10000,10000},bossSrc=b.spine,bossName=b.name}
    local atk,def
    local function update(m)
        local row=tiers[n+1]
        if not row then m.hp=0;return end
        local values=m.heroPanel.values
        values[4]=math.max(1,math.floor(atk*1.0*tonumber(row.attack)/10000+.5))
        values[5]=math.floor(def*1.0*row.defense/10000+.5)
        m.atk,m.def=values[4],values[5]
        m.maxHp=row.hp-(n>0 and tiers[n].hp or 0)
        m.hp=row.hp-damage
    end
    function activity.initMonster(m)
        atk,def=m.atk,m.def
        update(m)
    end
    function activity.hurt(m,amount,r,core)
        if amount<=0 then return end
        damage=damage+math.min(uint(amount),limit-damage)
        local before=n
        n=M.bars(tiers,damage)
        if core and core.invasion then core.invasion:credit(before,n,damage) end
        if n~=before then
            update(m)
            if core and tiers[n+1] then core:emit("onCombatEffect","phase",m) end
        end
        r.damage,r.boxes=damage,n
    end
    function activity.run(fight,r)
        r.damage,r.boxes,r.total=0,0,#tiers
        return fight(1,{name=b.name},{b.id},function()return 0 end)
    end
    attach(activity,b,tiers)
    local _,_,_,report=require("hero_rift_rooms").run(st,b,st.random.gear,nil,play,nil,nil,activity)
    return damage,report
end
return M
