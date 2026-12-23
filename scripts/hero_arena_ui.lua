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
local function face(p,row,x,y,size)
    return put(p,UI.Panel{backgroundImage="image/monster_atlas_spine/icon/"..row.face..".png",
        backgroundFit="contain",pointerEvents="none"},x,y,size,size)
end
local function portrait(p,x,y,r)
    rect(p,x,y,r*2,r*2,{255,202,102,255},ink,r*1.5)
    local size=math.min(77,r*2-6)
    put(p,UI.Panel{backgroundImage="image/fengshen_ui/jinzha_portrait.png",
        backgroundFit="contain",pointerEvents="none"},x,y,size,size)
end
local function rankName(row)
    return row and (row.name or "未知对手") or "虚位以待"
end
local function nameOf(row)
    return rankName(row)..(row.bot and "（电脑）" or "")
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
    elseif id=="logs" or id=="defense" or id=="ranking" then return draw(id)
    elseif id=="profile" then return showProfile(c,row)
    elseif c.opt.arenaAction then return c.opt.arenaAction(id,row,c.api)
    elseif id=="rules" then c.opt.notify("挑战消耗虎符，按积分排名。每周日24时结算赛季。")
    elseif id=="ticket" then c.opt.notify("挑战虎符可从主线任务和征战掉落获得")
    else c.opt.notify("该功能暂未开放") end
end
local function tickets(p,v,x,y,prefix)
    prefix=prefix or ""
    rect(p,x,y,140,35,{65,38,31,239},{211,146,81,255},24)
    D.icon(p,rule.ticket,x-52,y,45)
    text(p,v.tickets.."/"..v.cap,x-3,y,72,23,cream)
    local b=Parts.face(p,x+53,y,34,34)
    rect(b,17,17,32,32,{255,203,113,255},ink,24)
    rect(b,17,17,18,4,ink,nil,1)
    rect(b,17,17,4,18,ink,nil,1)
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
    local hot=style=="red"
    Skin.ornament(b,w/2,h/2,w,h,function(_,box)
        box(1.5,1.5,w-3,h-3,13,hot and 0x922f20 or 0x99501c,0x492414,2.5)
        box(4,4,w-8,h-11,10,hot and 0xde5031 or 0xf7aa39,0xffca78,1.5,
            hot and 0xbf3924 or 0xe38325)
    end)
    return b
end
local function button(p,id,t,x,y,w,h,fn,style)
    local b=buttonFace(p,x,y,w,h,style)
    text(b,t,w/2,h/2-2,w-18,24,cream,true)
    tap(p,id,x,y,w,h,fn,b)
end
submit=function(op,uid,logId)
    local c=current
    c.busy=true
    local ok,receipt,err=pcall(c.api.execute,{revision=c.v.revision,day=c.v.day,op=op,uid=uid,logId=logId})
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
    elseif receipt.battle then
        if c.opt.arenaResult then c.opt.arenaResult(receipt)
        else
            local heading=string.format("%s　积分 %+d",receipt.battle.won and "挑战胜利" or "挑战失败",receipt.delta)
            Reward.enqueue(c.opt.root,true,receipt,false,heading)
        end
    elseif op=="defense" then c.opt.notify("防守阵容已保存")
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
    text(p,rankName(row),x,y+44,w-24,22,cream,true)
    if row then
        title(p,row.title,x,y+80)
        text(p,row.score,x,y+117,142,27,cream,true)
        tap(p,"podium"..i,x,y-30,w-10,300,function()action("profile",row)end)
    end
end
local function main(p,v)
    local scene=put(p,UI.Panel{overflow="hidden",borderRadius=20,backgroundColor={99,184,212,255}},360,485,594,563)
    put(scene,UI.Panel{backgroundImage="image/fengshen_ui/approved_background.png",backgroundFit="fill",
        pointerEvents="none"},297,528,594,1056)
    rect(scene,146,31,264,36,{20,60,78,204},nil,26)
    rect(scene,33,31,26,26,cream,nil,20)
    text(scene,"i",33,30,24,18)
    text(scene,"每周日 24 时结算赛季",156,31,224,20,cream)
    for _,i in ipairs({2,3,1}) do pedestal(scene,v.top[i],i) end
    tap(scene,"rules",146,30,264,48,function()action("rules")end)
    rect(scene,297,504,596,126,{36,84,90,255},ink,1)
    rect(scene,297,502,594,114,{37,68,75,255},{221,172,112,255},1)
    rect(p,360,485,594,563,{0,0,0,0},ink,20)
    for _,r in ipairs({{"logs",131,"战报"},{"defense",508,"防守",9},{"rewards",598,"奖励",5}}) do
        local id,x=r[1],r[2]
        local b=Parts.face(p,x,709,82,96)
        rect(b,41,34,64,64,{169,97,48,255},ink,48)
        rect(b,41,31,64,64,{255,206,119,255},ink,48)
        rect(b,41,31,52,52,{255,239,187,255},brown,40)
        if r[4] then glyph(b,r[4],41,30,48) else D.icon(b,102,41,30,48) end
        text(b,r[3],41,78,78,21,cream,true)
        if id=="logs" and v.unread or id=="rewards" and v.hasReward or id=="defense" and not v.saved then
            require("hero_auto_fx").diamond(b,67,8,"arena_dot_"..id)
        end
        tap(p,id,x,709,82,96,function()action(id)end,b)
    end
    local b=Parts.face(p,360,641,138,138)
    rect(b,69,70,138,138,{124,51,32,255},ink,105)
    rect(b,69,67,130,130,{241,174,77,255},ink,100)
    rect(b,69,67,114,114,{187,67,49,255},{255,235,156,255},90)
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
        text(p,rankName(row),262,y,180,21)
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
        portrait(p,127,y-9,41)
        title(p,row.title,127,y+32)
        tap(p,"head"..i,127,y,110,104,function()action("profile",row)end)
        text(p,nameOf(row),270,y-33,154,21,ink,false,"left")
        text(p,"积分",216,y,48,18,brown)
        text(p,row.score,282,y,77,21,red,false,"left")
        glyph(p,12,207,y+32,26)
        text(p,amount(row.power),286,y+31,116,19,ink,false,"left")
        text(p,v.triple and "单次胜奖" or "胜利奖励",420,y-32,116,17,brown)
        for j,r in ipairs(v.wins) do
            D.reward(current.opt.root,p,r,389+(j-1)*62,y+11,53,nil,"arena_loot"..i.."_"..j)
        end
        button(p,"fight"..i,"挑战",568,y-1,135,60,function()submit("fight",row.uid)end,"red")
    end
    if #v.rivals==0 then text(p,"暂无对手，请刷新",360,590,480,23) end
    D.icon(p,rule.refreshItem,293,930,36)
    text(p,amount(v.cash),350,929,78,20,v.cash>=rule.refreshCost and green or red)
    text(p,"/ "..rule.refreshCost,422,929,72,20)
    button(p,"refresh","刷新",360,988,190,65,function()submit("refresh")end)
    if v.quick then
        rect(p,497,986,30,30,{255,237,198,255},brown,8)
        if v.triple then glyph(p,44,498,984,38) end
        text(p,"三倍消耗",567,985,102,21)
        tap(p,"toggle",552,985,160,64,function()submit("toggle")end)
        if v.triple then
            local n=rule.multiple
            D.icon(p,rule.ticket,114,985,39)
            text(p,v.tickets.." / "..n,178,984,99,23,v.tickets<n and red or green)
            text(p,v.tickets<n and "还差 "..(n-v.tickets).." 枚虎符" or "本次消耗",156,941,178,19,red)
        end
    end
end

local pages=require("hero_arena_pages")({text=text,tap=tap,face=face,nameOf=nameOf,title=title,
    portrait=portrait,rankName=rankName,buttonFace=buttonFace,
    amount=amount,button=button,action=action,tickets=tickets,glyph=glyph,submit=submit,
    navigate=function(page) draw(page) end})
showProfile=function(c,row)
    local d,err=c.api.profile(row.uid)
    if not d then return c.opt.notify(err) end
    local mask
    local function close() mask:Destroy() end
    local p
    p,mask=c.card(85,1097,"防守资料","profile",close)
    pages.defense(c,p,d,true)
end
function M.active() return current~=nil end
function M.close()
    if current then
        local c=current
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
    local function card(y,height,name,id,close)
        local mask=put(c.root,UI.Panel{onClick=function()end,backgroundColor=id~="main" and {19,14,26,145} or nil},w/2,h/2,w,h)
        local p=D.card(mask,w/2,h/2-640+y+height/2,648,height,opt,"arena_"..id)
        Skin.heading(p,name,"arena_close_"..id,close,opt.bindPressFeedback)
        return put(p,UI.Panel{pointerEvents="box-none"},324,640-y,720,1280),mask
    end
    c.card=card
    local function back() if c==current then draw(false) end end
    if sub=="defense" then pages.defense(c,card(85,1097,"防守阵容",sub,back),c.api.defense())
    elseif sub=="ranking" then pages.ranking(c,card(135,999,"排行榜",sub,back))
    elseif sub=="daily" or sub=="weekly" then pages.rewards(c,card(123,984,"排名奖励","rewards",back),sub=="weekly")
    else
        main(card(129,1016,"封神擂台","main",M.close),v)
        if sub=="logs" then pages.logs(c,card(245,790,"战报",sub,back))
        elseif sub then rivals(card(198,874,"挑战","sub",back),v) end
    end
end
function M.open(opt,api)
    if current then return end
    D.prepare()
    Parts.prefetch()
    current={opt=opt,api=api}
    draw(false)
end
return M
