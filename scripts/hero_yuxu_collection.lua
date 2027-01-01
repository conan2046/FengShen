local Y=require("hero_yuxu")
local W=require("hero_yuxu_widgets")
local D=require("hero_dialog")
local UI=require("urhox-libs/UI")
local C=Y.cfg
local btn,text,tap,art=W.button,W.text,W.tap,W.art
local rect=D.rect
local Blue=require("hero_scroll_skin")
local M={}
local function value(b)
    local n=0
    for _,a in ipairs(b.attrs) do n=n+a[2] end
    return n
end
local function books(v,all,filter)
    local rows={}
    for _,b in pairs(v.data.p.books) do
        local show=not filter
        for _,a in ipairs(b.attrs) do if a[1]==filter then show=true end end
        if show and (all or v.completed and b.other and (not v.onlyNew or b.new==1) or not v.completed and not b.other) then
            rows[#rows+1]=b
        end
    end
    table.sort(rows,function(a,b)
        if not all then
            if ((a.reward or 0)>0)~=((b.reward or 0)>0) then return a.reward>0 end
            if a.new~=b.new then return a.new>b.new end
        end
        if (a.favorite or 0)~=(b.favorite or 0) then return a.favorite==1 end
        if value(a)==value(b) then return a.uid<b.uid end
        if v.asc and not all then return value(a)<value(b) end
        return value(a)>value(b)
    end)
    return rows
end
local function description(p,b,x,y,w)
    local parts={}
    for _,a in ipairs(b.attrs) do parts[#parts+1]=W.stat(a) end
    text(p,table.concat(parts,"　"),x,y,w,19,W.jade)
end
local function partner(v,b)
    local p=W.dialog(v,"选择封神书友",638)
    text(p,"单机拼合  ·  由封神书友提供另一卷",306,90,526,22,W.jade)
    for i,peer in ipairs(Y.partners(b)) do
        local y=181+(i-1)*151
        if i>1 then rect(p,306,y-75,546,1,"#A0C4E1") end
        W.grid(p,peer,93,y)
        text(p,peer.friend.." · "..Y.name(peer),300,y-39,288,20)
        description(p,peer,298,y+1,268)
        text(p,"合计奖励　封神石 ×"..peer.award,296,y+39,274,18,W.gold)
        btn(p,"peer"..i,"拼合",505,y,125,56,function()
            v.commit({op="combine",uid=b.uid,peer=i},function(r)
                local item=r.book
                local rows={}
                for j,name in ipairs({"攻击","防御","生命"}) do rows[j]={name,r.before[j],item.base[j]} end
                v.completed=true;v.onlyNew=false;v.draw()
                v.play(item.plus==1 and "plus" or "combine",{left=r.left,right=r.right,book=Y.icon(item),
                    name=Y.name(item),rows=rows})
            end)
        end,"gold")
    end
    text(p,"供奉中的残卷拼合后保留原席位",306,584,535,19,W.gold)
end
local function remove(v,b)
    local card,close=W.dialog(v,"移出秘卷",345)
    text(card,"确定移出「"..Y.name(b).."」吗？",306,105,515,25)
    text(card,"基础属性保留，移出后无法恢复此书。",306,169,515,22,W.red)
    btn(card,"cancel","取消",182,261,154,56,close,"pale")
    btn(card,"remove","确认移出",430,261,154,56,function()v.commit({op="remove",uid=b.uid})end)
end
local function details(v,b)
    local card=W.dialog(v,"典籍详情",590)
    art(card,Y.icon(b),306,142,135,128)
    text(card,Y.name(b).."　"..C.quality[b.q].name,306,242,542,25,W.gold)
    for j,a in ipairs(b.attrs) do text(card,W.stat(a),306,262+j*44,481,23,W.jade) end
    local seat=Y.seatOf(v.data.p,b.uid)
    text(card,seat and "正在第 "..seat.." 席供奉" or "尚未供奉",306,442,518,20)
    if b.other then
        btn(card,"favorite",b.favorite==1 and "取消收藏" or "收藏",185,512,163,57,function()
            v.commit({op="favorite",uid=b.uid})
        end,"gold")
        btn(card,"discard","移出",425,512,163,57,function()
            if b.reward>0 or b.favorite==1 or seat then return v.warn("请先领奖、取消收藏并取下供奉") end
            remove(v,b)
        end,"pale")
    else
        btn(card,"pair","选择书友",306,512,186,57,function()partner(v,b)end)
    end
end
function M.combine(v)
    local p,d=v.page,v.data
    local rows=books(v)
    Blue.art(p,"qc_bg_02",360,554+v.extra/2,670,875+v.extra)
    if #rows==0 then
        art(p,"book_c1",360,425+v.extra/2,154,136)
        local y=565+v.extra/2
        if not v.completed then
            text(p,"还没有可拼合的残卷",360,y,550,25)
            btn(p,"toRead","前往研读",360,y+100,182,60,function()v.switch(1)end)
        elseif d.combined>0 then
            text(p,"没有新增秘卷",360,y,550,25)
            D.link(p,"yx_all_books","查看全部秘卷",360,y+80,198,60,24,function()v.onlyNew=false;v.draw()end)
        elseif d.pending>0 then
            D.emptyLink(p,"yx_to_combine","暂无秘卷，可拼合已有残卷，",360,y,620,function()
                v.completed=false
                v.draw()
            end)
        else
            D.emptyLink(p,"yx_to_read","暂无秘卷，可先研读获得残卷，",360,y,620,function()v.switch(1)end)
        end
    else
        local list=W.list(v,p,"collection",360,516+v.extra/2,644,786+v.extra)
        for i,b in ipairs(rows) do
            local row=W.row(list,644,157)
            if i>1 then rect(row,322,1,610,1,"#A0C4E1") end
            W.grid(row,b,70,78)
            tap(row,"detail"..b.uid,252,78,495,143,function()details(v,b)end)
            local title=Y.name(b)..(b.favorite==1 and "  ·  已收藏" or "")..(Y.seatOf(d.p,b.uid) and "  ·  供奉中" or "")
            text(row,title,300,34,339,23,W.gold)
            text(row,"攻击 +"..b.base[1].."　防御 +"..b.base[2].."　生命 +"..b.base[3],300,76,346,18)
            rect(row,301,117,332,35,"#CDE5FA",nil,10)
            description(row,b,301,117,325)
            local reward=b.reward or C.quality[b.q].award[2]
            if reward>0 then
                text(row,b.other and "奖励" or "己方",493,40,52,17,W.gold)
                D.icon(row,103,537,40,32)
                text(row,"×"..reward,585,40,71,19)
            end
            if not b.other then
                btn(row,"combine"..b.uid,"拼合",549,101,134,54,function()partner(v,b)end,"gold")
            elseif b.reward>0 then
                btn(row,"claim"..b.uid,"领取",549,101,134,54,function()v.commit({op="reward",uid=b.uid})end)
                W.dot(row,612,78)
            else
                btn(row,"manage"..b.uid,"管理",549,79,134,54,function()details(v,b)end,"pale")
            end
        end
    end
    p=D.put(p,UI.Panel{pointerEvents="box-none"},360,640+v.extra,720,1280)
    rect(p,360,913,621,1,"#A0C4E1")
    local counter=v.completed and ("已拼合  "..d.combined.." / "..Y.rule.capacity) or ("待拼合  "..d.pending.." / "..Y.rule.pending)
    text(p,counter,156,951,215,21,W.jade)
    art(p,"stats",559,949,32)
    text(p,"统计",617,950,89,21,W.jade)
    tap(p,"summary",603,947,155,63,function()
        local rows={}
        for i,name in ipairs({"攻击","防御","生命"}) do
            rows[i]={name,"+"..(d.p.base[i]*(10000+d.jade.base)//10000)}
        end
        require("hero_detail_ui").attributes(v.opt,{
            {title="古籍进度",rows={{"完成研读",d.p.done.." 本"},{"待拼合",d.pending.." 本"},{"珍藏秘卷",d.combined.." 本"}}},
            {title="累计基础属性  ·  含天机玉简",rows=rows}
        },function(h)return W.dialog(v,"古籍统计",h)end)
    end)
    art(p,"request",78,1041,54)
    text(p,"封神书友",78,1091,122,18)
    tap(p,"friends",78,1057,128,121,function()
        W.info(v,"封神书友",{"单机版由封神书友提供另一卷。","点待拼合残卷旁的拼合，选择一位书友。","每本残卷有三位书友，重开后候选不变。","拼合完成后，在已拼合页领取封神石。"})
    end)
    btn(p,"sort",v.asc and "价值升序" or "价值降序",569,1052,183,58,function()v.asc=not v.asc;v.draw()end,"pale")
    if v.completed then W.check(p,"new","只看新增",237,1051,v.onlyNew,function()v.onlyNew=not v.onlyNew;v.draw()end) end
    for i,s in ipairs({"未拼合","已拼合"}) do
        btn(p,"group"..i,s,247+(i-1)*226,1143,209,60,function()v.completed=i==2;v.draw()end,
            (i==2)==v.completed and "gold" or "pale")
    end
    if v.unclaimed then W.dot(p,572,1119) end
end
local function choose(v,i,filter)
    local d=v.data
    local current=d.p.team[tostring(i)] or 0
    local card=W.dialog(v,"第 "..i.." 席供奉",877)
    local rows=books(v,true,filter)
    local label=filter and Y.attr(filter) or "全部属性"
    btn(card,"filter",label.."  >",158,104,222,55,function()
        local nextId=d.exp.allLimit[1][1]
        if filter then
            for j,a in ipairs(d.exp.allLimit) do
                if a[1]==filter then nextId=d.exp.allLimit[j+1] and d.exp.allLimit[j+1][1];break end
            end
        end
        choose(v,i,nextId)
    end,"pale")
    if current~=0 then
        btn(card,"unseat","取下",483,104,142,55,function()v.commit({op="seat",seat=i,previous=current,uid=0})end,"gold")
    end
    local list=W.list(v,card,"available",306,480,558,657)
    if #rows==0 then
        if d.pending+d.combined>0 then
            text(card,"暂无匹配典籍",306,438,516,23)
            D.link(card,"yx_clear_filter","查看全部典籍",306,510,198,60,24,function()choose(v,i)end)
        else
            D.emptyLink(card,"yx_seat_read","暂无可供奉典籍，研读完成后可供奉，",306,456,542,function()v.switch(1)end)
        end
    end
    for j,b in ipairs(rows) do
        local row=W.row(list,558,135)
        if j>1 then rect(row,279,1,520,1,"#A0C4E1") end
        local seat=Y.seatOf(d.p,b.uid)
        art(row,Y.icon(b),60,67,96,93)
        text(row,Y.name(b)..(b.favorite==1 and " · 收藏" or ""),264,33,284,22,W.gold)
        for k,a in ipairs(b.attrs) do text(row,W.stat(a),264,34+k*(#b.attrs==3 and 26 or 32),280,19,W.jade) end
        if seat then text(row,"第 "..seat.." 席",481,68,142,20,W.jade)
        else
            btn(row,"offer"..b.uid,current==0 and "供奉" or "替换",481,67,129,55,function()
                v.commit({op="seat",seat=i,uid=b.uid,previous=current},function(r)
                    if r.enter then v.draw("team",i) end
                end)
            end)
        end
    end
    text(card,"优先显示收藏的典籍，每本只能供奉一次",306,831,536,18,W.gold)
end
function M.team(v)
    local p,d=v.page,v.data
    if v.extra<0 then p=W.body(v,89) end
    art(p,"sky",360,539,720,900)
    -- 与前景书本共用同一条时间轴，先画光圈，再由莲台和加号自然遮挡。
    require("hero_yuxu_fx_view").attach(p,"yx_seat_rings","back",v.fx)
    local pts={{360,246},{167,492},{553,492},{174,814},{546,814}}
    local slots,unlocked={},{}
    local occupied=0
    for _ in pairs(d.p.team) do occupied=occupied+1 end
    for i,pt in ipairs(pts) do
        local x,y=table.unpack(pt)
        local slot=C.slots[i]
        local b=d.p.books[tostring(d.p.team[tostring(i)])]
        local locked=d.level<slot.unlock[2]
        unlocked[i]=not locked
        art(p,"seat",x,y+49,184,102)
        rect(p,x,y-114,31,31,"#DBF0FF","#6795BE",26)
        text(p,i,x,y-114,30,17,W.gold)
        local label="可供奉"
        if locked then
            art(p,"lock",x,y-22,73,75)
            label=slot.unlock[2].."级解锁"
        elseif b then
            slots[i]=Y.icon(b)
            label="额外加成 +"..((slot.addAttr+(d.jade.seats[i] or 0))//100).."%"
            rect(p,x,y+103,217,36,"#DBF0FF","#6795BE",13)
            text(p,Y.name(b),x-13,y+103,176,19)
            D.put(p,require("hero_icon")("actions",1,42),x+87,y+103,28,28)
        else
            D.symbol(p,"slotPlus",x,y-26,38)
            if d.pending+d.combined>occupied then W.dot(p,x+29,y-54) end
        end
        rect(p,x,y+65,184,32,locked and "#566577" or "#205181",W.ink,11)
        text(p,label,x,y+65,180,19,W.paper)
        tap(p,"seat"..i,x,y,215,241,function()
            if locked then v.warn("角色达到 "..slot.unlock[2].." 级解锁") else choose(v,i) end
        end)
    end
    v.fx:play("team",{slots=slots,unlocked=unlocked,seat=v.enter,fromEmpty=v.enter~=nil})
    local extra=math.max(0,v.extra)
    Blue.art(p,"qc_bg_02",360,1064+extra/2,666,201+extra)
    text(p,"供奉总加成",342,988,234,23,W.gold)
    D.symbol(p,"help",432,988,30)
    local totals=Y.totals(d.p,d.jade)
    local rows={}
    local n,visible=0,math.min(6,2+math.floor(extra/65))
    for _,a in ipairs(d.exp.allLimit) do
        local id,max=a[1],a[2]*(10000+d.jade.cap)//10000
        local up=totals[id] or 0
        rows[#rows+1]={Y.attr(id),"+"..W.percent(up).." / "..W.percent(max)}
        if up>0 then
            if n<visible*2 then
                local x,y=198+n%2*322,1045+n//2*65
                text(p,Y.attr(id),x-65,y,153,20)
                text(p,"+"..W.percent(up),x+84,y,118,21,W.jade)
                W.bar(p,x,y+23,264,10,up/max)
            end
            n=n+1
        end
    end
    if n==0 then text(p,"点选空席，供奉典籍后激活词条",360,1081+extra/2,602,24,W.jade) end
    if n>visible*2 then text(p,"共 "..n.." 项",579,988,145,19,W.jade) end
    tap(p,"total",360,1064+extra/2,665,202+extra,function()
        require("hero_detail_ui").attributes(v.opt,{{title="各席位先分别增幅，再按研读等级封顶",rows=rows}},
            function(h)return W.dialog(v,"供奉总加成",h)end)
    end)
end
return M
