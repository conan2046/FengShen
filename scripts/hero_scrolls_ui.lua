-- 藏经楼第三页。入口、主题和人物卡共享选中路径，返回只退一层。
local UI=require("urhox-libs/UI")
local W=require("hero_library_widgets")
local D=require("hero_dialog")
local Blue=require("hero_scroll_skin")
local S=require("hero_scrolls")
local C=S.cfg
local M={}
local color={[2]="#256AA4",[3]="#8246B0",[4]="#CD8A12",[5]="#D6601A",[6]="#BB2936"}
local quality={[2]="蓝色",[3]="紫色",[4]="金色",[5]="橙色",[6]="红色"}
local hunt=S.hunt
local names={[4]="攻击",[5]="防御",[6]="生命",[47]="最终增伤",[48]="最终减伤",[50]="附加伤害",
    [51]="持续伤害",[70]="暴击伤害",[71]="暴伤抗性",[75]="荆棘伤害",[100]="附伤抗性",[101]="荆棘抗性",[102]="持续抗性"}
local text,put,box,tap,btn=W.text,D.put,D.rect,W.tap,W.button
M.prize=D.prize or function(p,row,x,y,size,id,click)
    return D.reward(nil,p,row,x,y,size,click or function()end,id)
end
local function image(p,path,x,y,w,h,r)
    return put(p,UI.Panel{backgroundImage=path,backgroundFit="fill",borderRadius=r or 0,pointerEvents="none"},x,y,w,h)
end
local head="atlas:hero_scroll_headers:"
local function gold(p,s,x,y,w,size)
    text(p,s,x,y,w,size,"#FFF3C9","#1B334D")
end
local function progress(p,x,y,w,n,max)
    require("hero_progress_bar")(p,x,y,w,23,n/max,nil,"#FCBA38")
    D.progressText(text(p,n.." / "..max,x,y,w-5,18,"#FFF3C9","#1B334D"))
end
local function dialog(v,title,h,back,width)
    if v.mask then v.mask:Destroy() end
    local mask=tap(v.page,"scroll_mask",360,v.height/2,720,v.height,function()end)
    mask:SetStyle{backgroundColor={5,21,41,167}}
    v.mask=mask
    local function close()
        if v.mask~=mask then return end
        v.mask=nil
        mask:Destroy()
        if back then back() end
    end
    local card
    if v.volume==5 then
        width=width or 610
        card=Blue.card(mask,360,v.height/2,width,h,"scroll_popup","qc_bg_02")
        require("hero_realm_skin").titlePlate(card,title,width/2,0,utf8.len(title)>7 and 452 or 290,38)
        Blue.panelClose(card,"scroll_close",close,v.opt.bindPressFeedback)
    else
        card=Blue.titledCard(mask,360,v.height/2,width or 610,h,"scroll_popup",title,"scroll_close",close,72,v.opt.bindPressFeedback)
    end
    if h+32>v.height then card:SetStyle{scale=v.height/(h+32)} end
    return card,close
end
local function attr(p,y,key,n)
    text(p,names[key] or require("hero_attributes").definition(key).nameCN,179,y,227,23)
    local val=string.format("%.2f",n/100):gsub("0+$",""):gsub("%.$","")
    text(p,"+"..val.."%",436,y,185,26,"#B34514")
end
local function totals(v)
    local target=v.team and C.teams[v.team] or v.volume and C.volumes[v.volume]
    local range=target and S.reward[target.reward] or v.volume==5 and hunt or nil
    local rows=S.attributes(v.st,range)
    local h=258+math.max(1,#rows)*54
    local card,close=dialog(v,range and (v.team and "本组属性" or "本卷属性") or "属性总览",h)
    local count=0
    local first=range and range.start or 1
    local size=range and range.size or #C.cards
    for i=first,first+size-1 do if S.active(v.st,C.cards[i]) then count=count+1 end end
    text(card,(range and range.name or "全部绘卷").."    已激活 "..count.." / "..size,305,118,542,25,W.gold)
    Blue.art(card,"js_bg_02",305,(h+38)/2,546,h-242)
    for i,r in ipairs(rows) do attr(card,134+i*54,r.type,r.up+r.scale) end
    if #rows==0 then text(card,"激活人物卡后获得永久属性",305,185,506,22) end
    btn(card,"scroll_ok","确定",305,h-61,210,67,close)
end
local function rewards(v,target)
    local id=target.reward
    local r=S.reward[id]
    local n=S.progress(v.st,id)
    local card,close=dialog(v,"集齐奖励",490)
    text(card,r.name,305,132,480,30,W.gold)
    local rewards=S.rewards(v.st,id)
    for i,g in ipairs(rewards) do
        M.prize(card,g,305+(i-(#rewards+1)/2)*122,231,95,"scroll_prize"..i,function(anchor)
            require("hero_item_access_ui").detail(v.opt.root,g.itemId,anchor)
        end)
    end
    local claimed=S.claimed(v.st,id)
    text(card,"已激活   "..n.." / "..r.size,305,330,512,25,W.jade)
    local ready=n==r.size and not claimed
    btn(card,"scroll_claim",claimed and "已领取" or ready and "领取" or "尚未集齐",305,415,232,66,
        ready and function() v.commit({op="claim",id=id}) end or close,ready and "gold" or "pale")
end
local function huntArt(p,i,x,y,w)
    return put(p,UI.Panel{pointerEvents="none",backgroundFit="contain",
        backgroundImage=require("hero_reward_view").huntArt(i)},x,y,w,w)
end
local function huntCover(p,c,x,y,w,h)
    local panel=put(p,UI.Panel{pointerEvents="none",borderRadius=w*.065,overflow="hidden",
        backgroundColor=color[c.frame]},x,y,w,h)
    local sky=put(panel,UI.Panel{pointerEvents="none",overflow="hidden",borderRadius=w*.045},
        w/2,h*.395,w-5,h*.79-5)
    image(sky,"image/ui_bg/js_bg_01.jpg",(w-5)/2,(w-5)*.889,w-5,(w-5)*1.778)
    box(sky,w/2,h*.395,w,h*.79,color[c.frame].."30",nil,0)
    huntArt(panel,c.group-hunt.firstTeam+1,w/2,h*.397,w*.99)
    local r,g,b=color[c.frame]:match("#(..)(..)(..)")
    r,g,b=tonumber(r,16),tonumber(g,16),tonumber(b,16)
    put(panel,UI.Panel{pointerEvents="none",backgroundGradient={type="linear",direction="to-bottom",
        from={r,g,b,0},to={r,g,b,255}}},w/2,h*.65,w-3,h*.30)
end
local function portrait(p,c,x,y,w,h,mode,amount)
    local k=w/200
    if c.volume==5 then huntCover(p,c,x,y,w,h) else
        box(p,x,y,w,h,color[c.frame],nil,14*k)
        image(p,S.art(c),x,y,w-6*k,h-6*k,10*k)
    end
    if mode=="off" then
        box(p,x,y,w-6*k,h-6*k,{7,23,46,143},nil,10*k)
        gold(p,"未获得",x,y+40*k,w-18,21*k)
    elseif mode=="ready" then
        box(p,x,y+39*k,113*k,36*k,{91,35,10,220},nil,7*k)
        gold(p,"可激活",x,y+39*k,109*k,23*k)
        W.dot(p,x+w/2-6,y-h/2+7)
    end
    if amount~=nil and mode~="off" then
        box(p,x+w/2-38*k,y-h/2+26*k,52*k,28*k,{13,39,70,207},nil,7*k)
        gold(p,"×"..amount,x+w/2-38*k,y-h/2+26*k,49*k,18*k)
    end
    for i=1,c.star do
        image(p,head.."star",x+(i-(c.star+1)/2)*25*k,y+h/2-56*k,24*k,24*k)
    end
    gold(p,c.name,x,y+h/2-24*k,w-18,24*k)
end
local function detail(v,c)
    local active=S.active(v.st,c)
    local amount=S.amount(v.st,c.item)
    local ready=not active and amount>=c.cost
    local album=c.volume==5
    local title=album and C.teams[c.group].name or C.volumes[c.volume].name
    local card,close=dialog(v,title.." · "..c.name,1000)
    portrait(card,c,305,305,302,418)
    box(card,138,554,143,43,color[c.frame],nil,8)
    text(card,quality[c.frame].." "..c.star.."星",138,554,133,20,W.paper)
    text(card,"持有  "..amount.." 张",313,554,178,22)
    text(card,active and "已激活" or ready and "未激活" or "未获得",473,554,135,22,active and W.jade or W.ink)
    Blue.art(card,"js_bg_02",305,704,532,202)
    text(card,album and "绘章激活效果" or "绘卷激活效果",305,642,455,25)
    for i,a in ipairs(c.attr) do attr(card,652+i*60,a[1],a[2]+a[3]) end
    local note,label,run="激活效果已生效","返回卡册",close
    if ready then
        note,label="激活消耗   "..c.name.." ×"..c.cost,"激活"
        run=function() v.commit({op="activate",id=c.id},nil,function() detail(v,c) end) end
    elseif not active and album then
        note,label="在器灵秘境的蚀梦模式进入狩猎，提交战利品和钥匙","获取绘章"
        run=function()v.back("exchange")end
    elseif not active then
        note,label="器灵秘境第72层起有机会获得本卷绘卷包","查看绘卷包"
        run=function() require("hero_scroll_trade").packs(v,c.volume) end
    elseif S.convertible(v.st,c) then
        note,label="每张可转化为 "..c.value.." 个绘卷碎片","重复转化"
        run=function() require("hero_scroll_trade").convert(v,c) end
    elseif amount>0 then
        note=c.frame==6 and "红色绘卷不可转化" or "本卷暂无转化收益，保留重复卡"
    end
    if not active and not ready and not album then
        D.link(card,"scroll_rift_go",note,305,859,541,52,22,function()
            require("hero_scroll_tasks_ui").goRift(v)
        end)
    else text(card,note,305,859,541,22,W.ink) end
    btn(card,"scroll_action",label,305,928,236,72,run)
    if ready then W.dot(card,414,901) end
end
local function list(v,p)
    local total=0
    for i,t in ipairs(C.volumes) do
        local n,red=S.progress(v.st,t.reward)
        total=total+n
        local locked=i>v.openVolumes
        local a=tap(p,"scroll_volume"..i,360,225+(i-1)*244,632,227,function()
            if i>S.availability(v.st) then return v.warn(S.lockText(i)) end
            v.volume=i;v.draw()
        end)
        image(a,head.."volume_"..i,316,113.5,632,227,14)
        if locked then box(a,316,113.5,632,227,{8,26,51,114},nil,14) end
        box(a,43,56,32,60,"#A23827","#F6DA93",6)
        text(a,"卷",43,42,26,18,W.paper)
        text(a,({"一","二","三","四"})[i],43,68,26,18,W.paper)
        gold(a,t.name,163,55,207,43)
        text(a,t.story,141,111,244,21,W.paper,"#223854")
        if locked then
            box(a,163,166,283,41,{7,27,52,190},nil,10)
            local msg="第 "..t.openDay.." 天开放 · 还需 "..(t.openDay-v.scrollAge).." 天"
            if v.openVolumes==0 then
                local rule=require("hero_library").rule
                msg=i==1 and ("第"..rule.scrollDay.."天 · 主线"..rule.scrollTasks.."条") or "绘卷开放第"..t.openDay.."天开启"
            end
            gold(a,msg,163,166,275,20)
        else
            progress(a,151,164,245,n,81)
            if red or require("hero_scroll_tasks").red(v.st,i) then W.dot(a,625,8) end
        end
    end
    local trade=require("hero_scroll_trade")
    local ok,hint=S.huntOpen(v.st,v.scrollDay)
    for i=hunt.start,#C.cards do if S.active(v.st,C.cards[i]) then total=total+1 end end
    text(p,"已激活  "..total.." / "..#C.cards,117,1117,176,21)
    btn(p,"hunt_album","狩猎绘章",289,1118,156,65,function()
        if not ok then return v.warn(hint) end
        v.volume=5;v.draw()
    end,ok and "gold" or "off")
    if ok and S.huntDot(v.st,v.scrollDay) then W.dot(p,357,1095) end
    if v.openVolumes==0 then return end
    btn(p,"scroll_pack","绘卷包",448,1118,139,65,function()trade.packs(v)end,"pale")
    btn(p,"scroll_convert","重复转化",606,1118,151,65,function()trade.convert(v)end)
    if trade.havePack(v.st,v.openVolumes) then W.dot(p,509,1095) end
end
local function grid(v,p)
    local t=v.team and C.teams[v.team] or C.volumes[v.volume]
    local n=S.progress(v.st,t.reward)
    local cap=v.team and 9 or 81
    if v.volume==5 then
        box(p,360,189,636,173,"#244B72",nil,14)
        huntArt(p,v.team-hunt.firstTeam+1,588,188,164)
    else image(p,head.."header_"..v.volume,360,189,636,173,14) end
    gold(p,t.name,134,138,171,34)
    text(p,"集齐"..(v.team and "本组 9" or "全卷 81").." 张可领取",331,139,224,20,W.paper,"#24405E")
    for i,row in ipairs(S.rewards(v.st,t.reward)) do
        M.prize(p,row,92+74*(i-1),194,61,"scroll_reward"..i,function(anchor)
            require("hero_item_access_ui").detail(v.opt.root,row.itemId,anchor)
        end)
    end
    progress(p,201,245,281,n,cap)
    local chest=tap(p,"scroll_reward",414,214,117,117,function()rewards(v,t)end)
    image(chest,"atlas:hero_rewards:item_203",58,37,62,62)
    local done=S.claimed(v.st,t.reward)
    gold(chest,done and "已领取" or n==cap and "领取奖励" or "奖励预览",58,88,111,19)
    if not done and n==cap then W.dot(chest,86,16) end
    for j=0,8 do
        local x,y=146+j%3*214,431+j//3*290
        if v.team then
            local c=C.cards[(v.team-1)*9+j+1]
            local a=tap(p,"scroll_card"..(j+1),x,y,200,274,function()detail(v,c)end)
            local held=S.amount(v.st,c.item)
            portrait(a,c,100,137,200,274,S.active(v.st,c) and "on" or held>=c.cost and "ready" or "off",held)
        else
            local index=(v.volume-1)*9+j+1
            local team=C.teams[index]
            local count,red=S.progress(v.st,team.reward)
            local a=tap(p,"scroll_team"..(j+1),x,y,200,274,function()v.team=index;v.draw()end)
            box(a,100,137,200,274,color[team.frame],nil,14)
            image(a,S.art(S.byId[team.cover]),100,137,194,268,10)
            gold(a,team.name,100,210,182,26)
            local centerY=244
            progress(a,74,centerY,121,count,9)
            local reward=tap(a,"scroll_chest"..(j+1),164,centerY,67,60,function()rewards(v,team)end)
            if S.claimed(v.st,team.reward) then
                put(reward,require("ui_atlas_images").checkmark(),33,30,38,38)
            else image(reward,"atlas:hero_rewards:item_203",33,30,47,47) end
            if red then W.dot(a,196,6) end
        end
    end
end
local function huntPrizes(v,p,row,x,y,id)
    for i,g in ipairs(S.rewards(v.st,row.id)) do
        M.prize(p,g,x+70*(i-1),y,59,id.."_"..i,function(anchor)
            require("hero_item_access_ui").detail(v.opt.root,g.itemId,anchor)
        end)
    end
end
function M.milestones(v)
    local full=S.huntStatus(v.st)
    local p=dialog(v,"绘章收集奖励",1040,nil,628)
    text(p,"已集齐  "..full.." / "..hunt.teams.."  组",314,84,500,26)
    for i,row in ipairs(C.milestones) do
        local y=170+(i-1)*141
        local claimed=S.claimed(v.st,row.id)
        local ready=not claimed and full>=row.required
        if ready then box(p,314,y,550,133,"#FFF1CC",nil,12) end
        D.word(p,"集齐 "..row.required.." 组",186,y-36,260,43,28,W.ink,nil,"left")
        huntPrizes(v,p,row,84,y+24,"hunt_prize_"..i)
        if ready then
            btn(p,"hunt_claim"..i,"领取",500,y+18,143,59,function()
                v.commit({op="claim",id=row.id},nil,function()M.milestones(v)end)
            end)
        else
            text(p,claimed and "已领取" or "未达成",500,y+14,150,24,claimed and W.jade or W.ink)
        end
        if i<#C.milestones then box(p,314,y+71,518,2,"#A9D2E9") end
    end
    text(p,"紫霞莲台可在洞府激活和升星",314,998,534,22)
end
local function album(v,p)
    local full,_,nextRow,ready=S.huntStatus(v.st)
    box(p,360,188,636,173,"#244B72",nil,12)
    huntArt(p,1,589,187,164)
    gold(p,hunt.name,128,137,153,34)
    gold(p,"每集齐 3 组可领取",320,139,202,21)
    huntPrizes(v,p,nextRow or C.milestones[#C.milestones],91,195,"hunt_preview")
    progress(p,196,247,273,full,hunt.teams)
    local chest=tap(p,"hunt_rewards",455,211,116,117,function()M.milestones(v)end)
    image(chest,"atlas:hero_rewards:item_203",58,42,62,62)
    gold(chest,nextRow and "收集奖励" or "已领取",58,94,110,20)
    if ready then W.dot(chest,84,19) end
    local sc=W.list(v,p,"hunt_list",360,723,644,866)
    for j=0,hunt.teams//3-1 do
        local line=W.row(sc,644,279)
        for k=0,2 do
            local index=hunt.firstTeam+3*j+k
            local t=C.teams[index]
            local n,red=S.progress(v.st,t.reward)
            local function remember()v.albumOffset=select(2,sc:GetScroll())end
            local a=tap(line,"scroll_team"..index,108+k*214,130,176,246,function()
                remember()
                v.team=index;v.draw()
            end)
            huntCover(a,S.byId[t.cover],88,123,176,246)
            gold(a,t.name,88,193,168,24)
            progress(a,62,227,115,n,9)
            local claim=tap(a,"scroll_chest"..index,150,218,55,54,function()
                remember()
                rewards(v,t)
            end)
            if S.claimed(v.st,t.reward) then W.image(claim,"yes",27,27,34)
            else image(claim,"atlas:hero_rewards:item_203",27,27,44,44) end
            if red then W.dot(a,169,10) end
        end
    end
    if v.albumOffset then sc:SetScrollDirect(0,v.albumOffset) end
end
function M.show(v,p)
    v.scrollDay=require("hero_gear_battle").day()
    v.openVolumes,v.scrollAge=S.availability(v.st,v.scrollDay)
    if v.volume==5 then
        if not S.huntOpen(v.st,v.scrollDay) then v.volume,v.team=nil,nil end
    elseif v.volume and v.volume>v.openVolumes then v.volume,v.team=nil,nil end
    local images=require("hero_scroll_images")
    if v.volume==5 then images.enter(nil,0) else images.enter(v.volume,v.openVolumes) end
    if v.volume then require("hero_realm_skin").titlePlate(v.page,v.volume==5 and "狩猎绘章" or "封神绘卷",111,47,198,34,51)
    else
        require("hero_fullscreen").title(v.page,"library")
        text(v.page,"封神绘卷",324,47,179,27,W.gold)
    end
    btn(v.page,"scroll_attr",v.volume and "属性详情" or "属性总览",508,48,154,57,function()totals(v)end,"pale")
    box(p,360,631,676,1078,{237,250,255,206},nil,16)
    if v.volume==5 and not v.team then album(v,p)
    elseif v.volume then grid(v,p) else list(v,p) end
end
function M.help(v)
    if v.volume==5 then
        return W.help(v,"狩猎绘章",{
            {"获取绘章","在器灵秘境的蚀梦模式进入狩猎，提交战利品和金钥或银钥。每组对应一种猎物。",
                "已获得的绘章可以直接使用，重复卡保留在背包。"},
            {"激活属性","点一张绘章查看属性，消耗同名绘章一张，永久激活一次。",
                "竞技增伤和竞技减伤只在擂台生效。"},
            {"领取奖励","集齐并激活九张后，点击该组宝箱领奖。",
                "每完成三组可在收集奖励领取一枚紫霞莲台和其他道具，共六档。"}})
    end
    W.help(v,"绘卷",{
        {"收集绘卷","四卷各有九个主题，每个主题有九张人物卡。","器灵秘境第 72 层起，每把钥匙分别判定已开放卷的掉落。","在绘卷列表点「绘卷包」开启。"},
        {"本卷任务","各卷开放后永久保留 105 档任务。每天只计最早未登满 21 天的卷，漏登顺延。",
            "同卷同星的普通包与专属包合计，兑换包不计。每激活一个完整主题计一组。",
            "点任务名称看各档奖励。「一键领取」只领本卷已达成的奖励。"},
        {"高星绘卷包","器灵秘境的普通和蚀梦模式共用本卷的掉落次数。第三池前 20 把不中，第 21 把起有机会掉落，120 把保底中池。",
            "第三池未命中次数跨天保留，每卷每天最多掉落 1 包。掉落四星包或五星包都会重置次数。"},
        {"狩猎绘章","狩猎开放后可进入独立图鉴。激活绘章可领奖，重复绘章保留。"},
        {"激活属性","每张卡消耗一张激活，永久属性只计算一次。","集齐一组或一卷，点对应宝箱领奖。"},
        {"重复转化","前两卷已激活的非红色重复卡可转化为碎片。","金色、橙色需再次确认。碎片可在转化页进入商店兑换。"}
    })
end
M.dialog,M.portrait,M.quality=dialog,portrait,quality
return M
