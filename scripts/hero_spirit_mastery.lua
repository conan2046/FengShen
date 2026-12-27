-- 蚀梦随机词条 145。数值取已合并的技能作用域，时钟和层数只属于本次战斗。
local A=require("hero_attributes")
local P=require("hero_spirit_proc")
local F=require("hero_rune_battle")
local M={}
local names={
    [1172]="玄罡罩·生命上限",[1173]="护盾期间减伤",[1174]="踏云击后急速",
    [1175]="对创伤目标翻倍率",[1176]="破阵突后增伤",[1177]="三才剑阵翻倍率",
    [1178]="物理伤害翻倍率",[1179]="冰伤翻倍率",[1180]="火伤翻倍率",[1181]="雷伤翻倍率",
    [1182]="暴击恍惚概率",[1187]="掌控回灵韵",[1188]="终极回灵韵",[1189]="狂锋诀额外急速",
    [1190]="命中霜寒概率",[1191]="核心减冷却概率",[1192]="控制后急速",[1196]="击杀回灵韵概率",
    [101320]="霜龙戟·冻伤概率",[101340]="炎魔斩三倍概率",[101350]="裂空击急速和增伤",
    [101431]="受击招架增益概率",
}
function M.name(id) return names[id] or "神通精通" end
function M.percent(id) return id~=1187 and id~=1188 end

local function value(a,id)
    return A.get(a,145,id)
end
-- 这些词条的过滤器不吃投射触发率。只有 useLucky 的炎魔斩会叠加幸运修正。
local function roll(x,a,id,skill)
    local chance=value(a,id)
    if chance<=0 then return false end
    if skill then
        chance=chance*(1+(A.get(a,134)+A.get(a,135,1)+A.get(a,136,skill))/10000)
    end
    return chance>=10000 or chance>0 and x.random()*10000<chance
end
M.roll=roll

function M.cast(x,a,id,usage,t)
    local s=x.spirit.season
    if id==1090 and value(a,1172)>0 then s.guardHp=t+6 end
    if id==1080 and value(a,1174)>0 then s.leapFast=t+3 end
    if id==1070 and value(a,1176)>0 then s.rushUp=t+3 end
    if id==1020 and value(a,1189)>0 then s.windFast=t+12 end
    if usage==2 and roll(x,a,1191) then
        -- 11910 的下标 2、3、4 对应 Lua 的第三至第五槽。
        for i=3,5 do
            local k=tonumber(x.bar[tostring(i)])
            if k and x.untilTime[k] then x.untilTime[k]=math.max(t,x.untilTime[k]-3) end
        end
    end
    if usage==3 then return value(a,1187) end
    if usage==4 then return value(a,1188) end
    return 0
end
function M.health(s,a,t)
    return s and t<(s.guardHp or 0) and value(a,1172) or 0
end
function M.panel(core,x,a,s,t,sky)
    local fast,up=0,0
    if t<(s.leapFast or 0) then fast=fast+value(a,1174) end
    if t<(s.rushUp or 0) then up=up+value(a,1176) end
    if t<(s.windFast or 0) then fast=fast+value(a,1189) end
    if t<(s.controlFast or 0) then fast=fast+value(a,1192) end
    if sky then
        local n=value(a,101350)
        fast,up=fast+n,up+n
    end
    if fast~=0 then a=P.delta(a,42,fast) end
    if up~=0 then a=P.delta(a,132,up) end
    if value(a,1173)>0 and P.shielded(core,x) then a=P.delta(a,133,value(a,1173)) end
    if t<(s.parryTo or 0) and s.flags[1011430] and value(a,101431)>0 then
        local n=math.floor(A.get(a,158)*.3+.5)
        a=P.delta(P.delta(a,69,n),130,n)
    end
    return a
end
function M.control(x,t)
    local s=x.spirit and x.spirit.season
    if s and s.flags.mastery then s.controlFast=t+3 end
end

local elements={Phy=1178,EleIce=1179,EleFire=1180,EleThunder=1181}
function M.before(x,m,a,c)
    local s=x.spirit and x.spirit.season
    if not (s and s.flags.mastery) then return end
    local n=0
    if m.heroWound and roll(x,a,1175) then n=n+1 end
    if c.skill==1150 and roll(x,a,1177) then n=n+1 end
    local id=elements[c.element]
    if id and roll(x,a,id) then n=n+1 end
    if n>0 then c.hurtAdd=(c.hurtAdd or 1)*(1+n) end
end
function M.after(core,x,m,a,c,cast)
    local s=x.spirit and x.spirit.season
    if not (m.alive and s and s.flags.mastery) then return end
    local t=core.time
    if c.critical and roll(x,a,1182) then m.dazedUntil=t+3 end
    if roll(x,a,1190) then F.tag(m,"masteryChill",t,5,1,5) end
    if s.flags[1011320] and c.element~="Phy" and roll(x,a,101320) then
        F.tag(m,"frost",t,5,1,6)
        m.frostCast=cast or {s=require("hero_skill").byId[1040],panel=a,wave=core.wave}
    end
end
function M.receive(x,a,s,t,dmg)
    if s.flags[1011430] and roll(x,a,101431) then
        s.parryTo=t+2
        return dmg*.5
    end
    return dmg
end
return M
