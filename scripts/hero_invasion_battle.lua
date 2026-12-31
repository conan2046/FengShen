-- 天魔入侵单场状态。所有时点取战斗时钟，战斗与快战共用外层的破条、发奖和存档事务。
local cfg=require("hero_invasion_config")
local damage=require("hero_damage")
local art=require("hero_skill_battle")
local gear=require("hero_gear_battle")
local attr=require("hero_attributes")
local M={}
local Fight={}
Fight.__index=Fight
local function ms(core) return math.floor(core.time*1000+.5) end
local function ratio(index) return cfg.traits[index].bp/10000 end
local function trait(n,limit) return (n==limit or n%10==0) and 10 or n%10 end
local function threshold(h,bp)
    -- 末段累计生命超过 2^53，不能先乘以万分比或转 double 再取整。
    return h//10000*bp+(h%10000*bp+9999)//10000
end
function M.layer(b,n)
    local tiers=cfg.tiers[b.template]
    local k=cfg.skills[b.id]
    local x=trait(n,#tiers)
    local name=x==10 and k.trait.."＋镇关" or x==5 and k.trait or cfg.traits[x].name
    return name,threshold(tiers[math.max(1,n-1)].hp,k.breakBP),x
end
function Fight:enter(n)
    self.layer=n
    self.label,self.need,self.tag=M.layer(self.b,n)
    self.special=self.tag==10 or self.tag==5
    self.glow=0
    self.nextLabel=n<#self.tiers and M.layer(self.b,n+1) or "终局"
end
function Fight:credit(before,n,total)
    local t=ms(self.core)
    if self.cast and self.cast.ultimate and t<self.cast.at then
        self.cast.done=total-self.cast.startDamage
    end
    if self.water>t and total>=self.waterTarget then
        self.water=0
        self.core:emit("onCombatEffect","shatter",self.core.monsters[1])
    end
    if n==before then return end
    for j=before+1,n do self.r.times[j]=t end
    if n<#self.tiers then self:enter(n+1) end
end
function Fight:playerRate()
    local t=ms(self.core)
    if t<self.freeze then return 0 end
    if t<self.slow then return .85 end
    return self.b.id==1002 and self.special and .9 or 1
end
function Fight:healing()
    local t=ms(self.core)
    local cut=self.tag==6 and ratio(6) or 0
    if self.special and self.b.id==1007 then cut=math.max(cut,.20) end
    if t<self.suppress then cut=math.max(cut,self.healCut) end
    return 1-math.min(.35,cut)
end

-- 同次命中只取一次当前层。溢出跨层由 hero_invasion.hurt 逐条记账。
function Fight:incoming(ctx,crit)
    local t,id,tag=ms(self.core),self.b.id,self.tag
    local pet=ctx and ctx.petSource
    local direct=not ctx or ctx.kind~="HurtDot" and ctx.kind~="HurtCa"
    local physical=not ctx or not ctx.element or ctx.element=="Phy"
    local factor=1
    if tag==10 or tag==2 and physical and direct or tag==3 and not physical and direct
        or tag==7 and crit or tag==8 and pet then factor=1-ratio(tag) end
    if self.special and id==1005 and crit and not pet then factor=factor*.88 end
    if t<self.water then factor=factor*(self.special and .65 or .75) end
    if t<self.shield and direct then factor=factor*(self.special and .60 or .70) end
    if not pet then
        if t<self.phantom and ctx and (ctx.basic or ctx.kind=="HurtAttack") then factor=factor*.75 end
        if t<self.charm then factor=factor*.80 end
    end
    return math.max(.55,factor)*(t<self.exposed and 1.2 or 1)
end

local function panel(base,key,value)
    local values=setmetatable({[key]=value},{__index=base.values})
    return setmetatable({values=values},{__index=base})
end
local function source(s,m)
    local a=art.enemy(m,s.core)
    if s.special and s.b.id==1009 then a=panel(a,7,attr.get(a,7)+500) end
    return a
end

-- 沿用主线的命中、格挡、元素、护盾与死亡链。专属技能不暴击，追击不递归。
function Fight:hit(kind,bp,element,ignore,snapshot)
    local core,id=self.core,self.b.id
    local player,m,t=core.player,core.monsters[1],ms(core)
    if player.hp<=0 or not m.alive then return false end
    local dot,basic=kind=="HurtDot",kind=="HurtAttack"
    local a,b=source(self,m),gear.panel(core)
    if snapshot then a=panel(a,4,snapshot) end
    if core.heroGear.art then b=art.defensePanel(core,b) end
    if self.special and id==1008 and basic then ignore=.2 end
    if ignore then b=panel(b,5,math.floor(attr.get(b,5)*(1-math.min(.5,ignore))+.5)) end
    local c={level=1,kind=kind,element=element,scale={bp},hitType="dodge",critType="critDef",trueHit=true,resolved=true}
    if not dot and not damage.hit(a,b,c,self.roll) then
        core:emit("onUnitDodge",player)
        art.onDodge(core)
        return false
    end
    c.critical=basic and damage.crit(a,b,c,self.roll) or false
    local hit=(dot and damage.dot or damage.direct)(a,b,c,self.roll)
    c.blocked,c.crit=hit.blocked,c.critical
    local mult=1
    if basic and self.tag==1 then mult=1+ratio(1)
    elseif kind=="HurtSkill" and self.tag==9 then mult=1+ratio(9) end
    if self.special then
        if dot and id==1001 then mult=mult*1.2
        elseif not dot and id==1003 and self.bleed>=t then mult=mult*1.15
        elseif not dot and id==1004 then mult=mult*(1+.06*self.marks)
        elseif not dot and id==1011 then
            mult=mult*(1+.05*self.glow)
            self.glow=math.min(3,self.glow+1)
        end
    end
    local amount=art.receive(core,m,hit.totalHurt*mult*(1-(m.attackDown or 0)),c)
    core:applyDamage(player,amount,m.name,false,m,c.critical,c)
    if not dot then core:emit("onAttackImpact",m,player,c.critical) end
    return true
end

function Fight:normal(rt,m)
    local core,t=self.core,ms(self.core)
    if art.intercept(core,m) then return end
    core:emit("onUnitAttackStart",m)
    local chase=self.tag==4 and t>=self.chase
    if self:hit("HurtAttack",10000,"Phy") and chase then
        self.chase=t+2000
        self:hit("HurtAttack",cfg.traits[4].bp,"Phy")
    end
end

local function applyDot(s,key,bp,element,ticks,t)
    s.dots[key]={next=t+1000,bp=bp,element=element,left=ticks,atk=attr.get(source(s,s.core.monsters[1]),4)}
end
local function water(s,t)
    local h=s.tiers[math.max(1,s.layer-1)].hp
    s.water=t+4000
    s.waterTarget=s.r.damage+threshold(h,400)
    s.core:emit("onCombatEffect","guard",s.core.monsters[1])
end
local function inhibit(s,t,rate,duration)
    s.suppress,s.healCut=t+duration,rate
end

-- 常招的条件在末段命中后确认。免控架盾等自身状态不依赖玩家闪避。
function Fight:regular(c,t,landed)
    local id=self.b.id
    if id==1001 and c.hits>0 then applyDot(self,"burn",1500,"EleFire",3,t)
    elseif id==1002 and landed then self.slow=t+4000
    elseif id==1003 and landed then
        applyDot(self,"bleed",2200,"Phy",3,t)
        self.bleed=t+3000
    elseif id==1004 and landed then self.marks=math.min(2,self.marks+1)
    elseif id==1005 then self.phantom=t+3000
    elseif id==1006 then water(self,t)
    elseif id==1009 and c.hits>=3 then c.extra={3500}
    elseif id==1010 then
        self.shield=t+(self.short and 1500 or 3000)
        self.short=false
    elseif id==1011 and c.slot==2 and landed then inhibit(self,t,.20,4000) end
end
function Fight:ultimate(c,t)
    local id=self.b.id
    if c.broken then
        if id==1006 then self.water=0
        elseif id==1010 then self.shield=0;self.short=true end
    elseif id==1001 and c.hits>0 then applyDot(self,"embers",2500,"EleFire",3,t)
    elseif id==1002 and c.hits>0 then self.freeze=t+1200
    elseif id==1003 and c.hits>0 then inhibit(self,t,.35,5000)
    elseif id==1004 and self.marks>0 then c.extra=self.marks==2 and {5500,5500} or {5500}
    elseif id==1005 and c.hits>0 then self.charm=t+5000
    elseif id==1006 then water(self,t)
    elseif id==1007 and c.hits>0 then
        applyDot(self,"heart",2800,"EleFire",4,t)
        inhibit(self,t,.25,4000)
    elseif id==1009 then c.extra={2500,2500,2500}
    elseif id==1010 then c.extra={8000}
    elseif id==1011 then c.extra={2500,2500,2500} end
    if id==1004 then self.marks=0 end
end
local regularElement={"EleFire","EleIce","Phy","Ele","Ele","Ele","EleFire","Phy","Phy","Phy","EleThunder"}
local goldElements={"Phy","EleThunder","EleFire"}
local function segment(s,c,t)
    local id=s.b.id
    local seq=c.follow or c.scales
    local element=regularElement[id-1000]
    local ignore
    if id==1004 and c.ultimate then element="EleThunder"
    elseif id==1008 then
        if not c.ultimate then ignore=.25 elseif not c.broken then ignore=.50 end
    elseif id==1011 then
        if c.ultimate then element=c.follow and "EleThunder" or goldElements[c.index]
        elseif c.slot==2 then element="Phy" end
    end
    local landed=s:hit("HurtSkill",seq[c.index]*(c.broken and .5 or 1),element,ignore)
    if landed then
        c.hits=c.hits+1
        if not c.played then
            s.fxAt,s.fxKey=t,c.ultimate and s.k.ultimateFx or s.k.regularFx
            c.played=true
        elseif c.index==#seq then
            s.core:emit("onCombatEffect",element=="EleFire" and "flame" or element=="EleThunder" and "storm" or "wind_hit",s.core.player)
        end
    end
    c.next=c.next+250
    if c.index<#seq then c.index=c.index+1;return end
    if not c.follow then
        if c.ultimate then s:ultimate(c,t) else s:regular(c,t,landed) end
        if c.extra then c.follow,c.index=c.extra,1;return end
    end
    s.cast=nil
end

-- 金光两仪的第二式改用一次金轮物伤，不能沿用金芒的四段雷伤。
local wheel={13500}
function Fight:begin(t)
    local r,k=self.r,self.k
    local slot=(r.casts%3)+1
    local ult=slot==3
    local due=t+(ult and 2000 or 600)
    local scales=ult and k.finisher or self.b.id==1011 and slot==2 and wheel or k.hits
    self.cast={slot=slot,ultimate=ult,at=due,next=due,index=1,scales=scales,
        startDamage=r.damage,need=self.need,done=0,hits=0}
    r.casts=r.casts+1
    self.nextCast=t+k.skillMs
    self.core:emit("onUnitAttackStart",self.core.monsters[1])
end
function Fight:tick()
    local core,r=self.core,self.r
    local t,m=ms(core),core.monsters[1]
    if not m.alive or t>=cfg.seconds*1000 then return end
    -- 固定顺序，灼烧和余火可以同一帧跳伤。
    for _,key in ipairs(self.dotOrder) do
        local dot=self.dots[key]
        if dot and t>=dot.next then
            local hit=self:hit("HurtDot",dot.bp,dot.element,nil,dot.atk)
            if hit then core:emit("onCombatEffect",key=="bleed" and "wound" or "flame",core.player) end
            dot.left=dot.left-1
            dot.next=dot.next+1000
            if dot.left==0 then self.dots[key]=nil end
            if core.player.hp<=0 or not m.alive then return end
        end
    end
    if not self.cast and t>=self.nextCast then self:begin(t) end
    local c=self.cast
    if not c or t<c.next then return end
    if c.ultimate and not c.resolved then
        c.resolved=true
        c.broken=c.done>=c.need
        r.ultimates=r.ultimates+1
        if c.broken then
            self.exposed=t+3000
            r.breaks=r.breaks+1
            core:emit("onCombatEffect","shatter",m)
        end
    end
    if self.b.id==1007 and not c.ultimate then
        applyDot(self,"fire",c.scales[1],"EleFire",5,t)
        self.fxAt,self.fxKey=t,self.k.regularFx
        self.cast=nil
    else
        segment(self,c,t)
    end
end

function Fight:status(fmt)
    local t,c=ms(self.core),self.cast
    if c and c.ultimate and not c.resolved then
        return ("%s  %.1f秒  破招 %s/%s"):format(self.k.ultimate,(c.at-t)/1000,fmt(c.done),fmt(c.need))
    elseif t<self.exposed then return ("破招成功 · 伤害提高20%%  %.1f秒"):format((self.exposed-t)/1000)
    elseif c then return c.ultimate and self.k.ultimate or self.k.regular
    elseif t<self.water then return "水幕 · 还需伤害 "..fmt(self.waterTarget-self.r.damage)
    elseif t<self.shield then return "架盾 · 持续伤害有效"
    elseif t<self.freeze then return "冰封 · 暂停普攻"
    elseif t<self.phantom then return "幻影 · 普攻伤害降低25%"
    elseif self.marks>0 then return "缚魂符 × "..self.marks.."  ·  下次绝招引雷" end
    local skill=self.r.casts%3==2 and self.k.ultimate or self.k.regular
    return ("下一招  %s  %.1f秒"):format(skill,math.max(0,self.nextCast-t)/1000)
end

function M.attach(activity,b,tiers)
    function activity.setup(view)
        local core,r=view.core,view.report
        local s=setmetatable({core=core,r=r,k=cfg.skills[b.id],b=b,tiers=tiers,nextCast=5000,
            exposed=0,water=0,shield=0,phantom=0,charm=0,freeze=0,slow=0,chase=0,marks=0,
            bleed=0,suppress=0,dots={},dotOrder={"burn","embers","bleed","fire","heart"}},Fight)
        function s.roll(lo,hi)
            local f=core.rng:float()
            if lo then return lo+math.floor(f*(hi-lo+1)) end
            return f
        end
        r.casts,r.ultimates,r.breaks,r.times=0,0,0,{}
        s:enter(1)
        core.invasion=s
        local hurt,heal=core.applyDamage,core.healingAmount
        function core:applyDamage(target,n,name,player,enemy,crit,ctx)
            if player and target==self.monsters[1] and n>0 then
                n=math.max(1,math.floor(n*s:incoming(ctx,crit)+.5))
            end
            return hurt(self,target,n,name,player,enemy,crit,ctx)
        end
        function core:healingAmount(n)
            return heal(self,n)*s:healing()
        end
    end
    function activity.tick(view)
        local rt=view.core.monsters[1].rt
        if not rt.invasionReady then
            rt.atkCd=cfg.skills[b.id].normalMs/1000
            rt.atkTimer,rt.invasionReady=rt.atkCd,true
        end
    end
end
return M
