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
    local card=Blue.titledCard(mask,360,v.height/2,width or 610,h,"scroll_popup",title,"scroll_close",close,72,v.opt.bindPressFeedback)
    if h+32>v.height then card:SetStyle{scale=v.height/(h+32)} end
    return card,close
end
local function attr(p,y,key,n)
    text(p,names[key],179,y,227,23)
    local val=string.format("%.2f",n/100):gsub("0+$",""):gsub("%.$","")
    text(p,"+"..val.."%",436,y,185,26,"#B34514")
end
local function totals(v)
    local target=v.team and C.teams[v.team] or v.volume and C.volumes[v.volume]
    local range=target and S.reward[target.reward]
    local rows=S.attributes(v.st,range)
    local h=258+math.max(1,#rows)*54
    local card,close=dialog(v,range and (v.team and "本组属性" or "本卷属性") or "属性总览",h)
    local count=0
    if range then count=S.progress(v.st,target.reward)
    else for _,r in ipairs(C.volumes) do count=count+S.progress(v.st,r.reward) end end
    text(card,(range and range.name or "全部绘卷").."    已激活 "..count.." / "..(range and range.size or 324),305,118,542,25,W.gold)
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
local function portrait(p,c,x,y,w,h,mode,amount)
    local k=w/200
    box(p,x,y,w,h,color[c.frame],nil,14*k)
    image(p,S.art(c),x,y,w-6*k,h-6*k,10*k)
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
    local card,close=dialog(v,C.volumes[c.volume].name.." · "..c.name,1000)
    portrait(card,c,305,305,302,418)
    box(card,138,554,143,43,color[c.frame],nil,8)
    text(card,quality[c.frame].." "..c.star.."星",138,554,133,20,W.paper)
    text(card,"持有  "..amount.." 张",313,554,178,22)
    text(card,active and "已激活" or ready and "未激活" or "未获得",473,554,135,22,active and W.jade or W.ink)
    Blue.art(card,"js_bg_02",305,704,532,202)
    text(card,"绘卷激活效果",305,642,455,25)
    for i,a in ipairs(c.attr) do attr(card,652+i*60,a[1],a[2]+a[3]) end
    local note,label,run="激活效果已生效","返回卡册",close
    if ready then
        note,label="激活消耗   "..c.name.." ×"..c.cost,"激活"
        run=function() v.commit({op="activate",id=c.id},nil,function() detail(v,c) end) end
    elseif not active then
        note,label="秘境第 72 层起有机会获得本卷绘卷包","查看绘卷包"
        run=function() require("hero_scroll_trade").packs(v,c.volume) end
    elseif S.convertible(v.st,c) then
        note,label="每张可转化为 "..c.value.." 个绘卷碎片","重复转化"
        run=function() require("hero_scroll_trade").convert(v,c) end
    elseif amount>0 then
        note=c.frame==6 and "红色绘卷不可转化" or "本卷暂无转化收益，保留重复卡"
    end
    text(card,note,305,859,541,22,W.ink)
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
            gold(a,"第 "..t.openDay.." 天开放 · 还需 "..(t.openDay-v.scrollAge).." 天",163,166,275,20)
        else
            progress(a,151,164,245,n,81)
            if red or require("hero_scroll_tasks").red(v.st,i) then W.dot(a,625,8) end
        end
    end
    local trade=require("hero_scroll_trade")
    text(p,"已激活  "..total.." / 324",167,1117,255,24)
    btn(p,"scroll_pack","绘卷包",395,1118,156,65,function()trade.packs(v)end,"pale")
    btn(p,"scroll_convert","重复转化",581,1118,185,65,function()trade.convert(v)end)
    if trade.havePack(v.st,v.openVolumes) then W.dot(p,464,1095) end
end
local function grid(v,p)
    local t=v.team and C.teams[v.team] or C.volumes[v.volume]
    local n=S.progress(v.st,t.reward)
    local cap=v.team and 9 or 81
    image(p,head.."header_"..v.volume,360,189,636,173,14)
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
function M.show(v,p)
    v.scrollDay=require("hero_gear_battle").day()
    v.openVolumes,v.scrollAge=S.availability(v.st,v.scrollDay)
    if v.volume and v.volume>v.openVolumes then v.volume,v.team=nil,nil end
    require("hero_scroll_images").enter(v.volume,v.openVolumes)
    if v.volume then require("hero_realm_skin").titlePlate(v.page,"封神绘卷",111,47,198,34,51)
    else
        require("hero_fullscreen").title(v.page,"library")
        text(v.page,"封神绘卷",324,47,179,27,W.gold)
    end
    btn(v.page,"scroll_attr",v.volume and "属性详情" or "属性总览",508,48,154,57,function()totals(v)end,"pale")
    box(p,360,631,676,1078,{237,250,255,206},nil,16)
    if v.volume then grid(v,p) else list(v,p) end
end
function M.help(v)
    W.help(v,"绘卷",{
        {"收集绘卷","四卷各有九个主题，每个主题有九张人物卡。","秘境第 72 层起，每把钥匙分别判定已开放卷的掉落。","在绘卷列表点「绘卷包」开启。"},
        {"本卷任务","各卷开放后永久保留 105 档任务。每天只计最早未登满 21 天的卷，漏登顺延。",
            "同卷同星的普通包与专属包合计，兑换包不计。每激活一个完整主题计一组。",
            "点任务名称看各档奖励。「一键领取」只领本卷已达成的奖励。"},
        {"高星绘卷包","普通与蚀梦秘境共用本卷的掉落次数。第三池前 20 把不中，第 21 把起有机会掉落，120 把保底中池。",
            "第三池未命中次数跨天保留，每卷每天最多掉落 1 包。掉落四星包或五星包都会重置次数。"},
        {"激活属性","每张卡消耗一张激活，永久属性只计算一次。","集齐一组或一卷，点对应宝箱领奖。"},
        {"重复转化","前两卷已激活的非红色重复卡可转化为碎片。","金色、橙色需再次确认。碎片可在转化页进入商店兑换。"}
    })
end
M.dialog,M.portrait,M.quality=dialog,portrait,quality
return M
