-- 仅由归墟挑战安装。宿主和效果目标分开，增援不会继承首领被动。
local data=require("hero_trinket_config")
local tags=data.tags
local H=require("hero_health")
local M={}
local function args(id) return data.trials[id].params end
local function ms(core) return math.floor(core.time*1000+.5) end
local function adjust(panel,attrs,n)
    for _,v in ipairs(attrs) do
        local k=v[1]
        panel.values[k]=(panel.values[k] or 0)+v[2]*n
    end
end
local function layers(s,id,n)
    local def=tags[id]
    local old=s.layers[id] or 0
    n=math.min(def.stacks,math.max(0,n))
    s.layers[id]=n
    if id~=70061 then adjust(s.host.heroPanel,def.attrs,n-old) end
    local a=s.host.heroPanel.values
    s.host.riftSpeed=math.max(0,1+((a[42] or 0)-s.haste)/10000)
    -- 每个状态单独形成乘区，层数只在本状态内合并。
    s.up,s.down=1,1
    for _,key in ipairs({70076,70089,70090}) do
        for _,v in ipairs(tags[key].attrs) do
            local amount=v[2]*(s.layers[key] or 0)/10000
            if v[1]==132 then s.up=s.up*(1+amount)
            elseif v[1]==133 then s.down=s.down*math.max(0,1-amount) end
        end
    end
end
local function remove(s,id)
    if s.has[id] then layers(s,id,(s.layers[id] or 0)-tags[id].remove) end
end
local function heal(m,n)
    if m.alive and m.hp>0 then
        local before=m.hp
        m.hp=math.min(m.maxHp,m.hp+math.floor(n+.5))
        if m.hp>before then m.riftAffix.arena.core:emit("onCombatEffect","regen",m) end
    end
end
local function succeed(a,t)
    if a.done then return end
    a.done="通过"
    a.core:emit("onCombatEffect","rally",a.core.player)
    a.bless=t+args(70299)[1]
    a.absorb=0
    if a.trial==70203 then adjust(a.core.run.riftPanel,{{42,a.p[6]}},-1) end
end
local function control(m,time,kind)
    local s=m.riftAffix
    if kind=="push" then return true end
    remove(s,70089)
    local a=s.arena
    if a.target==m and not a.done and kind~="root" then
        a.count=a.count+1
        if a.count>=a.p[2] then succeed(a,ms(a.core)) end
    end
    return true
end
function M.block(m,c)
    local s=m.riftAffix
    if not s then return end
    c.abyssChecked=true
    if (s.layers[70054] or 0)>0 and c.kind~="HurtDot" and c.kind~="HurtCa" and c.kind~="Mount" then
        layers(s,70054,s.layers[70054]-1)
        if s.layers[70054]==0 then s.arena.core:emit("onCombatEffect","shatter",m) end
        return true
    end
end
function M.dotApplied(m)
    local s=m.riftAffix
    if not s then return end
    remove(s,70088)
    local t=ms(s.arena.core)
    if s.has[70056] and t>=s.dotAt then
        local p=args(70056)
        s.dotAt=t+p[2]
        heal(m,(m.maxHp-m.hp)*(p[1]/10000))
    end
end
local function spawn(a,m)
    local s={arena=a,host=m,has={},next={},layers={},expiry={},control=control,
        haste=m.heroPanel.values[42] or 0,up=1,down=1,reflectAt=0,dotAt=0,regen=ms(a.core)+1000}
    m.riftAffix=s
    if m.tier~="boss" then return end
    a.boss=m
    for _,id in ipairs(a.ids) do
        local d=tags[id]
        s.has[id]=true
        if d.period>0 then
            s.next[id]=ms(a.core)+d.period
            if id>=70200 then a.trial=id;a.p=args(id);a.begin=s.next[id]
            else layers(s,id,d.layers) end
        elseif id~=70055 then adjust(m.heroPanel,d.attrs,1) end
    end
end
local function begin(a,t)
    local p,core=a.p,a.core
    a.started=true
    a.count=0
    a.drain=t+1000
    if a.trial==70200 then a.absorb=core.player.maxHp*(p[1]/10000)
    elseif a.trial==70202 then
        local live={}
        for _,m in ipairs(core.monsters) do if m.alive then live[#live+1]=m end end
        a.target=live[a.rng:nextInt(#live)+1]
    elseif a.trial==70203 then
        adjust(core.run.riftPanel,{{42,p[6]}},1)
        a.shieldAt=t+p[2]
    end
end
local function hasShield(core)
    local x=core.heroGear.art
    local p=core.player
    if (p.shield or 0)>0 or p.iceShield and p.iceShield.amount>0 then return true end
    if not x then return false end
    if x.spirit then return require("hero_spirit_proc").shielded(core,x) end
    return (x.barrier or 0)>0 and core.time<x.guard or (x.extraBarrier or 0)>0
        or (x.critShield or 0)>0 and core.time<x.ward
end
-- 考验的生命流失绕过所有护盾和普通伤害减免，不触发反伤或回血。
local function lose(core,rate)
    local v=math.min(core.player.hp,math.floor(core.player.maxHp*(-rate/10000)+.5))
    core.player.hp=core.player.hp-v
    if v>0 then core:emit("onCombatEffect","gravity",core.player) end
    core:emit("onPlayerHurt",v,"归墟考验",false)
end
local function trial(a,t)
    if not a.begin or t<a.begin then return end
    local p,id,core=a.p,a.trial,a.core
    if not a.started then begin(a,a.begin) end
    if a.lossAt and t>=a.lossAt then
        lose(core,a.loss)
        a.lossAt=nil
    end
    if a.done then return end
    local elapsed=t-a.begin
    if id==70200 or id==70203 then
        if id==70203 then
            while t>=a.shieldAt and a.shieldAt<=a.begin+p[1] do
                a.shieldAt=a.shieldAt+p[2]
                if hasShield(core) then
                    a.count=a.count+1
                    if a.count>=p[3] then succeed(a,t);return end
                end
            end
        end
        if t>=a.drain then lose(core,id==70203 and p[4] or p[2]);a.drain=a.drain+1000 end
        if id==70203 and elapsed>=p[1] then
            a.done="结束"
            adjust(core.run.riftPanel,{{42,p[6]}},-1)
        end
    elseif id==70201 then
        if a.boss.hp/a.boss.maxHp<=p[2]/10000 then succeed(a,t)
        elseif elapsed>=p[1] then
            a.done="未打断"
            a.lossAt,a.loss=t+p[6],p[4]
            local timing=require("hero_timing")
            local art=core.heroGear and core.heroGear.art
            if not (art and ((art.immune or 0)>core.time or (art.stunResist or 0)>core.time))
                and timing.stunAllowed(a.boss.heroPanel,core.run.riftPanel,function()return core.rng:float()end) then
                core.abyssStun=t/1000+timing.stunSeconds(core.player,t/1000,p[3]/1000,a.boss.heroPanel)
            end
            a.absorb=core.player.maxHp*(p[5]/10000)
        end
    elseif id==70202 and not a.target.alive then
        a.done="目标已倒下"
    elseif id==70202 and elapsed>=p[1] then
        a.done="未打断"
        a.lossAt,a.loss=t+p[5],p[4]
        a.enemyBless=t+args(70299)[1]
    end
end
local function status(a,t)
    if a.bless and t<a.bless then return "仙缘加持  "..math.ceil((a.bless-t)/1000).."秒" end
    if a.enemyBless and t<a.enemyBless then return "敌方获得加持  "..math.ceil((a.enemyBless-t)/1000).."秒" end
    if a.started and not a.done then
        local p=a.p
        if a.trial==70200 then return "精华吸收 · 还需治疗 "..math.ceil(a.absorb/a.core.player.maxHp*100).."%生命" end
        local left=math.ceil((a.begin+p[1]-t)/1000).."秒"
        if a.trial==70201 then return "末日信使 · 首领生命压至20%  "..left end
        if a.trial==70202 then
            local who=a.target==a.boss and "首领" or "守卫"..a.target.slot
            return "扬升仪式 · "..who.." 控制 "..a.count.."/"..p[2].."  "..left
        end
        return ("重力诅咒 · 持盾 %.1f/10秒  %s"):format(a.count*p[2]/1000,left)
    end
    local s=a.boss and a.boss.riftAffix
    if not s then return "" end
    local info={}
    for _,id in ipairs(a.ids) do
        local n=s.layers[id]
        if n then info[#info+1]=a.names[id].name.." "..n.."层" end
    end
    if t<s.reflectAt then info[#info+1]="反射冷却 "..math.ceil((s.reflectAt-t)/1000).."秒" end
    return table.concat(info,"   ")
end
function M.tick(core)
    local t,a=ms(core),core.abyss
    if not a.boss or not a.boss.alive or core.player.hp<=0 then return end
    local s=a.boss.riftAffix
    for _,id in ipairs(a.ids) do
        local d=tags[id]
        if id<70200 and d.period>0 then
            while t>=s.next[id] do
                s.next[id]=s.next[id]+d.period
                layers(s,id,s.layers[id]+d.layers)
            end
        end
    end
    if s.has[70055] then
        while s.expiry[1] and t>=s.expiry[1] do table.remove(s.expiry,1) end
        if s.layers[70055]~=#s.expiry then layers(s,70055,#s.expiry) end
    end
    if s.reflectAt>0 and t>=s.reflectAt then
        adjust(s.host.heroPanel,tags[70061].attrs,1)
        s.reflectAt=0
    end
    if s.has[70088] and t>=s.regen then
        heal(s.host,H.treatment(s.host.heroPanel,s.host.maxHp*(tags[70088].attrs[1][2]*s.layers[70088]/10000)))
        s.regen=s.regen+1000
    end
    trial(a,t)
    if t>=a.nextLabel then
        a.label=status(a,t)
        a.nextLabel=t+100
    end
end
local function after(a,m,n,t,c,crit)
    local s=m.riftAffix
    local direct=c.kind~="HurtDot" and c.kind~="HurtCa" and c.kind~="Mount"
    if direct then
        remove(s,70076)
        if s.has[70055] then
            if #s.expiry==tags[70055].stacks then table.remove(s.expiry,1) end
            s.expiry[#s.expiry+1]=t+args(70055)[1]
            layers(s,70055,#s.expiry)
        end
        if s.has[70090] and n/m.maxHp>=args(70090)[1]/10000 then remove(s,70090) end
        if a.player[70081] and t>=a.clearAt then
            require("hero_rift_affix").cleanse(m)
            a.clearAt=t+args(70081)[1]
        end
        if s.has[70061] and t>=s.reflectAt and crit and c.usage==2 then
            local p=args(70061)
            s.reflectAt=t+p[1]
            adjust(m.heroPanel,tags[70061].attrs,-1)
            local dmg=math.min(a.core.player.maxHp*(p[3]/10000),s.frameDamage*(p[2]/10000))
            if dmg>=.5 then a.core:emit("onCombatEffect","reflect",m) end
            a.core:applyDamage(a.core.player,math.floor(dmg+.5),"反射屏障",false,nil)
        end
    end
    if a.trial==70201 and a.started and not a.done and m==a.boss and m.hp/m.maxHp<=a.p[2]/10000 then succeed(a,t) end
end
function M.install(core,row,seed,names)
    local a={ids={},player={},core=core,names=names,nextLabel=0,clearAt=0,
        rng=require("hero_random")((seed+row.id*65537)%4294967295+1)}
    core.abyss=a
    core.riftAffixes=M
    for _,group in ipairs(row.initPass) do
        assert(group[3]==-1)
        for _,id in ipairs(group[4]) do
            if group[1]==1 and group[2]==0 then
                a.player[id]=true
                adjust(core.run.riftPanel,tags[id].attrs,1)
            else
                assert(group[1]==2 and group[2]==4 and tags[id])
                a.ids[#a.ids+1]=id
            end
        end
    end
    for _,m in ipairs(core.monsters) do spawn(a,m) end
    local damage,restore=core.applyDamage,core.healPlayer
    function core:applyDamage(m,n,source,player,enemy,crit,ctx)
        local t=ms(self)
        local s=m.riftAffix
        local up,down=1,1
        if a.bless and t<a.bless then up,down=1+args(70299)[2]/10000,1-args(70299)[3]/10000 end
        if a.enemyBless and t<a.enemyBless then up,down=1-args(70299)[3]/10000,1+args(70299)[2]/10000 end
        if player and s then
            local c=ctx or {kind=source=="荆棘" and "HurtCa" or "HurtSkill"}
            if not c.abyssChecked and M.block(m,c) then return end
            if a.started and not a.done then
                if a.target==m then up=up*(1-a.p[3]/10000)
                elseif a.trial==70200 then up=up*(1+a.p[3]/10000)
                elseif a.trial==70203 then up=up*(1+a.p[5]/10000) end
            end
            local hp=m.hp
            if n<=0 or not m.alive then return end
            local amount=math.max(1,math.floor(n*up*s.down+.5))
            damage(self,m,amount,source,player,enemy,crit,c)
            -- 超大生命下小额命中可能小于浮点数最小间隔，仍须按命中削层。
            local dealt=hp-m.hp
            if dealt==0 and hp-amount==hp then dealt=amount end
            if dealt>0 then
                s.frameDamage=(t==s.at and s.frameDamage or 0)+dealt
                s.at=t
                if m.alive then after(a,m,dealt,t,c,crit) end
            end
        else
            local attacker=enemy and enemy.riftAffix
            damage(self,m,math.floor(n*down*(attacker and attacker.up or 1)+.5),source,player,enemy,crit,ctx)
            if attacker and attacker.has[70090] and n>0 then
                local actor={panel=enemy.heroPanel,hp=enemy.hp,absorbs={}}
                H.actionHeal(actor,{panel=self.run.riftPanel},{},t,"HurtSkill")
                enemy.hp=actor.hp
            end
        end
    end
    function core:absorbHealing(amount)
        if a.absorb and a.absorb>0 and amount>0 then
            local n=math.min(a.absorb,amount)
            a.absorb=a.absorb-n
            amount=amount-n
            if a.absorb<=0 and a.trial==70200 then succeed(a,ms(self)) end
        end
        return amount
    end
    function core:healPlayer(amount,...)
        return restore(self,self:absorbHealing(amount),...)
    end
end
function M.reinforce(core,m) spawn(core.abyss,m) end
return M
