-- 在独立房间的实际命中、眩晕和创伤状态上判定。每局重新建立计时器。
local C=require("hero_tower_config")
local A=require("hero_attributes")
return function(st,petState,v)
    local f=v.f
    local panel=require("hero_gear").panel(st,nil,nil,nil,petState)
    for i,t in ipairs(C.talents) do
        local bp=(v.p.points[tostring(i)] or 0)*t.gainBP
        local n=panel.values[t.attr]
        -- 塔内天赋是局内三维来源，灵宠与召唤物也从加成后的基数继承。
        local key=A.definition(t.attr).key
        panel.base[key]=math.floor(panel.base[key]*(10000+bp)/10000+.5)
        panel.values[t.attr]=math.floor(n*(10000+bp)/10000+.5)
    end
    local id=1000+f.id
    local role={kind=4,attrs={{4,f.attack,0},{5,f.defense,0},{6,f.hp,0},
        {68,1000,0},{70,15000,0},{7,10000,0},{43,200,0}}}
    local a={roles={[id]=role},panel=panel,seconds=C.seconds,scale={10000,10000,10000},
        bossGoal=true,bossSrc=f.spine,bossName=f.name}
    local charge=f.rule=="charge" or f.rule=="storm" or f.rule=="expose"
    local heal=f.rule=="heal" or f.rule=="mirror"
    local due,casting,exposed,feedback
    function a.setup(view)
        local core,r=view.core,view.report
        core.towerFx={shields=f.shields}
        r.shields,r.interrupts,r.heals,r.prevented,r.heavy,r.broken= f.shields,0,0,0,0,0
        r.status=f.shields>0 and "护盾 ×"..f.shields or "守将接近"
        local damage=core.applyDamage
        function core:applyDamage(target,n,name,fromHero,src,crit,context)
            if target==self.monsters[1] and target.alive and n>0 then
                if r.shields>0 then
                    r.shields=r.shields-1
                    self.towerFx.shields=r.shields
                    r.broken=r.broken+1
                    if r.shields==0 then
                        exposed=self.time+C.exposedMs/1000
                        self.towerFx.exposed=exposed
                        self:emit("onCombatEffect","shatter",target)
                        r.status="破盾 · 伤害提升"
                    else r.status="护盾 ×"..r.shields end
                    return
                elseif exposed and self.time<exposed then
                    n=math.floor(n*(10000+C.bonusBP)/10000+.5)
                end
            end
            return damage(self,target,n,name,fromHero,src,crit,context)
        end
    end
    function a.tick(view)
        local core,r=view.core,view.report
        local t,m=core.time,core.monsters[1]
        if not m.alive or r.shields>0 then return end
        if exposed and t<exposed then
            r.status=(feedback or "破盾").." · 易伤 "..math.ceil(exposed-t).."秒"
            return
        end
        if not charge and not heal then r.status="护盾已破";return end
        if not due then
            due=t+(heal and C.periodMs or C.chargeMs)/1000
            casting=charge
            core.towerFx.casting=casting and due or nil
        end
        if casting and (m.heroStun or 0)>t then
            r.interrupts=r.interrupts+1
            core:emit("onCombatEffect","shatter",m)
            feedback="打断成功"
        elseif t>=due and casting then
            if view.rt:monsterSpecialStrike(m,C.heavyBP/10000) then r.heavy=r.heavy+1 end
            feedback="重击结束"
        elseif t>=due and heal then
            local amount=math.min(m.maxHp-m.hp,math.ceil(m.maxHp*C.healBP/10000))
            if m.heroWound then
                r.prevented=r.prevented+1
                core:emit("onCombatEffect","wound",m)
                r.status="创伤 · 回血已阻止"
            else
                m.hp=m.hp+amount
                if amount>0 then
                    r.heals=r.heals+1
                    core:emit("onCombatEffect","regen",m)
                end
                r.status="守将恢复 "..amount.." 生命"
            end
            due=t+C.periodMs/1000
            return
        elseif t>=due then
            casting=true
            due=t+C.chargeMs/1000
            core.towerFx.casting=due
            r.status="开始蓄力"
            return
        else
            if not heal or due-t<C.periodMs/1000-1.5 or r.status=="守将接近" then
                r.status=(casting and "重击蓄力 " or heal and "下次回血 " or "下次蓄力 ")..math.ceil(due-t).."秒"
            end
            return
        end
        casting=false
        exposed=t+C.exposedMs/1000
        core.towerFx.casting=nil
        core.towerFx.exposed=exposed
        due=exposed+C.periodMs/1000
        r.status=feedback.." · 易伤"
    end
    function a.run(fight)
        return fight(1,{name=f.name},{id},function()return 0 end)
    end
    return a
end
