-- 只依赖擂台服务的视图和操作接口，不注册历练入口，不直接读写主档。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local D=require("hero_dialog")
local Skin=require("hero_realm_skin")
local Parts=require("hero_rift_skin")
local tile=require("hero_icon")
local Reward=require("hero_reward_ui")
local rule=require("hero_arena_config").rule
local put,rect=D.put,D.rect
local ink,cream=D.ink,D.white
local red,green,brown={168,57,33,255},{33,119,91,255},{129,76,34,255}
local M={}
local current,draw,submit,showProfile
local function text(p,s,x,y,w,n,color,stroke,align)
    s=tostring(s)
    local font=Theme.FontFace(nil,"bold")
    local size=n*1.3
    while size>17 and UI.MeasureTextWidth(s,Theme.FontSize(size),font)>w*1.5-4 do size=size-.5 end
    local label=D.label(s,size,color or ink,stroke and "#482411" or nil)
    label:SetStyle{textAlign=align or "center"}
    return put(p,label,x,y,w,n*1.52)
end
local function tap(p,id,x,y,w,h,fn,visual)
    local owner=current
    local page=owner.root
    local b=put(p,UI.Panel{id="arena_"..id,onClick=function(node)
        if current==owner and page==owner.root and not owner.busy then fn(node) end
    end},x,y,w,h)
    Parts.press(owner.opt,b,visual)
    return b
end
local function glyph(p,i,x,y,s)
    if Parts.glyph then return Parts.glyph(p,i+1,x,y,s) end
    local clip=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},x,y,s,s)
    put(clip,UI.Panel{backgroundImage="image/ui_atlases/hero_skills.png",backgroundFit="fill",pointerEvents="none"},
        (4-i%8)*s,(4-i//8)*s,s*8,s*8)
end
local function face(p,_,x,y,size)
    return put(p,UI.Panel{backgroundImage="image/monster_atlas_spine/icon/012.png",
        backgroundFit="contain",pointerEvents="none"},x,y,size,size)
end
local function portrait(p,x,y,r,row)
    local frame=tonumber(row.frame)
    if not require("hero_profile_config").frame[frame] then frame=0 end
    require("hero_profile_art").avatar(p,x,y,2*r,0,frame)
end
local function nameOf(row)
    return row and (row.name or "未知对手") or "虚位以待"
end
local function title(p,rank,x,y)
    local host=put(p,UI.Panel{pointerEvents="none"},x,y,110,30)
    local shade=Skin.badge(host,55,15,rank.stage)
    host:GetChildren()[1]:SetStyle{left=0,top=0,width=165,height=45}
    text(host,rank.name,55,15,80,18,shade[6],true)
end
local function action(id,row)
    local c=current
    if id=="rewards" then
        if c.v.hasReward then return submit("claim") end
        return draw("daily")
    elseif id=="logs" and c.v.unread then return submit("read")
    elseif id=="logs" or id=="ranking" then return draw(id)
    elseif id=="profile" then return showProfile(c,row)
    elseif c.opt.arenaAction then return c.opt.arenaAction(id,row,c.api)
    elseif id=="rules" then c.opt.notify("挑战消耗虎符，按积分排名。每周日 24 时结算周榜。")
    elseif id=="ticket" then require("hero_item_access_ui").show(rule.ticket)
    else c.opt.notify("该功能暂未开放") end
end
local function tickets(p,v,x,y,prefix)
    prefix=prefix or ""
    rect(p,x,y,140,35,{65,38,31,239},{211,146,81,255},24)
    D.icon(p,rule.ticket,x-52,y,45)
    text(p,v.tickets.."/"..v.cap,x-3,y,72,23,cream)
    local b=Parts.face(p,x+53,y,34,34)
    D.symbol(b,"plus",17,17,32)
    tap(p,prefix.."add",x+54,y,48,48,function()action("ticket")end,b)
    tap(p,prefix.."ticket",x-50,y,48,48,function()action("ticket")end)
end
local function amount(n)
    if not n then return "—" end
    if n>=1e8 then return string.format("%.2f亿",n/1e8) end
    if n>=1e4 then return string.format("%.2f万",n/1e4) end
    return tostring(math.floor(n))
end
local function buttonFace(p,x,y,w,h,style)
    local b=Parts.face(p,x,y,w,h)
    return require("hero_scroll_skin").paint(b,style~="red")
end
local function button(p,id,t,x,y,w,h,fn,style)
    local b=buttonFace(p,x,y,w,h,style)
    local offset=id=="ranking" and 20 or 0
    if offset>0 then require("hero_entry_icons").rank(b,39,h/2-2,38) end
    text(b,t,w/2+offset,h/2-2,w-18-offset*2,24,style=="red" and "#9C5920" or "#FFFFFF",style~="red")
    tap(p,id,x,y,w,h,fn,b)
end
local function arenaFight(c,req)
    req.count=req.op=="revenge" and 1 or c.v.count
    if c.v.tickets<req.count then return require("hero_item_access_ui").show(rule.ticket,req.count) end
    local player=c.api.defense()
    local rival,why=c.api.profile(req.uid)
    if not rival then return c.opt.notify(why) end
    local w,h=c.opt.sw/1.5,c.opt.sh/1.5
    local root=c.root
    local party={player,rival}
    local gold={255,213,112,255}
    local overlay,resultHint
    local function close()
        if current==c and c.root==root and not overlay then draw(c.sub) end
    end
    local function closeHint(layer)
        return text(layer,"点击关闭",w/2,h-115,350,27,cream,true)
    end
    local function closeStats()
        if not overlay then return end
        overlay:Destroy()
        overlay=nil
        resultHint:SetVisible(true)
    end
    local function showStats(battle)
        if overlay then return end
        local p
        p,overlay=c.card(154,972,"伤害统计","damage",closeStats,closeStats)
        resultHint:SetVisible(false)
        closeHint(overlay)
        local sides=require("hero_arena_duel").statistics(battle.events)
        rect(p,360,655,2,837,{206,166,108,255})
        for i,side in ipairs(sides) do
            local x=i==1 and 206 or 514
            local col=i==1 and green or red
            portrait(p,x,276,45,party[i])
            text(p,(i==1 and "我方 · " or "敌方 · ")..party[i].name,x,350,278,25,col)
            text(p,("总伤害  %.0f"):format(side.total),x,395,280,24,ink)
            if #side.rows==0 then text(p,"未施放技能",x,490,260,23,brown) end
            local pitch=math.min(106,math.floor(648/math.max(1,#side.rows)))
            local icon=math.min(68,pitch-12)
            for j,row in ipairs(side.rows) do
                local y=430+(j-.5)*pitch
                local skill=require("hero_skill").byId[row.id]
                local rate=side.total>0 and row.damage/side.total or 0
                rect(p,x,y,282,pitch-4,{250,231,196,255},{213,167,106,255},9)
                if skill then
                    Parts.glyph(p,40+({1,2,3,4,1})[skill.slot],x-96,y,icon)
                    Parts.glyph(p,skill.icon,x-96,y,icon*52/68)
                else
                    put(p,tile("home",9,125),x-96,y,icon*.94,icon*.94)
                end
                local compact=pitch<90
                text(p,skill and skill.name or row.id==6000 and "灵宠" or row.id==161000 and "坐骑入场" or row.id==161010 and "坐骑助战" or "降魔一击",x+36,y-(compact and 16 or 24),178,23,ink,false,"left")
                text(p,("%.0f"):format(row.damage),x+2,y+7,111,21,col,false,"left")
                text(p,("%.1f%%"):format(rate*100),x+90,y+7,75,18,brown,false,"right")
                local bar=y+(compact and 24 or 29)
                rect(p,x+37,bar,180,7,{214,191,152,255},nil,3)
                if rate>0 then rect(p,x-53+90*rate,bar,180*rate,7,col,nil,3) end
            end
        end
    end
    local function result(receipt)
        c.busy=false
        local win=receipt.battle.won
        local mask=put(root,UI.Panel{id="arena_result",backgroundColor={16,9,13,174},onClick=close,zIndex=0},w/2,h/2,w,h)
        local card=put(mask,UI.Panel{backgroundGradient={type="linear",direction="to-bottom",from={134,59,19,246},
            to={67,25,15,246}},pointerEvents="box-none"},w/2,h/2,720,508)
        for _,y in ipairs({0,508}) do rect(card,360,y,720,4,gold) end
        for _,dir in ipairs({-1,1}) do
            put(card,tile("rewards",16,86),360+dir*168,-9,62,62)
        end
        text(card,(receipt.skipped and "扫荡" or "战斗")..(win and "胜利" or "失败"),360,-12,310,56,gold,true)
        for i,d in ipairs(party) do
            local x=i==1 and 191 or 529
            portrait(card,x,105,61,d)
            text(card,d.name,x,191,255,25,cream,true)
            local change=receipt.delta
            text(card,i==1 and ("积分  %+d"):format(change) or (win and "落败" or "获胜"),x,232,200,23,
                (i==1)==win and gold or {255,154,126,255})
        end
        put(card,tile("home",9,125),360,128,88,88)
        text(card,receipt.count>1 and "三倍奖励" or "获得奖励",360,294,215,26,gold)
        for _,dir in ipairs({-1,1}) do rect(card,360+dir*174,294,134,2,gold) end
        for j,g in ipairs(receipt.grants) do
            local x=360+(j-(#receipt.grants+1)/2)*148
            D.reward(c.opt.root,card,g,x,390,98,nil,"arena_result_reward"..j)
            text(card,require("hero_reward_view").describe(g.itemId).name,x,465,138,21,cream)
        end
        local stats=Parts.face(card,631,419,117,58)
        Parts.plate(stats,"gold",58,29,111,48)
        text(stats,"统计",58,29,90,22,cream,true)
        tap(card,"stats",631,419,120,60,function() showStats(receipt.battle) end)
        resultHint=closeHint(mask)
    end
    local function dismiss()
        if c.mask then c.mask:Destroy();c.mask=nil end
    end
    local function modal(title,height)
        c.mask=put(root,UI.Panel{backgroundColor={10,9,15,180},onClick=dismiss},w/2,h/2,w,h)
        local p=D.card(c.mask,w/2,h/2,646,height,c.opt)
        Skin.heading(p,title,"arena_cancel",dismiss,c.opt.bindPressFeedback)
        return p
    end
    local function abandon(err)
        if c.request~=req then return end
        c.api.cancelFight(req)
        c.busy,c.fighting,c.request,c.mask=false,false,nil,nil
        close()
        if err then c.opt.notify(tostring(err)) end
    end
    if req.op=="sweep" then
        c.busy=true
        local ok,receipt,err=pcall(c.api.execute,req)
        c.busy=false
        if not ok then error(receipt) end
        if current~=c or root~=c.root then return end
        if not receipt then
            c.opt.notify(err)
            return draw(c.sub)
        end
        c.lobby:Destroy()
        c.lobby=nil
        return result(receipt)
    end
    c.lobby:Destroy()
    c.lobby=nil
    c.width,c.height,c.bottom=w,h,(c.opt.bottomInset or 0)/1.5
    c.game,c.busy,c.request=require("gameui"),true,req
    require("hero_rift_combat_ui").runWaves(c,req,{
        title="封神擂台",rival=rival.name,playerLabel=player.name.." · 战力 "..amount(player.power),
        prefix="arena",seconds=rule.seconds,actor={skills={active=player.battle.bar}},
        initialSpeed=2,
        valid=function()return current==c and root==c.root end,
        modal=modal,dismiss=dismiss,abandon=function() abandon() end,defeat=abandon,
        fail=function(err)abandon("对战中断");error(err)end,
        fight=function(play)
            req.play=play
            return c.api.execute(req)
        end,
        commit=function(q)
            c.request=nil
            result(q.result)
        end
    })
end
submit=function(op,uid,logId)
    local c=current
    local req={revision=c.v.revision,day=c.v.day,op=op,uid=uid,logId=logId}
    if op=="fight" or op=="sweep" or op=="revenge" then return arenaFight(c,req) end
    c.busy=true
    local ok,receipt,err=pcall(c.api.execute,req)
    c.busy=false
    if current~=c then return end
    if not ok then error(receipt) end
    if not receipt then
        c.opt.notify(err)
        local v=c.api.view()
        if v.revision~=c.v.revision or v.day~=c.v.day then draw(c.sub) end
        return
    end
    if op=="read" then draw("logs") else draw(c.sub) end
    if receipt.pages then
        for _,page in ipairs(receipt.pages) do Reward.enqueue(c.opt.root,true,page) end
    elseif op=="refresh" then c.opt.notify("已刷新对手") end
end
local palettes={{0xfff0a1,0xe59a39,0x743728,0xab3828},{0xdbfcff,0x81bdc8,0x1d4754,0x246472},
    {0xffe5b7,0xd98e50,0x623927,0x98542a}}
local function pedestal(p,row,i)
    local x=({297,109,485})[i]
    local y=i==1 and 230 or 287
    local w=i==1 and 200 or 179
    local h=450-y
    local hi,mid,dark,body=table.unpack(palettes[i])
    Skin.ornament(p,x,y-18+h/2,w,h,function(line,box)
        line({0,18,19,1,w-19,1,w,18,w,h,0,h},mid,0x482411,2)
        line({0,18,19,1,w-19,1,w,18},hi,0x482411,2)
        box(6,26,w-12,h-26,1,dark,0x482411,2)
        box(12,32,w-24,h-32,1,body,mid,2)
        box(-3,18,w+6,10,4,mid,0x482411,2)
        box(0,19,w,3,1,hi)
        for _,s in ipairs({1,-1}) do
            local a=s==1 and 14 or w-14
            line({a,33,a+22*s,33,a+22*s,39,a+7*s,39,a+7*s,53,a,53},mid)
        end
    end)
    if row then
        face(p,row,x-(i==1 and 14 or 0),y-({98,68,80})[i],i==1 and 212 or 175)
    end
    Skin.ornament(p,x,y+4,88,44,function(line)
        for _,s in ipairs({1,-1}) do
            line({44+s*12,21,44+s*42,15,44+s*35,24,44+s*27,27,44+s*35,28,44+s*27,34,44+s*12,34},mid,0x482411,2)
        end
        line({44,1,65,9,62,32,44,43,26,32,23,9},mid,0x482411,2)
        line({44,5,61,12,58,29,44,38,30,29,27,12},hi,dark,1.5)
    end)
    text(p,i,x,y+2,34,25)
    text(p,nameOf(row),x,y+44,w-24,22,cream,true)
    if row then
        title(p,row.title,x,y+80)
        text(p,row.score,x,y+117,142,27,cream,true)
        tap(p,"podium"..i,x,y-30,w-10,300,function()action("profile",row)end)
    end
end
local function main(p,v)
    local scene=put(p,UI.Panel{overflow="hidden",borderRadius=20,backgroundColor={99,184,212,255}},360,485,594,563)
    put(scene,UI.Panel{backgroundImage=require("data").assets.bg,backgroundFit="cover",
        pointerEvents="none"},297,281.5,594,563)
    rect(scene,146,31,264,36,{20,60,78,204},nil,26)
    D.symbol(scene,"info",33,31,27)
    text(scene,"每周日 24 时结算周榜",156,31,224,20,cream)
    for _,i in ipairs({2,3,1}) do pedestal(scene,v.top[i],i) end
    tap(scene,"rules",146,30,264,48,function()action("rules")end)
    rect(scene,297,504,596,126,{36,84,90,255},ink,1)
    rect(scene,297,502,594,114,{37,68,75,255},{221,172,112,255},1)
    rect(p,360,485,594,563,{0,0,0,0},ink,20)
    for _,r in ipairs({{"logs",131,"战报"},{"rewards",589,"奖励",5}}) do
        local id,x=r[1],r[2]
        local b=Parts.face(p,x,709,82,96)
        rect(b,41,34,64,64,{169,97,48,255},ink,48)
        rect(b,41,31,64,64,{255,206,119,255},ink,48)
        rect(b,41,31,52,52,{255,239,187,255},brown,40)
        if r[4] then glyph(b,r[4],41,30,48) else D.icon(b,102,41,30,48) end
        text(b,r[3],41,78,78,21,cream,true)
        if id=="logs" and v.unread or id=="rewards" and v.hasReward then
            require("hero_auto_fx").diamond(b,67,8,"arena_dot_"..id)
        end
        tap(p,id,x,709,82,96,function()action(id)end,b)
    end
    local b=Parts.face(p,360,641,138,138)
    rect(b,69,70,138,138,{124,51,32,255},ink,105)
    rect(b,69,67,130,130,{241,174,77,255},ink,100)
    rect(b,69,67,114,114,{187,67,49,255},{255,235,156,255},90)
    if v.challengeReady then
        require("hero_juling_fx").fireRing(b,69,69,138,"arena_challenge_fire")
    end
    put(b,tile("home",9,125),69,51,83,83)
    text(b,"挑战",69,98,112,32,cream,true)
    tap(p,"challenge",360,641,138,138,function()draw(true)end,b)
    tickets(p,v,360,734)
    rect(p,360,914,590,261,{240,219,185,255},{189,140,87,255},16)
    for i,x in ipairs({118,262,442,594}) do text(p,({"名次","玩家","称号","积分"})[i],x,809,100,20,brown) end
    for i=4,6 do
        local y,row=865+(i-4)*68,v.top[i]
        rect(p,360,y,572,62,{255,244,220,255},{196,152,101,255},10)
        Skin.ornament(p,118,y,40,40,function(line)line({20,0,40,20,20,40,0,20},0xf6deb3,0xb88649,2)end)
        text(p,i,118,y,40,21)
        text(p,nameOf(row),262,y,180,21)
        if row then
            title(p,row.title,442,y)
            text(p,row.score,594,y,94,22,red)
            tap(p,"rank"..i,360,y,572,62,function()action("profile",row)end)
        end
    end
    text(p,"我的排名",147,1088,110,21)
    text(p,v.rank>0 and v.rank or "未上榜",245,1088,90,23,red)
    button(p,"ranking","排行榜",387,1088,172,52,function()action("ranking")end)
    text(p,v.score,594,1087,102,26,red)
end
local function rivals(p,v)
    tickets(p,v,152,262)
    title(p,v.title,390,263)
    glyph(p,12,474,262,31)
    text(p,amount(v.power),555,261,120,22,{255,219,120,255},true)
    rect(p,360,598,600,599,{231,206,165,255},{180,124,66,255},16)
    for i,row in ipairs(v.rivals) do
        local y=362+(i-1)*118
        rect(p,360,y,584,110,{255,245,223,255},{195,152,98,255},12)
        portrait(p,127,y-9,41,row)
        title(p,row.title,127,y+32)
        tap(p,"head"..i,127,y,110,104,function()action("profile",row)end)
        text(p,nameOf(row),270,y-33,154,21,ink,false,"left")
        text(p,"积分",216,y,48,18,brown)
        text(p,row.score,282,y,77,21,red,false,"left")
        glyph(p,12,207,y+32,26)
        text(p,amount(row.power),286,y+31,116,19,ink,false,"left")
        text(p,v.triple and "三倍胜奖" or "胜利奖励",420,y-32,116,17,brown)
        for j,r in ipairs(v.wins) do
            D.reward(current.opt.root,p,r,389+(j-1)*62,y+11,53,nil,"arena_loot"..i.."_"..j)
        end
        local op=row.canSweep and "sweep" or "fight"
        button(p,op..i,row.canSweep and "扫荡" or "挑战",568,y-(v.sweepOpen and 12 or 1),135,60,
            function()submit(op,row.uid)end,"red")
        if v.sweepOpen then
            text(p,row.canSweep and "按实战结算" or ("已胜 %d/%d"):format(row.victories,rule.sweepWins),
                568,y+31,139,18,brown)
        end
    end
    if #v.rivals==0 then text(p,"暂无对手，请刷新",360,590,480,23) end
    require("hero_detail_ui").cost(p,rule.refreshItem,rule.refreshCost,v.cash,360,929,297,36,21)
    button(p,"refresh","刷新",360,988,190,65,function()
        if v.cash<rule.refreshCost then return require("hero_item_access_ui").show(rule.refreshItem,rule.refreshCost) end
        submit("refresh")
    end)
    if v.quick then
        rect(p,497,986,30,30,{255,237,198,255},brown,8)
        if v.triple then glyph(p,44,498,984,38) end
        text(p,"三倍挑战",567,985,102,21)
        tap(p,"toggle",552,985,160,64,function()submit("toggle")end)
        if v.triple then
            local n=rule.multiple
            require("hero_detail_ui").cost(p,rule.ticket,n,v.tickets,156,985,199,39,22)
            text(p,v.tickets<n and "还差 "..(n-v.tickets).." 枚虎符" or "本次消耗",156,941,178,19,red)
        end
    end
    if v.sweepOpen then
        text(p,("战胜同一对手 %d 次可扫荡，跳过演出，胜负按实战计算"):format(rule.sweepWins),360,1039,579,19,brown)
    end
end

local pages=require("hero_arena_pages")({text=text,tap=tap,face=face,nameOf=nameOf,title=title,
    portrait=portrait,buttonFace=buttonFace,
    amount=amount,button=button,action=action,tickets=tickets,glyph=glyph,submit=submit,
    navigate=function(page) draw(page) end})
showProfile=function(c,row)
    local d,err=c.api.profile(row.uid)
    if not d then return c.opt.notify(err) end
    local mask
    local function close() mask:Destroy() end
    local p
    p,mask=c.card(85,1097,"防守资料","profile",close)
    pages.profile(c,p,d)
end
function M.active() return current~=nil end
function M.close()
    if current then
        local c=current
        if c.request then c.api.cancelFight(c.request) end
        current=nil
        c.root:Destroy()
        if c.opt.arenaClosed then c.opt.arenaClosed() end
    end
end
draw=function(sub)
    local c=current
    local opt=c.opt
    local w,h=opt.sw/1.5,opt.sh/1.5
    local v=c.api.view()
    if c.root then c.root:Destroy() end
    c.v,c.sub=v,sub
    c.root=put(opt.root,UI.Panel{id="arena_root",zIndex=580,onClick=function()end,
        backgroundColor={16,14,26,189}},w/2,h/2,w,h)
    c.lobby=put(c.root,UI.Panel{pointerEvents="box-none"},w/2,h/2,w,h)
    require("hero_item_access_ui").bindShopReturn(c.root,function()draw(c.sub)end)
    local function card(y,height,name,id,close,onBlank)
        local mask=put(c.lobby or c.root,UI.Panel{onClick=onBlank or function()end,backgroundColor=id~="main" and {19,14,26,145} or nil},w/2,h/2,w,h)
        local center=h/2-640+y+height/2
        local p
        if id=="ranking" then
            p=require("hero_rank_ui").card(mask,w/2,center,648,height,"arena_"..id,name,"arena_close_"..id,close,opt)
        else
            p=D.card(mask,w/2,center,648,height,opt,"arena_"..id)
            Skin.heading(p,name,"arena_close_"..id,close,opt.bindPressFeedback)
        end
        return put(p,UI.Panel{pointerEvents="box-none"},324,640-y,720,1280),mask
    end
    c.card=card
    local function back() if c==current then draw(false) end end
    if sub=="ranking" then pages.ranking(c,card(135,999,"排行榜",sub,back))
    elseif sub=="daily" or sub=="weekly" then pages.rewards(c,card(123,984,"排名奖励","rewards",back),sub=="weekly")
    else
        main(card(129,1016,"封神擂台","main",M.close),v)
        if sub=="logs" then pages.logs(c,card(245,790,"战报",sub,back))
        elseif sub then rivals(card(198,874,"挑战","sub",back),v) end
    end
end
function M.open(opt,api)
    if current then return end
    Parts.prefetch()
    current={opt=opt,api=api}
    draw(false)
end
return M
