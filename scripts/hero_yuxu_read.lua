local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local Y=require("hero_yuxu")
local W=require("hero_yuxu_widgets")
local C,rule=Y.cfg,Y.rule
local Blue=require("hero_scroll_skin")
local text,tap,btn,art,rect=W.text,W.tap,W.button,W.art,D.rect
local function levelInfo(v,quality)
    local d=v.data
    local lines={quality and "单机宫殿按累计研读本数解锁祈愿品质" or "已完成 "..d.p.done.." 本，完成入库后提升等级"}
    for _,r in ipairs(quality and C.quality or C.exp) do
        if quality then
            lines[#lines+1]=string.format("%d 级　%s　%s",r.id,r.name,r.id==1 and "初始开放" or (r.limit.." 本"))
        else
            lines[#lines+1]=string.format("%d 级　%d 本　精力 %d　研读 %d 次",r.id,r.standardNum,r.localMaxEnergy,r.readMaxUse)
        end
    end
    W.info(v,quality and "宫殿等级" or "研读等级",lines)
end
local function video(v)
    local left=v.data.free
    if left<=0 then return v.warn("今天已领完") end
    local done=false
    v.busy=true
    v.game.gameShowAd(function(ok,_,appendCoupon)
        if done or not v.alive() then return end
        done=true
        v.busy=false
        if ok~=true then return v.warn("视频未完整播放，未发放回元葫芦") end
        v.commit({op="video",remaining=left,videoCompleted=true},appendCoupon)
    end,"yuxu_energy")
end
local function refill(v)
    local d=v.data
    local s=d.grid[v.slot]
    if not s.book or s.book.read==s.book.need then return v.warn("请选择研读中的典籍") end
    local max=math.min(d.potions,d.exp.localMaxEnergy-s.energy)
    if d.potions==0 then return v.source(rule.potionItem) end
    if max==0 then return v.warn("精力已满") end
    local p=W.dialog(v,"补充精力",410)
    D.icon(p,rule.potionItem,150,113,56)
    require("hero_item_access_ui").hit(p,rule.potionItem,150,113,66,62)
    text(p,"回元葫芦　持有 "..d.potions,350,113,312,22)
    local n=1
    local minusX,plusX=177,433
    local setQuantity=require("hero_detail_ui").stepper(p,minusX,plusX,196,26)
    local desc=text(p,"",306,255,482,21)
    local function set(k)
        n=math.min(max,math.max(1,k))
        setQuantity(n)
        desc:SetText("消耗 "..n.." 个　精力 "..s.energy.." -> "..(s.energy+n))
    end
    set(1)
    for i,kind in ipairs({"minus","plus"}) do
        tap(p,kind,i==1 and minusX or plusX,196,62,50,function()set(n+(i==1 and -1 or 1))end)
    end
    btn(p,"max","最大",520,196,88,50,function()set(max)end,"gold")
    btn(p,"use","确认补充",306,342,186,62,function()v.commit({op="refill",slot=v.slot,uid=s.book.uid,count=n})end)
end
local function visit(v)
    local d=v.data
    if d.empty==0 then return v.warn("研读格已满，请先完成研读") end
    if d.candles==0 then return v.source(rule.costItem) end
    local n=d.p.multi==1 and math.min(d.empty,d.candles) or 1
    v.commit({op="visit",count=n},function(r)
        v.slot=r.draws[1].slot
        v.play("visit",{draws=r.draws,skip=d.p.skip==1})
    end)
end
local function nextBookSlot(grid,current)
    -- 一键研读可能同时读满多本，优先让玩家连续入库。
    local first
    for offset=1,#grid-1 do
        local i=(current+offset-1)%#grid+1
        local s=grid[i]
        if s.open and s.book then
            if s.book.read>=s.book.need then return i end
            first=first or i
        end
    end
    return first
end
local function finish(v,b)
    local d=v.data
    v.commit({op="finish",slot=v.slot,uid=b.uid},function(r)
        local rows={}
        for i,label in ipairs({"攻击","防御","生命"}) do rows[i]={label,b.base[i],b.base[i]} end
        local a=r.book.attrs[1]
        local seq={}
        if r.level>d.lv then seq[#seq+1]={"level",{name=d.lv.." 级  ->  "..r.level.." 级"}} end
        if r.quality>d.q then seq[#seq+1]={"store",{name=d.q.." 级  ->  "..r.quality.." 级"}} end
        v.play("finish",{book=Y.icon(b),name=Y.name(b),rows=rows,stat=Y.attr(a[1]),after=a[2]/100,
            high=a[3]>=C.localRule[1].highRank,slot=nextBookSlot(v.data.grid,v.slot)},seq)
    end)
end
local function available(d,i)
    local s=d.grid[i]
    return s.open and s.book and s.book.read<s.book.need and s.energy>=rule.cost
end
local function energySource(v)
    require("hero_item_access_ui").show(183,rule.cost,{amount=v.data.grid[v.slot].energy,
        description="研读格精力会自动恢复，也可使用回元葫芦补充。",
        routes={{name="玉虚宫",action="补充精力",run=function()refill(v)end}}})
end
local function study(v,auto,manual)
    local d=v.data
    local i=v.slot
    if auto and not available(d,i) then
        for j=1,5 do if available(d,j) then i=j;break end end
    end
    local s=d.grid[i]
    if not available(d,i) then
        v.auto=false
        if auto and not manual then v.draw();return end
        if s.book and s.book.read<s.book.need and s.energy<rule.cost then return energySource(v) end
        if auto then v.draw();return end
        return refill(v)
    end
    v.slot=i
    v.commit({op="read",slot=i,uid=s.book.uid,progress=s.book.read,auto=auto},function(r)
        v.feedback:play("read",{gains=r.gains})
        if auto then v.delay=.13 end
    end)
end
local function action(v)
    if v.auto then v.auto=false;v.draw();return end
    local b=v.data.grid[v.slot].book
    if b and b.read>=b.need then return finish(v,b) end
    if v.data.p.auto==1 then
        v.auto=true
        study(v,true,true)
    elseif b then study(v,false) else visit(v) end
end
local function setting(v,k)
    v.commit({op="setting",key=k})
end
local function slot(v,p,i,s)
    local x=100+(i-1)*130
    W.grid(p,s.book,x,700,i==v.slot)
    if not s.open then
        art(p,"lock",x,696,47,50)
        text(p,rule.grid[i].."级",x,774,106,19,W.gold)
    else
        if not s.book then D.symbol(p,"slotPlus",x,700,38) end
        if s.book and (s.book.read>=s.book.need or s.energy>=5) or not s.book and v.data.candles>0 then W.dot(p,x+44,656) end
        Blue.art(p,"js_bg_02",x,774,109,30)
        D.icon(p,183,x-36,774,24)
        local label=text(p,"",x+13,774,79,17,W.jade)
        v.timers[i]=label
    end
    tap(p,"slot"..i,x,719,119,149,function()
        if not s.open then return v.warn("角色达到 "..rule.grid[i].." 级解锁") end
        v.slot=i;v.draw(s.book and "select" or nil)
    end)
end
return function(v)
    local p,d=v.page,v.data
    local s=d.grid[v.slot]
    local b=s.book
    art(p,"hall",360,360,720,540)
    for i,title in ipairs({"宫殿等级","研读等级"}) do
        local y=153+(i-1)*117
        rect(p,66,y,76,76,"#E8F7FF",W.ink,60)
        art(p,i==1 and "palace" or "book_c1",66,y-2,59,55)
        rect(p,66,y+33,58,24,W.jade,W.ink,11)
        text(p,(i==1 and d.q or d.lv).."级",66,y+33,54,16,W.paper)
        text(p,title,66,y+59,106,18,W.paper,W.ink)
        tap(p,"level"..i,66,y+14,108,106,function()levelInfo(v,i==1)end)
    end
    rect(p,102,550,164,92,{18,51,84,209},"#9BD2FB",16)
    W.check(p,"skip","跳过动画",46,530,d.p.skip==1,function()setting(v,"skip")end,true)
    W.check(p,"multi","一键祈愿",46,570,d.p.multi==1,function()setting(v,"multi")end,true)
    btn(p,"visit","祈愿",360,528,180,62,function()visit(v)end,"gold")
    local n=d.p.multi==1 and math.max(1,math.min(d.empty,d.candles)) or 1
    rect(p,360,589,140,39,{24,55,91,235},"#EFC578",21)
    D.icon(p,182,319,587,35)
    text(p,d.candles.." / "..n,379,588,95,20,W.paper)
    tap(p,"source",360,589,148,45,function()v.source(182)end)
    if d.empty>0 and d.candles>0 then W.dot(p,443,503) end
    rect(p,360,629,720,3,"#749BC6")
    -- 原画只覆盖 y90 至 y630。多出的高度留给下方详情与操作区。
    p=W.body(v,630)
    local extra=math.max(0,v.extra)
    v.fx.lower,v.feedback.lower=extra,extra
    for i,row in ipairs(d.grid) do slot(v,p,i,row) end
    Blue.art(p,"qc_bg_02",360,994+extra/2,668,367+extra)
    Blue.art(p,"js_bg_02",360,839,647,41)
    text(p,b and Y.name(b) or "空闲研读格",360,839,590,24,W.gold)
    local lower=p
    p=D.put(lower,UI.Panel{pointerEvents="box-none"},360,640+extra*.43,720,1280)
    if b then
        for i,title in ipairs({"攻击","防御","生命"}) do
            local y=844+i*48
            text(p,title,94,y,80,21)
            text(p,"+"..b.base[i],195,y,110,21,W.jade)
            if i<3 then rect(p,151,y+24,175,1,"#A8CBE7") end
        end
        rect(p,360,941,147,147,nil,"#A8CBE7",112)
        text(p,"每次研读消耗",562,912,191,20,W.gold)
        D.icon(p,183,517,959,39)
        require("hero_item_access_ui").hit(p,183,552,959,157,47,rule.cost,function()
            energySource(v)
        end)
        text(p,"精力 ×"..rule.cost,590,959,115,22,W.jade)
        p=D.put(lower,UI.Panel{pointerEvents="box-none"},360,640+extra*.8,720,1280)
        W.bar(p,360,1042,502,27,b.read/b.need)
        D.progressText(text(p,"研读进度　"..b.read.." / "..b.need,360,1042,380,18,W.paper,W.ink))
        D.symbol(p,"help",635,1042,30)
    tap(p,"tip",635,1042,52,50,function()
        W.help(v,"古籍研读",{
            {"研读与恢复","每 5 次及最后一次研读提升基础属性。","每格精力每 5 分钟恢复 1 点。"},
            {"入库与供奉","完成入库后，基础属性常驻生效。","供奉后，高级词条才会生效。"}
        })
    end)
    else
        D.symbol(p,"info",360,923,45)
        text(p,"消耗长明烛祈愿，获得上卷或下卷",360,991,590,23)
        text(p,"长明烛可在主城藏宝阁兑换",360,1036,562,20,W.jade)
    end
    p=D.put(lower,UI.Panel{pointerEvents="box-none"},360,640+extra,720,1280)
    W.check(p,"auto","一键研读",75,1125,d.p.auto==1,function()setting(v,"auto")end)
    local choice=v.auto and "停止研读" or b and (b.read>=b.need and "完成研读" or "研读") or "前往祈愿"
    btn(p,"read",choice,360,1126,176,62,function()action(v)end)
    for i,title in ipairs({"补充精力","免费领取"}) do
        local x=i==1 and 526 or 630
        if i==1 then D.icon(p,184,x,1110,46)
        else require("hero_entry_icons").video(p,x,1110,46) end
        if i==1 then D.symbol(p,"plus",x+22,1127,25)
        else
            rect(p,x+22,1127,46,23,W.jade,W.ink,10)
            text(p,d.free.."/"..rule.freeLimit,x+22,1127,42,15,W.paper)
        end
        text(p,title,x,1157,100,17)
        tap(p,"energy"..i,x,1122,98,96,function()if i==1 then refill(v) else video(v) end end)
    end
    v.fx:play(v.select and b and "select" or "idle",{book=b and Y.icon(b),slotX=100+(v.slot-1)*130,
        high=b and b.attrs[1][3]>=C.localRule[1].highRank})
    v.step=function()study(v,true)end
end
