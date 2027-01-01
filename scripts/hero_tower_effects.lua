-- 所有计时、计数和盾都只存在于本层。附伤直接走 settle，不再进入本体命中回调。
local A=require("hero_attributes")
local C=require("hero_tower_config")
local Signs=require("hero_tower_signs")
local minimum=require("hero_stats_config").war.damageFormulaParameterA/10000
local min,max,round=math.min,math.max,function(n)return math.floor(n+.5) end
return function(view,v)
    local core,r=view.core,view.report
    local p,f=v.p,v.f
    local h,link=Signs.held(p.run.hand)
    local up,ultimate,has={},{},{}
    for id in pairs(h) do up[id]=Signs.plus(p,id) end
    for i=1,10 do ultimate[i]=Signs.rank(p,i)==6 end
    for _,i in ipairs(f.phases) do has[i]=true end
    local hero,fx=core.player,core.towerFx
    local x=require("hero_skill_battle").sync(core)
    x.towerFx=fx
    local panel=core.run.riftPanel
    local cap=A.get(panel,94)
    local m,t,second
    local raw=core.applyDamage
    local hits,taken,swords,qi,heals,lightning=0,0,0,0,0,0
    local shields,once,timers={}, {}, {}
    local function ready(key,wait)
        if t+1e-7<(timers[key] or 0) then return false end
        timers[key]=t+(wait or 999)
        return true
    end
    local function active(k)return (timers[k] or 0)>t+1e-7 end
    local function live()return m and m.alive and hero.hp>0 end
    local function wound()return m.heroWound or active("blood") or active("bone") end
    local function exposed(n,secs)
        fx.bonus=max(active("expose") and fx.bonus or 0,n)
        timers.expose=max(timers.expose or 0,t+secs)
        fx.exposed=timers.expose
    end
    local function heal(pct,unit)
        unit=unit or hero
        if unit.hp<=0 then return 0 end
        local amount=round(unit.maxHp*pct/100)
        local excess=max(0,amount+unit.hp-unit.maxHp)
        unit.hp=min(unit.maxHp,unit.hp+amount)
        if amount>excess and unit==hero then core:emit("onCombatEffect","regen",hero) end
        return excess*100/unit.maxHp
    end
    local function energy(n)
        if fx.sealed then n=n*.5 end
        local over=x.energy+n>cap
        x.energy=min(cap,x.energy+n)
        return over
    end
    local function guard(id,pct,duration)
        local room=round(hero.maxHp*.35)
        for k,s in pairs(shields) do if id~=k and s.at>t then room=room-s.amount end end
        local n=min(room,round(hero.maxHp*pct/100))
        if n>0 then shields[id]={amount=n,at=t+duration} end
    end
    local function army()
        local pct=up[23] and 8 or 5
        guard(23,pct,4)
        local pet=core.heroGear.petUnit
        if pet and pet.alive then
            local amount,untilAt=round(pet.maxHp*pct/100),t+4
            pet.towerGuard=function(n)
                if core.time>=untilAt then return n end
                local used=min(n,amount)
                amount=amount-used
                return n-used
            end
        end
    end
    local strike
    local function firstSword()
        if ultimate[1] and ready("sword") then strike(35,6) end
    end
    local function strip(n,source)
        local used=min(r.shields,n)
        if used<=0 then return 0 end
        r.shields,r.broken=r.shields-used,r.broken+used
        fx.shields=r.shields
        if r.shields==0 then
            exposed(C.bonusBP/100,C.exposedMs/1000)
            core:emit("onCombatEffect","shatter",m)
            if source and link[21] and ready("armor") then once.armor=true end
            firstSword()
        end
        return used
    end
    fx.expose=exposed
    local function empowered()return ultimate[8] and t>=8 and t<14 end
    local function strong()return h[29] and t>=(up[29] and 2 or 5) end
    local function low()return h[11] and m.hp<m.maxHp*(up[11] and .6 or .4) end
    local function settle(n,name,crit,ctx,body,direct,bypass)
        if not live() then return end
        if r.shields>0 then strip(1);return end
        local bonus=active("order") and (up[22] and 16 or 10) or 0
        if body then
            bonus=bonus+(h[47] and 18 or 0)+(active("tide") and 12 or 0)+(empowered() and 25 or 0)
                +(h[44] and not has[4] and t<6 and 10 or 0)+(h[58] and m.hp<m.maxHp*.25 and 15 or 0)
            if direct then bonus=bonus+(strong() and 10 or 0)+(low() and 15 or 0)+(h[51] and t>=8 and 15 or 0) end
        end
        local rate=(1+min(60,bonus)/100)*(1+(active("expose") and fx.bonus or 0)/100)
        if fx.iron and not bypass and not (body and direct and h[44]) and ctx.kind~="HurtDot" then rate=rate*.6 end
        raw(core,m,max(1,round(n*rate)),name,true,nil,crit,ctx)
    end
    strike=function(pct,count,dot,bypass)
        local attack=A.get(panel,4)
        local value=max(attack-m.def,attack*minimum)*pct/100
        for i=1,count or 1 do
            if not live() then return end
            r.extra=r.extra+1
            settle(value,dot and "创伤" or "灵签",false,{kind=dot and "HurtDot" or "Tower"},true,false,bypass)
        end
    end
    local function burst()
        strike(up[20] and once.broken and 200 or 100)
        if link[14] and ready("return",8) then
            heal(4)
            if shields[39] then strike(80) end
        end
        once.broken=nil
        once.burst=nil
    end
    local function absorb(n)
        while n>0 do
            local first,s
            for k,a in pairs(shields) do
                if a.at>t and (not s or a.at<s.at or a.at==s.at and k<first) then first,s=k,a end
            end
            if not s then break end
            local used=min(n,s.amount)
            s.amount,n=s.amount-used,n-used
            r.absorbed=r.absorbed+used
            if s.amount==0 then
                shields[first]=nil
                if first==3 and link[3] and ready("echo",4) then strike(100) end
                if first==20 and up[20] then once.broken=true;burst() end
            end
        end
        return n
    end
    function fx.rescue(n)
        if ultimate[10] and n>=hero.hp and hero.hp>0 and ready("life") then
            timers.immune=t+2
            return hero.hp-1
        end
        return n
    end
    local function receive(n,name,src,crit,ctx)
        if active("immune") then return end
        taken=taken+1
        local defended=next(shields) or (hero.shield or 0)>0
        local reduction=(active("gold") and 15 or 0)+(active("heart") and 15 or 0)+(empowered() and 15 or 0)
            +(h[43] and not has[3] and t<6 and 12 or 0)
        if link[11] and t>=6 and t<10 then reduction=reduction+15
        elseif h[34] and t<(up[34] and 10 or 6) then reduction=reduction+10 end
        local block=0
        if h[19] and taken<=(up[19] and 2 or 1) then
            block=60
            if link[13] and taken==1 then timers.gold=max(t,timers.gold)+4 end
        end
        local heavy=fx.heavy and h[43] and ready("heavy")
        local thunder=fx.thunder and h[45] and lightning<2
        if heavy then block=70 end
        if thunder then block=max(50,block);lightning=lightning+1 end
        local rate=max(.15,(1-min(40,reduction)/100)*(1-block/100))*(h[47] and 1.08 or 1)
        n=absorb(round(n*rate))
        if n>0 then raw(core,hero,n,name,false,src,crit,ctx) end
        if hero.hp<=0 then return end
        if heavy and link[23] then strike(150) end
        if thunder and link[25] then guard(45,6,4) end
        if h[18] and ready("retaliate",5) then strike(up[18] and defended and 160 or 80) end
        if h[49] and taken<=3 then strike(55) end
        if hero.hp<hero.maxHp*.3 and ultimate[5] and ready("protect") then guard(105,20,5) end
        if hero.hp<hero.maxHp*.5 then
            if h[57] and ready("guard") then timers.heart=t+4 end
            if h[38] and ready("spring") then
                heal(up[38] and 20 or 12)
                if link[17] then
                    army();heal(5)
                    local pet=core.heroGear.petUnit
                    if pet and pet.alive then heal(5,pet) end
                end
            end
        end
    end
    local function rain(n)
        swords=swords+n
        if swords>=12 then swords=swords-12;strike(30,up[4] and 10 or 6) end
    end
    local function directHit(critical,shielded)
        hits=hits+1
        if once.armor then once.armor=nil;strike(100) end
        if active("mountain") then timers.mountain=nil;strike(once.stun) end
        if h[2] and hits<=(up[2] and 6 or 3) then
            if shielded then
                if strip(1,2)>0 then once.pierced=true end
            else strike(30) end
        end
        if h[5] and once.blood then once.blood=nil;timers.blood=t+4.01;once.dot=t+1 end
        if h[1] and hits%(up[1] and 4 or 6)==0 then
            strike(35,2)
            if link[1] and wound() and ready("trace",2) then strike(25,2,true) end
        end
        if h[3] and hits%8==0 then guard(3,up[3] and 9 or 5,4) end
        if h[4] then rain(1) end
        if h[10] and (hits==4 or up[10] and hits==12) then strike(180) end
        if link[9] and strong() and low() and ready("evil") then strike(220) end
        if h[31] and hits%5==0 then
            strike(60)
            if critical and up[31] then strike(90) end
            if link[20] then timers.anger=t+3 end
        end
        if h[27] and ready("flow",5) then
            energy(5);strike(up[27] and 85 or 40)
            if active("anger") then energy(8);strike(80);timers.anger=nil end
        end
        if active("form") and once.form>0 then once.form=once.form-1;strike(55) end
        if h[56] and hits<=3 then strike(30) end
        if ultimate[6] and (hits==8 or hits==16) then strike(55,4) end
        if ultimate[9] and hits==6 then once.array=t+1;once.remaining=4 end
    end
    function core:applyDamage(target,n,name,player,src,crit,ctx)
        t=core.time
        if not m or n<=0 or target.rt and target.rt.entering then return raw(self,target,n,name,player,src,crit,ctx) end
        if target==hero then return receive(n,name,src,crit,ctx) end
        if target~=m or not live() then return end
        ctx=ctx or {}
        local body=player and not ctx.ally and not ctx.petSource
        local direct=body and ctx.kind~="HurtDot" and ctx.kind~="HurtCa" and name~="荆棘"
        local shielded=r.shields>0
        settle(n,name,crit,ctx,body,direct)
        if direct and live() then directHit(crit,shielded) end
    end
    function fx.regen()
        heals=heals+1
        local planned=math.ceil(m.maxHp*C.healBP/10000)
        local ban=wound() or active("stop") or h[42] and heals<=2 or ultimate[2] and heals<=2
        if h[6] then strike(up[6] and 190 or 120) end
        if h[40] then guard(40,12,6);if up[40] then heal(5) end end
        if link[5] then heal(min(6,30*planned/hero.maxHp)) end
        if link[22] and heals<=2 then strike(80) end
        if ultimate[2] and heals<=2 then strike(130) end
        if not live() then return end
        if ban then
            r.prevented=r.prevented+1
            core:emit("onCombatEffect","wound",m)
        elseif m.hp<m.maxHp then
            m.hp=min(m.maxHp,m.hp+planned)
            r.heals=r.heals+1
            core:emit("onCombatEffect","regen",m)
        end
    end
    local function stun()
        m.heroStun=max(m.heroStun or 0,t+1)
        if link[8] then timers.mountain=t+4;once.stun=fx.casting and 240 or 160 end
        strike(80)
    end
    function fx.cast()
        if ultimate[4] and ready("interrupt") then m.heroStun=t+1 end
        if up[13] and ready("halt") then stun() end
    end
    function fx.shield()
        r.shields=f.shields
        fx.shields=f.shields
    end
    local function opening()
        if h[17] then guard(17,up[17] and 20 or 12,8) end
        if h[26] and energy(up[26] and 25 or 15) then guard(26,up[26] and 10 or 6,6) end
        if h[30] then timers.gold=up[30] and 9 or 5 end
        if h[45] and not has[5] then guard(45,10,6) end
        if h[48] then guard(48,10,8) end
        if h[41] then
            local n=strip(3,41)
            if n<3 then strike(35,3-n) end
        end
        if h[15] then once.speed=m.rt.atkCd;m.rt.atkCd=once.speed*(up[15] and 1.35 or 1.2) end
    end
    local function imprint()
        strike(up[9] and 190 or 130)
        if link[2] and ready("firstSeal") then strike(120) end
        once.wait=nil
    end
    local function periodic(s)
        if s==0 then opening();return end
        if s%4==0 then
            if h[5] then once.blood=true end
            if h[25] then
                local full=x.energy>=cap
                if full then strike(up[25] and 85 or 50) else energy(up[25] and 10 or 6) end
                if link[19] then qi=min(2,qi+1) end
                if link[26] and fx.seal then if full then strike(45) else energy(5) end end
            end
        end
        if s%5==0 then
            if h[8] then timers.bone=t+3.01;once.bone=t+1 end
            if h[9] then
                if link[2] and once.pierced and r.shields>0 and s==5 then once.wait=t+2 else imprint() end
            end
            if h[46] and not has[6] then strike(65) end
            if h[53] then strike(65) end
        end
        if s%6==0 then
            if h[7] then timers.stop=t+(up[7] and 5 or 3);strike(65);if link[6] then exposed(20,2) end end
            if h[23] then army() end
            if h[24] then
                strike(160)
                if up[24] then strike(x.allies and next(x.allies) and 160 or 60) end
            end
            if h[33] then strike(up[33] and 55 or 35,3+qi);qi=0 end
            if h[37] then
                if hero.hp>=hero.maxHp and up[37] then guard(37,7,link[12] and 8 or 5)
                else
                    local over=heal(5)
                    if over>0 and link[12] then guard(37,min(8,over),6) end
                end
            end
            if h[55] then exposed(10,2) end
        end
        if s%8==0 then
            if h[14] then exposed(15,up[14] and 5 or 3) end
            if h[22] then timers.order=t+4 end
            if h[12] then
                strike(150);strike(150,1,false,up[12])
                if active("quake") then strike(120);timers.quake=nil end
            end
            if h[20] then guard(20,10,4);once.burst=t+4 end
            if h[39] then guard(39,4,5);once.reborn=t+5 end
        end
        if s%9==0 and h[28] then
            energy(20);timers.tide=t+(up[28] and 7 or 4)
            if link[16] then strike(40,active("order") and 5 or 3) end
        end
        if s%10==0 then
            if h[32] then
                timers.form=t+4;once.form=up[32] and 7 or 4
                if link[18] then strike(50,3) end
            end
            if not has[2] then
                if h[40] then guard(40,8,6);if up[40] then heal(5) end end
                if ultimate[2] then strike(90) end
            end
        end
        if h[16] and s%9==(up[16] and 2 or 0) then
            m.heroStun=max(m.heroStun or 0,t+1);strike(150)
            if link[10] then timers.quake=t+6 end
        end
        if h[35] and s%7==0 then
            strike(90)
            if wound() then
                strike(up[35] and 120 or 50)
                if link[7] then strike(45,2,true) end
            end
        end
        if h[36] and s%3==0 and (s<=9 or s==12 and up[36]) then
            strike(({80,120,160,240})[s//3])
            if link[4] then rain(3) end
        end
        if s==1 and h[21] then strike(35,up[21] and 5 or 3) end
        if s==3 then
            if h[13] and ready("halt") then stun() end
            if h[50] then strike(95) end
        elseif s==6 then
            if once.speed then m.rt.atkCd=once.speed end
            if h[42] and not has[2] then strike(110) end
            if h[54] then heal(8) end
            if ultimate[4] and not has[3] then exposed(20,3) end
        elseif s==8 then
            firstSword()
            if not has[2] then
                if h[6] then strike(up[6] and 190 or 120) end
                if link[5] then heal(6) end
            end
        end
    end
    function fx.update(boss)
        t,m=core.time,boss
        fx.sealed=fx.seal and not h[46]
        fx.haste=h[52] and t<5
        for k,s in pairs(shields) do if s.at<=t+1e-7 then shields[k]=nil end end
        local s=math.floor(t+1e-7)
        if second~=s then second=s;periodic(s) end
        if not live() then return end
        if (fx.spent or s>=6) and link[15] and ready("first") then strike(35,3) end
        if (fx.spent or s>=8) and ultimate[7] and ready("cycle") then
            if fx.spent then energy(20) else strike(140) end
        end
        if ultimate[3] and m.hp<=m.maxHp*.5 and ready("half") then strike(260) end
        if once.dot and t+1e-7>=once.dot then
            strike(up[5] and 40 or 25,1,true)
            if link[24] and fx.iron then strike(15,1,true) end
            once.dot=once.dot+1<timers.blood and once.dot+1 or nil
        end
        if once.bone and t+1e-7>=once.bone then
            strike(45,1,true)
            once.bone=once.bone+1<timers.bone and once.bone+1 or nil
            if not once.bone and up[8] then strike(45,2,true) end
        end
        if once.wait and (r.shields==0 or t>=once.wait) then imprint() end
        if once.burst and t+1e-7>=once.burst then burst() end
        if once.reborn and t+1e-7>=once.reborn then once.reborn=nil;heal(up[39] and 8 or 4) end
        if once.array and t+1e-7>=once.array then
            strike(65);once.remaining=once.remaining-1
            once.array=once.remaining>0 and once.array+1 or nil
        end
    end
end
