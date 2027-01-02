-- 镇妖组合机制，破阵依序换招，问心半血换招。每层独立作战。
local C=require("hero_tower_config")
local names=require("hero_tower_signs").names
return function(st,petState,v)
    local f=v.f
    local panel=require("hero_gear").towerPanel(st,f.cap,petState)
    local id=1000+f.id
    -- 按本次挑战的场次折算生命，跨日续局不重复减免，配置和首通进度不变。
    local round=f.floor-v.p.run.start+1
    local hp=(f.hp*(C.openingHpPct[round] or 100)*v.guardPct+5000)//10000
    local attack=(f.attack*v.guardPct+50)//100
    local role={kind=4,attrs={{4,attack,0},{5,f.defense,0},{6,hp,0},
        {68,1000,0},{70,15000,0},{7,10000,0},{43,200,0}}}
    local a={roles={[id]=role},panel=panel,seconds=C.seconds,scale={10000,10000,10000},
        bossGoal=true,bossSrc=f.spine,bossName=f.name}
    local phase,at,due,second=0,0,{},nil
    local function switch(core,r,index)
        phase,at,due=index,core.time,{}
        local fx=core.towerFx
        fx.casting=nil
        local function add(k)
            if not k or k==0 then return end
            due[k]=at
            if k==1 then fx.shield()
            elseif k==2 then due[k]=at+C.periodMs/1000
            elseif k==5 then due[k]=at+10 end
        end
        add(f.phases[index])
        if f.chapter==1 then add(f.phases[2])
        elseif f.chapter==3 then add(f.phases[index+2]) end
        if not due[1] then fx.shields,r.shields=0,0 end
        r.phase=index
    end
    function a.setup(view)
        local core,r=view.core,view.report
        -- 守将进场后，在开场站位内留出模型和血条宽度，避免高频追击把守将推出画面。
        local rt=view.rt
        local knockback=rt.knockback
        function rt:knockback(target,...)
            local before=target and target.rt and target.rt.wx
            knockback(self,target,...)
            if before and target==core.monsters[1] and target.towerEdge then
                target.rt.wx=math.min(target.rt.wx,math.max(before,self:screenOrigin()+target.towerEdge))
            end
        end
        core.towerFx={shields=0}
        r.shields,r.interrupts,r.heals,r.prevented,r.heavy,r.broken=0,0,0,0,0,0
        r.extra,r.absorbed,r.thunder=0,0,0
        r.status=names[f.phases[1]]
        require("hero_tower_effects")(view,v)
        switch(core,r,1)
    end
    function a.tick(view)
        local core,r=view.core,view.report
        local t,m,fx=core.time,core.monsters[1],core.towerFx
        if not m.alive then return end
        m.towerEdge=m.towerEdge or m.rt.wx-view.rt:screenOrigin()-150
        if f.chapter==3 and phase==1 and m.hp<=m.maxHp*.5 then switch(core,r,2)
        elseif f.chapter~=3 then
            local nextPhase=f.chapter==1 and 3 or phase+1
            local k=f.phases[phase]
            if f.phases[nextPhase] and (k==1 and r.shields==0 or k~=1 and t-at>=10) then
                switch(core,r,nextPhase)
            end
        end
        fx.iron=due[4] and (t-at)%8<4
        fx.seal=due[6] and (t-at)%9<3
        fx.update(m)
        if not m.alive then return end
        if due[2] and t+1e-7>=due[2] then fx.regen();due[2]=t+C.periodMs/1000 end
        if not m.alive then return end
        if due[5] and t+1e-7>=due[5] then
            fx.thunder=true
            core:applyDamage(core.player,math.ceil(core.player.maxHp*.18),"雷罚",false,m,false)
            fx.thunder=nil
            r.thunder=r.thunder+1
            due[5]=t+10
        end
        if due[3] and not fx.casting and t>=due[3] then fx.casting=t+C.chargeMs/1000;fx.cast() end
        if fx.casting and ((m.heroStun or 0)>t or t>=fx.casting) then
            if (m.heroStun or 0)>t then
                r.interrupts=r.interrupts+1
                core:emit("onCombatEffect","shatter",m)
            else
                fx.heavy=true
                if view.rt:monsterSpecialStrike(m,C.heavyBP/10000) then r.heavy=r.heavy+1 end
                fx.heavy=nil
            end
            fx.casting=nil
            fx.expose(C.bonusBP/100,C.exposedMs/1000)
            due[3]=t+(C.periodMs+C.exposedMs)/1000
        end
        local s=math.ceil(t*10)
        if second==s then return end
        second=s
        local function count(label,stop)return label.." "..math.ceil(stop-t).."秒" end
        r.status=fx.casting and count("重击蓄力",fx.casting)
            or due[5] and due[5]-t<=2 and count("雷罚将至",due[5])
            or r.shields>0 and "护盾 ×"..r.shields
            or (fx.exposed or 0)>t and count("易伤",fx.exposed)
            or fx.iron and "铁壁 · 直伤减免" or fx.seal and (fx.sealed and "封灵 · 回能减半" or "清心 · 免疫封灵")
            or due[2] and count("回春",due[2]) or due[3] and count("下次蓄力",due[3])
            or due[5] and count("雷罚",due[5]) or "全力进攻"
    end
    function a.run(fight)
        return fight(1,{name=f.name},{id},function()return 0 end)
    end
    return a
end
