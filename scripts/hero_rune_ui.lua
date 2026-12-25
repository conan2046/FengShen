-- 符文页与召唤结果复用神通弹窗、滚动和九宫底板。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local S=require("hero_skill")
local U=require("hero_skill_ui")
local textStyle=require("hero_skill_text")
local runeFx=require("hero_rune_fx")
local entry=require("hero_recruit_entry")
local recruitFx=require("hero_recruit_fx")
local R=require("hero_rune")
local C,P=R.cfg,R.cfg.pool
local gear=require("hero_gear_battle")
local day=gear.day
local p=U.parts
local box,word,icon,button,dot=p.box,p.word,p.icon,p.button,p.dot
local M={}
local red,muted,ink=0xa43f1a,0x90765d,0x502a14
local function state() return GD.main.heroResources end
local function save(ctx,req)
    local ok,res=GD.ChangeHeroResources("skills",tonumber(state().sequence.skills or 0)+1,req)
    if not ok then ctx.tip(tostring(res):gsub("^.-:%d+: ",""));return end
    ctx.refresh()
    return U.show(ctx.root,ctx),res
end
local function toggle(host,x,y,w,caption,on,fn,id)
    local b=box(host,x,y,w,72,nil,nil,nil,fn,id)
    local c=box(b,30,36,39,39,on and 0x7b9a58 or 0xfff6d6,8,0x71411e)
    if on then icon(c,45,20,20,49) end
    word(b,caption,w/2+31,36,w-52,70,21,ink,"left")
end
function M.seal(host,id,q,x,y,size,selected,dimmed)
    local fx=require("hero_rune_fx")
    local side=size*1.09
    fx.seal(host,x,y,side,q,selected)
    local a=icon(host,C.runes[id].icon,x,y,size*.72)
    if q==0 then a:SetStyle{opacity=.48} end
    if dimmed then fx.dimSeal(host,x,y,side) end
end
-- 镶嵌与共鸣使用同一尺寸和实际品质，共鸣投入状态只改变明暗。
function M.slotSeal(host,st,id,x,y,selected,dimmed)
    local q,lv,asc=R.info(st,id)
    M.seal(host,id,q,x,y,127,selected,dimmed)
    return q,lv,asc
end
local function grade(q) return R.names[q] or "未激活" end
local function paragraph(host,text,x,y,w,h,size,tint)
    return p.put(host,UI.Label{text=text,fontSize=size,fontColor=p.color(tint or ink),lineHeight=1.25,
        whiteSpace="normal",verticalAlign="middle",pointerEvents="none"},x,y,w,h)
end
local function guide(ctx,back)
    local a=p.popup(ctx,"符文说明",1030,back)
    for i,line in ipairs({
        "每门神通只可装配一枚符文。激活后获得常驻属性，装配对应神通和符文后，依次获得当前及以下品质的招式效果。",
        "获得更高品质的同名符文可直接突破。激活或突破后，同品质及以下的多余符文会化为该分支碎片，传奇符文保留用于飞升。",
        "消耗同名碎片可升级至300级。传奇符文最高飞升100阶。升级、突破与飞升的攻防生命加成无需装配。",
        "一键升级提升本门神通已激活的符文。勾选全部后，按神通顺序升级所有分支，不会消耗未激活的符文。"
    }) do
        paragraph(a,line,470,230+(i-1)*207,790,200,21)
    end
end
local function effectsList(host,id,q,y,h,access,limit)
    limit=limit or 4
    local effects=p.scroll(host,"rune_effects",470,y,802,h,access)
    local layout,total={},0
    for j=1,limit do
        local effect=R.tier(id,j).definitionCN
        layout[j]=textStyle.layout(effect,736,20,q>=j)
        total=total+#layout[j]*40+17
    end
    local space=math.max(0,h-total)/limit
    for j,lines in ipairs(layout) do
        local height=#lines*40+17+space
        local row=p.row(effects,800,height)
        if q>=j then box(row,27,height/2,26,26,R.colors[j],13,0x6b4726)
        else icon(row,35,27,height/2,39) end
        textStyle.draw(word,row,lines,55,height/2,736,20)
    end
end
local function advanceWindow(ctx,id,q,target,act)
    local card=R.tier(id,target)
    local a=p.popup({root=ctx.root},"符文突破",1020)
    local name=C.runes[id].nameCN.."·"..S.byId[C.runes[id].parent].name
    word(a,"将",108,176,60,56,21,ink)
    word(a,name,274,176,286,58,21,R.colors[q])
    word(a,"突破为",470,176,106,56,21,ink)
    word(a,name,670,176,286,58,21,R.colors[target])
    for i,t in ipairs({q,target}) do
        local x=i==1 and 262 or 678
        M.seal(a,id,t,x,289,124,false)
        word(a,grade(t).."　上限"..R.tier(id,t).limit.."级",x,385,374,51,20,R.colors[t])
    end
    require("hero_realm_skin").ornament(a,470/1.5,289/1.5,48,32,function(path)
        path({0,16,10,10,20,16,10,22},0xd99949)
        path({15,2,46,16,15,30,23,16},0xc47b32)
    end)
    word(a,"突破效果",470,448,446,52,22,ink)
    effectsList(a,id,q,626,274,ctx.access,target)
    M.seal(a,id,target,414,818,60,false)
    local have=R.count(state(),card.card)
    word(a,require("hero_detail_ui").amount(card.count,have),548,818,186,58,22,have<card.count and 0xb53020 or 0x186955)
    local confirm=button(a,470,916,265,"突破",function()act("activate")end,"rune_advance")
    dot(confirm,153,3)
end
local function inspect(ctx,item)
    return function(anchor)
        -- 道具提示带 zIndex，挂到通用浮层，避免打乱神通页同层控件的绘制顺序。
        require("hero_item_access_ui").detail(ctx.access.root,item,anchor)
    end
end

-- 没有成符时预览全部品质，不把精良档误当作已持有的目标。
local function activateWindow(ctx,s,id,target,back,confirm,summon)
    local card=R.tier(id,target or 1)
    local have=R.count(state(),card.card)
    local extra=target and target<=2 and 0 or 170
    local a=p.popup(ctx,"符文激活",1060+extra,back)
    word(a,C.runes[id].nameCN.." · "..s.name,470,176,800,61,29,R.colors[target] or ink)
    M.seal(a,id,target or 0,470,307,145,false)
    local quality=target and grade(target) or "品质随获得的符文而定"
    word(a,quality.."　上限 "..card.limit.." 级",470,422,800,50,23,0x8d5024)
    box(a,470,491,824,61,0xf3e2cc,12)
    word(a,target and "激活后获得" or "符文词条预览",470,491,580,56,25)
    effectsList(a,id,0,651+extra/2,222+extra,ctx.access,target)
    local row=box(a,470,836+extra,600,84,nil,nil,nil,target and inspect(ctx,card.card) or nil,"rune_cost_"..card.card)
    M.seal(row,id,target or 0,125,42,72,false)
    word(row,target and grade(target).."符文" or "同名符文",273,42,196,62,23)
    word(row,have.." / "..card.count,455,42,170,62,24,target and 0x236743 or red)
    if target then
        local b=button(a,470,941+extra,288,"激活",confirm,"rune_activate")
        dot(b,182,5)
    else
        button(a,470,941+extra,288,"前往召唤",summon,"rune_get")
    end
end

local function upgradeWindow(ctx,s,id,q,lv,asc,back,act)
    local st=state()
    local tier=R.tier(id,q)
    local legendary=q==4
    local a=p.popup(ctx,"符文详情",legendary and 1180 or 1060,back)
    M.slotSeal(a,st,id,149,203,false)
    word(a,lv.."级",149,299,150,46,25)
    word(a,C.runes[id].nameCN,430,180,370,62,34,R.colors[q],"left")
    box(a,765,180,214,52,0xf2e0c4,9)
    word(a,"上限 "..tier.limit.." 级",765,180,210,50,23,0x88522c)
    box(a,557,223,622,2,0xe6c7a2)
    local value=R.baseBonus(st,id)/100
    for i,name in ipairs({"攻击","防御","生命"}) do
        word(a,name..string.format(" +%g%%",value),339+(i-1)*219,270,214,56,24,0x88411a)
    end
    box(a,470,369,825,67,0xf3e2cc,11)
    word(a,"符文词条",470,369,360,64,27)
    effectsList(a,id,q,582,310,ctx.access)
    local nextLevel=lv<tier.limit and C.level[lv+1]
    local upgrade
    if nextLevel then
        local have,need=R.count(st,id),nextLevel.cost
        local bar=box(a,260,826,306,58,0xeddabb,13,0xac764b,inspect(ctx,id),"rune_cost_"..id)
        local w=math.min(1,have/need)*300
        if w>0 then box(bar,w/2,26,w,52,0xe8b361,10) end
        M.seal(bar,id,0,36,26,62,false)
        local label="碎片 "..GD.fmtNum(have).." / "..need
        word(bar,label,181,26,224,54,#label>17 and 19 or 22)
        if have>=need then upgrade=function()act("upgrade")end end
    end
    local b=button(a,260,927,306,nextLevel and "升级" or "已满级",upgrade,"rune_level")
    if upgrade then dot(b,195,5)
    elseif nextLevel then
        b.props.onClick=function()ctx.tip("还缺 "..(nextLevel.cost-R.count(st,id)).." 枚"..C.runes[id].nameCN.."碎片")end
        b:SetStyle{pointerEvents="auto"}
    end
    local worn=R.equipped(st,s.id)
    if worn==id then
        button(a,680,927,306,"卸下符文",function()act("removeRune")end,"rune_remove")
    else
        local bind=button(a,680,927,306,"装备符文",function()act("wear")end,"rune_bind")
        if not worn then dot(bind,195,5) end
    end
    if legendary then
        local nextAsc=C.ascend[asc+1]
        word(a,"飞升 "..asc.." 阶",170,1050,210,70,24)
        local ascend
        if nextAsc then
            local have=R.count(st,tier.card)
            local row=box(a,417,1050,270,84,nil,nil,nil,inspect(ctx,tier.card),"rune_cost_"..tier.card)
            M.seal(row,id,q,42,42,71,false)
            word(row,have.." / "..nextAsc.cost,175,42,175,64,23,have<nextAsc.cost and red or ink)
            if have>=nextAsc.cost then ascend=function()act("ascend")end end
        end
        local fly=button(a,705,1050,255,nextAsc and "飞升" or "已满阶",ascend,"rune_ascend")
        if ascend then dot(fly,161,5) end
    end
end

local function runeDetail(ctx,s,id)
    local st=state()
    local q,lv,asc=R.info(st,id)
    local better=R.options(st,id)
    local function back() M.details(ctx,s) end
    local submitted=false
    local function act(op)
        if submitted then return end
        submitted=true
        local nextCtx,res=save(ctx,{action=op,id=id,q=better})
        if not nextCtx then submitted=false;return end
        if op=="upgrade" or op=="ascend" then runeDetail(nextCtx,s,id)
        else M.details(nextCtx,s) end
        ctx.tip(res.fragments and res.fragments>0 and "已转化为 "..res.fragments.." 枚碎片" or
            ({wear="神通符文已装备",removeRune="符文已卸下",activate=q==0 and "符文已激活" or "突破成功",
              ascend="飞升成功",upgrade="升级成功"})[op])
    end
    if q==0 then
        activateWindow(ctx,s,id,better,back,function()act("activate")end,function()
            M.summon(ctx,nil,nil,function(current)runeDetail(current,s,id)end)
        end)
    elseif better then advanceWindow(ctx,id,q,better,act)
    else upgradeWindow(ctx,s,id,q,lv,asc,back,act) end
end
function M.details(ctx,s)
    local st=state()
    local worn=R.equipped(st,s.id)
    local all=tonumber(st.skills and st.skills.upgradeAll)==1
    local q=worn and R.info(st,worn) or 0
    local owned,ready=false,false
    local active=ctx.view.active[tostring(s.slot)]==s.id
    local a=p.popup(ctx,S.cfg.groups[s.slot].name.."神通",1570)
    local function again() M.details(ctx,s) end
    local spec=q>0 and R.tier(worn,q) or s
    p.tile(a,s.icon,150,212,145)
    word(a,s.name,556,171,589,61,30,red,"left")
    local cost=spec.fee>0 and "消耗 "..spec.fee.." 点灵韵" or spec.restore>0 and "恢复 "..spec.restore.." 点灵韵" or ""
    word(a,string.format("冷却 %g 秒　",spec.cd/1000)..cost,562,239,602,58,22,ink,"left")
    textStyle.draw(word,a,textStyle.layout(s.desc,808,21,true),66,370,808,21)
    box(a,470,504,825,84,0xf3e2cc,20)
    word(a,"神通符文",470,504,390,68,26)
    word(a,"符文总加成各门派共享",470,580,620,60,21,0x94633e)
    local help=box(a,828,504,78,78,nil,nil,nil,function()guide(ctx,again)end,"rune_guide")
    icon(help,39,39,39,60)
    for i,v in ipairs(s.variants) do
        local x=470+(i-(#s.variants+1)/2)*254
        local node=box(a,x,755,233,270,nil,nil,nil,function()
            local level=C.runes[v].unlock
            if tonumber(st.actor.level)<level then ctx.tip(level.."级解锁");return end
            runeDetail(ctx,s,v)
        end,"rune_"..v)
        local better,up,ascend=R.options(st,v)
        local have=R.info(st,v)>0
        if have then owned=true elseif better then ready=true end
        if have and not worn then runeFx.available(node,116,90) end
        local t,n,h=M.slotSeal(node,st,v,116,90,v==worn)
        local status=t==0 and (better and "待激活" or "未激活") or n.."级"..(h>0 and " · "..h.."阶" or "")
        if v==worn then status="已装备 "..status end
        word(node,status,116,187,232,50,20,v==worn and 0x397337 or ink)
        word(node,C.runes[v].nameCN,116,232,228,54,23,R.colors[t] or muted)
        if v==worn then runeFx.pointer(node,116,278) end
        local mark=better and t>0 and "可突破" or ascend and "可飞升"
        if mark then
            local tag=word(node,mark,152,23,155,51,20,0xffec94)
            tag:SetStyle{textStroke={width=3,color=p.color(0x983510)}}
        elseif up then runeFx.upgrade(node,181,31)
        elseif ctx.dots.runes[v] then
            -- 玉符右上折肩相对中心偏移 44，diamond 使用 720 宽坐标。
            dot(node,(116+44)/1.5,(90-44)/1.5)
        end
    end
    if worn then
        effectsList(a,worn,q,1110,336,ctx.access)
    else
        box(a,470,938,786,2,0xe2c69f)
        local msg=owned and "选择一枚符文启用" or ready and "选择一枚符文激活" or "请召唤获得符文"
        local empty=box(a,470,1105,800,262,nil,nil,nil,nil,owned and "rune_choose" or ready and "rune_ready" or "rune_summon_hint")
        if owned or ready then runeFx.choose(empty,400,75) end
        word(empty,msg,400,(owned or ready) and 166 or 130,740,74,31,(owned or ready) and 0xb55917 or 0x94633e)
    end
    toggle(a,330,1338,539,"一键升级所有符文",all,function()
        local nextCtx=save(ctx,{action="runeUpgradeScope",all=not all})
        if nextCtx then M.details(nextCtx,s) end
    end,"rune_all")
    -- 批量升级用分支 ID 定位所属神通，与装备状态无关。
    local id=s.variants[1]
    local _,total,levels=R.upgradePlan(st,id,all)
    local function bulk()
        if tonumber(state().sequence.skills or 0)~=tonumber(st.sequence.skills or 0) then return end
        local power=require("hero_power")
        local before=power.calculate(gear.panel())
        local nextCtx=save(ctx,{action="bulk",id=id,all=all})
        if not nextCtx then return end
        M.details(nextCtx,s)
        local game=require("gameui")
        game.CombatPowerBanner.SetPower(game.powerBanner,power.calculate(gear.panel()),before)
    end
    if levels>0 then word(a,"一键消耗 "..total.." 碎片",680,1338,372,60,20,ink,"right") end
    local b=button(a,209,1448,247,"一键升级",levels>0 and bulk or nil,"rune_bulk")
    if levels>0 then dot(b,150,5) end
    button(a,734,1448,226,active and "神通已装备" or "装备神通",not active and function()
        if save(ctx,{action="active",id=s.id,slot=s.slot}) then ctx.tip("神通已装配") end
    end or nil,"skill_equip")
end
M.save=save
function M.book(ctx)
    require("hero_synergy_ui").open(ctx)
end
-- 在原召唤窗上叠加，关闭后保留召唤方式、结果及当前页。
local cream,gold=0xfff1cd,0xffd479
local function layer(ctx,id)
    local sheet
    local function close() sheet:Destroy() end
    local height=ctx.modal.props.height
    sheet=box(ctx.modal,540,height/2,1080,height,nil,0,nil,close,id)
    return sheet,close,ctx.modal.cardCenter-884
end
local function probability(ctx)
    local sheet,close,offset=layer(ctx,"rune_odds")
    local b=box(sheet,540,563+offset,820,420,0x492c20,20,0xc9904f,close)
    require("hero_realm_skin").closeButton(b,"rune_odds_close",close,ctx.bindPressFeedback)
    require("hero_realm_skin").ornament(sheet,592,229+offset/1.5,28,17,function(path)
        path({0,17,14,1,28,17},0x492c20,0xc9904f,2)
    end)
    word(b,"召唤概率",410,46,500,62,26,cream)
    local colors={0x80c9ff,0xe3a6ff,0xffda64,0xff9655}
    local fills={0x327ab6,0x8547ab,0xb4841e,0xcc5922}
    for i,n in ipairs(P.odds) do
        local y=111+(i-1)*57
        word(b,R.names[i],223,y,125,52,24,colors[i])
        box(b,472,y,350,47,fills[i],5)
        word(b,string.format("%g%%",n/100),472,y,330,47,23,0xffffff):SetStyle{
            textStroke={width=2,color="#452413"}}
    end
    word(b,"第"..P.minorAt.."次必得史诗或传奇，第"..P.majorAt.."次必得传奇",410,343,798,48,19,cream)
    word(b,"获得传奇后重新计数，次日保留进度",410,384,798,48,19,gold)
end

local function purchase(ctx,n,back)
    local st=state()
    local limit=R.buyLimit(st)
    local count=math.min(1,limit)
    local sheet,close,offset=layer(ctx,"rune_buy")
    sheet:SetStyle{backgroundColor={28,14,4,155}}
    local b=box(sheet,540,875+offset,788,516,0x492c20,22,0xc9904f,function()end)
    require("hero_realm_skin").closeButton(b,"rune_buy_close",close,ctx.bindPressFeedback)
    word(b,"购买唤法符卷",394,63,690,78,29,gold)
    word(b,"每卷 "..P.coin[2].." 金锭　已有 "..R.count(st,P.single[1]).." 卷",394,145,744,64,22,cream)
    local setQuantity=require("hero_detail_ui").quantity(b,338/1.5,235/1.5,118,74/1.5,25,true)
    require("hero_dialog").icon(b,P.coin[1],150,332/1.5,42)
    local total=word(b,"",435,332,317,72,22,cream)
    local function set(v)
        count=math.min(limit,math.max(1,v))
        setQuantity(count)
        local s=require("hero_detail_ui").amount(count*P.coin[2],R.count(st,P.coin[1]))
        total:SetText(s)
    end
    if limit>0 then
        button(b,190,235,88,"-",function()set(count-1)end,"rune_buy_minus")
        button(b,486,235,88,"+",function()set(count+1)end,"rune_buy_plus")
        button(b,617,235,134,"最大",function()set(limit)end,"rune_buy_max")
        set(count)
    else
        word(b,R.count(st,P.coin[1])<P.coin[2] and "金锭不足" or "符卷已达持有上限",394,235,698,78,25,gold)
        local s=require("hero_detail_ui").amount(P.coin[2],R.count(st,P.coin[1]))
        total:SetText(s)
        if R.count(st,P.coin[1])<P.coin[2] then total:SetStyle{fontColor=p.color(0xff9979)} end
    end
    button(b,243,437,237,"取消",close,"rune_buy_cancel")
    button(b,545,437,237,"确认购买",limit>0 and function()
        local nextCtx=save(ctx,{action="buyScroll",count=count,coins=count*P.coin[2]})
        if nextCtx then M.summon(nextCtx,n,nil,back) end
    end or nil,"rune_buy_confirm")
end

local function access(ctx,n,id,back)
    if ctx.playing then return end
    local function treasure()
        require("hero_coupon_ui").open(ctx.access,function(changed)
            if changed then M.summon(U.show(ctx.root,ctx),n,nil,back) end
        end)
    end
    if id==P.coin[1] then treasure();return end
    require("hero_item_access_ui").open(ctx.access,id,function(route)
        if route.buy then purchase(ctx,n,back)
        elseif route.treasure then treasure()
        else ctx.access.go(route) end
    end,{{name="快捷购买",action="购买符卷",buy=true},{name="藏宝阁",action="前往",treasure=true}})
end
local function header(ctx,a,n,d,back)
    local function wallet(id,x,key)
        local b=box(a,x,192,258,66,0x492c20,33,nil,function()access(ctx,n,id,back)end,key)
        local item=require("hero_reward_view").describe(id)
        p.put(b,require("hero_reward_ui").plainIcon(item,56),36,33,56,56)
        local balance=tostring(R.count(state(),id))
        word(b,balance,134,33,148,60,#balance>7 and 18 or 22,cream)
        require("hero_dialog").symbol(b,"plus",224/1.5,32/1.5,25)
    end
    wallet(P.single[1],197,"rune_scroll_plus")
    wallet(P.coin[1],480,"rune_coin_plus")
    local info=box(a,750,192,238,78,nil,0,nil,function()
        if not ctx.playing then probability(ctx) end
    end,"rune_chance")
    word(info,"召唤概率",91,39,180,70,23)
    require("hero_dialog").symbol(info,"info",187/1.5,39/1.5,29)
    local minor=d.counter<P.minorAt
    local row=p.put(a,UI.Row{alignItems="center",justifyContent="center",pointerEvents="none"},470,287,880,76)
    local function span(value,c)
        row:AddChild(UI.Label{text=value,fontSize=22,fontWeight="bold",fontColor=p.color(c or ink),
            whiteSpace="nowrap",pointerEvents="none"})
    end
    span("再召唤 ")
    span(tostring((minor and P.minorAt or P.majorAt)-d.counter),red)
    span(" 次，必得")
    if minor then span("【史诗】",0xa36a07);span("或") end
    span("【传奇】",0xd35217)
    span("符文")
end

local function rewards(ctx,parent,rows,drawButton,skip)
    local total=#rows
    local list=box(parent,470,703,813,710,nil,0,nil,function()end,"rune_results")
    list:SetStyle{backgroundColor={34,26,43,171}}
    local colors={0xa9ebff,0xeec4ff,0xffdf7b,0xffab71}
    local function show(animate)
        if ctx.playing then return end
        local content,height,scroll=list,710
        if total>10 then
            scroll=p.put(list,UI.ScrollView{id="rune_draw_scroll",scrollY=true,showScrollbar=false},406.5,355,813,710)
            if ctx.access and ctx.access.setupScroll then ctx.access.setupScroll(scroll) end
            height=((total+4)//5)*300
            content=UI.Panel{width=813,height=height,flexShrink=0,pointerEvents="none"}
            scroll:AddChild(content)
        end
        local bands={}
        -- 单抽居中，十连维持两行五列。两侧各两列、中间一列，三组共用原片段。
        for i=1,total==1 and 1 or 3 do
            bands[i]=box(content,406.5,height/2,813,height,nil,0,nil,nil,"rune_band_"..i)
            if scroll then recruitFx.clipRows(bands[i],scroll,300) end
        end
        local rowHosts={}
        for n,a in ipairs(rows) do
            local j=n-1
            local band=total==1 and 1 or j%5<2 and 1 or j%5==2 and 2 or 3
            if scroll and j%5==0 then
                for i,b in ipairs(bands) do rowHosts[i]=box(b,406.5,150+300*(j//5),813,300) end
            end
            local host=rowHosts[band] or bands[band]
            local x=total==1 and 406 or 86+160*(j%5)
            local y=total==1 and 269 or scroll and 90 or 124+276*(j//5)
            local name=C.runes[a.id].nameCN
            local skill=S.byId[C.runes[a.id].parent].name
            local size=total==1 and 172 or 105
            recruitFx.backlight(host,x,y,size,a.q-2,n)
            M.seal(host,a.id,a.q,x,y,size,false)
            if total==1 then
                word(host,grade(a.q).."　"..R.name(a.id),x,y+151,765,76,28,colors[a.q])
            else
                word(host,name,x,y+96,158,51,22,colors[a.q])
                word(host,skill,x,y+141,158,47,18,0xfff6da)
            end
            if a.fragments then word(host,"碎片 ×"..a.fragments,x,y+(total==1 and 223 or 186),total==1 and 420 or 160,52,total==1 and 24 or 18,0xffce80) end
        end
        if animate then
            ctx.playing=true
            local cover=box(list,406.5,355,813,710,nil,0,nil,function()
                if ctx.finish then ctx.finish() end
            end,"rune_cast")
            local function finish()
                entry.stop(ctx)
                ctx.playing,ctx.finish=false,nil
                cover:Destroy()
            end
            ctx.finish=finish
            local destroy=list.Destroy
            function list:Destroy()
                entry.stop(ctx)
                ctx.playing,ctx.finish=false,nil
                destroy(self)
            end
            entry.play(ctx,parent.heading,bands,drawButton,finish)
        end
    end
    show(not skip)
    word(parent,"多余的非传奇符文按已激活品质转为同名碎片",470,1097,856,60,19,muted)
end
local function stage(a,empty)
    local area=box(a,470,703,813,710,0xa2dbee,0,0xba8755)
    area:SetStyle{overflow="hidden"}
    p.put(area,UI.Panel{backgroundImage=GD.cfg.assets.bg,backgroundFit="cover",pointerEvents="none"},406.5,355,813,710)
    require("hero_rune_fx").altar(area)
    if not empty then icon(area,37,407,280,228) end
end
function M.summon(ctx,n,rows,back)
    local st=state()
    local prefs=st.skills or {}
    local skip=tonumber(prefs.skip)==1
    n=n or tonumber(prefs.drawCount or 1)
    local amount,why,d,item,missing=R.price(st,day(),n)
    if d.free<P.free and n~=1 then return M.summon(ctx,1,rows,back) end
    local a=p.popup(ctx,"符文召唤",1560,back and function()back(ctx)end)
    local function change(count)
        if ctx.playing then return end
        local nextCtx=save(ctx,{action="runeSettings",count=count or tonumber(prefs.drawCount or n),skip=skip})
        if nextCtx then M.summon(nextCtx,count or n,nil,back) end
    end
    local balance=R.count(st,item)
    header(ctx,a,n,d,back)
    stage(a,rows)
    if amount>0 then
        for i,k in ipairs({100,10}) do
            toggle(a,192+(i-1)*272,1178,247,k==10 and "十连召唤" or "百连召唤",k==n,
                function()change(n==k and 1 or k)end,"rune_times_"..k)
        end
    end
    toggle(a,744,1178,254,"跳过动画",skip,function()
        if ctx.playing then ctx.finish();return end
        skip=not skip
        change()
    end,"rune_skip")
    if amount==0 then
        word(a,"免费次数　"..(P.free-d.free).." / "..P.free,470,1263,810,68,23,why and red or ink)
    else
        require("hero_detail_ui").cost(a,item,amount,balance,470/1.5,842,420,42)
    end
    local function draw(coins)
        local nextCtx,res=save(ctx,{action="summon",day=day(),count=n,cost=amount,coins=coins})
        if nextCtx then M.summon(nextCtx,n,res.results,back) end
    end
    local function call()
        if ctx.playing then ctx.finish();return end
        if missing>0 then
            local coins=missing*P.coin[2]
            if coins>R.count(state(),P.coin[1]) then
                ctx.confirm("金锭不足","补齐 "..missing.." 卷需要 "..coins.." 金锭。","获取金锭",function()access(ctx,n,P.coin[1],back)end)
            else
                ctx.confirm("补足唤法符卷","还差 "..missing.." 卷，需 "..coins.." 金锭。\n是否补齐并召唤 "..n.." 次？",
                    "确认召唤",function()draw(coins)end)
            end
        elseif why then ctx.tip(why)
        else draw(0) end
    end
    local b=button(a,470,1370,306,amount==0 and "免费召唤" or n==1 and "召唤" or n==10 and "十连召唤" or "百连召唤",call,"rune_draw")
    if not why then dot(b,187,7) end
    word(a,"今日还可召唤 "..(P.limit-d.used).." 次　仅得本门符文",470,1482,842,58,20,muted)
    if rows then rewards(ctx,a,rows,b,skip) end
end
return M
