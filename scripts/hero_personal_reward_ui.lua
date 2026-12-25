local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local A=require("hero_dialog_sections")
local text,banner,split,rule=A.text,A.banner,A.split,A.rule
local ink,deep,muted,green=D.ink,A.deep,A.muted,A.green
local put,rect=D.put,D.rect
local Q=require("hero_invasion")
local drops=require("hero_drops")
local function amount(n)
    return tostring(n):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
end
local function rewards(root,p,drop,x,y,side,check,prefix)
    for j,g in ipairs(drops.fixed({drop},2)) do
        local a=x+(j-1)*(side+14)
        D.reward(root,p,g,a,y,side,nil,prefix.."_"..j)
        if check then require("hero_rift_skin").glyph(p,45,a,y,side*.68) end
    end
end
return function(c,modal,claim)
    local p=modal("个人奖励",1020)
    local yday,today=c.v.p.yesterday,c.v.personal
    local n=today and today.bars or 0
    local v=banner(p,323,151,568,161)
    rect(p,323,300,568,112,"#F5E6CE","#D5B58D",8)
    if yday then
        local b=Q.bosses[yday.boss]
        rect(v,81,80,114,114,"#AD744A","#724126",12)
        rect(v,81,80,104,104,"#F5D6A3",nil,8)
        put(v,UI.Panel{backgroundImage="image/monster_atlas_spine/icon/"..b.icon..".png",backgroundFit="contain"},81,80,102,102)
        text(v,"昨日最佳",253,39,179,25,deep,"left")
        text(v,b.name.."   击破 "..yday.bars.." 条",352,82,378,30,ink,"left")
        text(v,"单次伤害   "..amount(yday.damage),350,123,373,22,muted,"left")
        rewards(c.opt.root,p,yday.drop,103,300,78,not c.v.claimable,"personal_reward")
        if c.v.claimable then
            local btn=D.button(p,"invasion_claim","领取奖励",483,300,false,claim)
            require("hero_auto_fx").diamond(btn,171,4,"claim_dot")
            require("hero_rift_skin").press(c.opt,btn)
        else
            put(p,D.label("昨日已领",26,green,nil,"invasion_taken"),483,300,185,50)
        end
    else
        text(v,"昨日未达成",284,62,486,30,deep)
        text(v,"完成一次挑战，击破至少一条血",284,110,496,23)
        text(p,"昨日暂无可领取的奖励",323,300,510,24,muted)
    end
    local tiers=Q.cfg.personal
    local current=0
    for i,t in ipairs(tiers) do if t.bars<=n then current=i end end
    local goal=tiers[current+1]
    rule(p,"今日进度",401,323,568)
    text(p,today and Q.bosses[today.boss].name.."   已破 "..n.." 条" or "今日尚未挑战",180,448,262,23,ink,"left")
    text(p,goal and "距下一档还差 "..(goal.bars-n).." 条" or "今日已达最高档",470,448,248,22,green,"right")
    rect(p,323,483,548,13,"#CDB18E",nil,7)
    local width=548*(goal and n/goal.bars or 1)
    if width>0 then rect(p,49+width/2,483,width,13,"#3C9274",nil,7) end
    for i,t in ipairs(tiers) do
        local y=545+(i-1)*86
        if i==current then rect(p,323,y,568,82,"#E2EDD9","#79A079",7)
        elseif i>1 and i~=current+1 then split(p,y-43) end
        text(p,"击破 "..t.bars.." 条",133,y,161,23,i==current and green or ink,"left")
        rewards(c.opt.root,p,t.drop,252,y,64,false,"personal_tier_"..i)
        local label=i<current and "已达成" or i==current and "当前档" or i==current+1 and "下一档" or "未达成"
        text(p,label,536,y,116,22,i<=current and green or i==current+1 and deep or muted)
    end
    split(p,937)
    text(p,"每天只取单次最高档，次日领取，当日有效",323,969,575,21,muted)
end
