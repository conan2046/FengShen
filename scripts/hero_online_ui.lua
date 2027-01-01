-- 每秒只更新计时文字。达标或领奖时替换发生变化的卡片，保留其它点击区域。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local Art=require("hero_activity_skin")
local Access=require("hero_item_access_ui")
local Reward=require("hero_reward_view")
local Online=require("hero_online")
local Session=require("hero_online_session")
local diamond=require("hero_auto_fx").diamond
local function duration(seconds)
    return string.format("%d分%02d秒",seconds//60,seconds%60)
end
return function(p,root,active,take,tick)
    D.word(p,"今日在线",76,92,114,40,22,"#234F7E")
    local elapsed=D.word(p,"",211,92,152,40,23,"#A3450C",nil,"left")
    local hint=D.word(p,"",444,92,270,40,21,"#215682",nil,"right")
    local cards={}
    local function card(i,row)
        local tier=Online.tiers[i]
        local wide=i==#Online.tiers
        local w=wide and 553 or 271
        local x=wide and 305 or i%2==1 and 164.5 or 446.5
        local y=212+((i-1)//2)*189
        local b
        local function click()
            if not active() or cards[i].node~=b then return end
            if row.ready then take{kind="onlineClaim",index=i} end
        end
        b=D.put(p,UI.Panel{id="online_tier_"..i,onClick=click},x,y,w,180)
        Art.day(b,w,wide,row.ready,row.got,100)
        local suffix=row.pending and " · 券待到账" or row.got and " · 已领取" or row.ready and " · 可领取" or ""
        local title="在线"..tier.minutes.."分钟"..suffix
        local color=row.got and "#76474A" or (wide or row.ready) and "#89420D" or "#A22630"
        D.put(b,D.label(title,22,color,"#FFF4DC"),w/2,24,w-30,38)
        if row.ready then diamond(b,w-13,9,"online_red_"..i) end
        for j,g in ipairs(tier.grants) do
            local cx=w/2+(j-(#tier.grants+1)/2)*(wide and 126 or 112)
            local cell=D.reward(root,b,g,cx,99,80,function(anchor)
                if active() and cards[i].node==b then Access.detail(root,g.itemId,anchor) end
            end,"online_item_"..i.."_"..j)
            if row.got and (not row.pending or g.itemId~=require("hero_coupon_rules").id) then tick(cell,80) end
            D.put(b,D.label(Reward.describe(g.itemId).name,18,row.got and "#788DA2" or "#294669"),cx,157,110,30)
        end
        row.node=b
        cards[i]=row
    end
    local foot,past,shown
    return function(a)
        local v=Online.view(a)
        local sec=(v.ms+Session.pending())//1000
        if sec~=shown then
            elapsed:SetText(duration(sec))
            shown=sec
        end
        local nextText=v.nextMs and "距下一档  "..duration(math.max(0,v.nextMs//1000-sec))
            or v.red and "已达成全部档位" or "今日奖励已领完"
        if hint.props.text~=nextText then hint:SetText(nextText) end
        for i,row in ipairs(v.rows) do
            local old=cards[i]
            row.pending=row.got and not require("hero_coupon_online").received(a.last,i)
            if not old or row.ready~=old.ready or row.got~=old.got or row.pending~=old.pending then
                if old then old.node:Destroy() end
                card(i,row)
            end
        end
        if past==v.past then return end
        if foot then foot:Destroy() end
        past=v.past
        if past then
            foot=D.put(p,UI.Panel{id="online_carry",onClick=function()
                if active() then take{kind="onlineCarry"} end
            end},305,896,304,49)
            local S=require("hero_scroll_skin")
            S.actionFace(foot,152,24,286,48,false,false)
            S.actionLabel(foot,"一键补领往日奖励",152,23,274,42,21,false,false)
            diamond(foot,286,5,"online_carry_red")
        else
            foot=D.word(p,"每日零点重置，广告券按当日联网时长结算",305,896,544,40,19,"#465D79")
        end
    end
end
