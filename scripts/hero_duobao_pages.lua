-- 护法金身、太虚阵、祭炼宝鼎共用多宝殿的事务和弹窗栈。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local T=require("hero_duobao")
local P=require("hero_fullscreen")
local Blue=require("hero_scroll_skin")
local fx=require("hero_duobao_fx")
local dot=require("hero_auto_fx").diamond
local count=require("hero_rune").count
local put,box,txt,C=D.put,D.rect,P.text,T.cfg
local ink,jade,red,gray="#213F61","#166658","#99371F","#605F5D"
local function art(p,key,x,y,d,locked)
    return put(p,UI.Panel{backgroundImage="atlas:duobao:"..key,backgroundFit="contain",
        pointerEvents="none",opacity=locked and .42 or 1},x,y,d,d)
end
local function frame(p,x,y,w,h)
    Blue.art(p,"qc_bg_02",x,y,w,h)
end
local function meter(p,x,y,w,f)
    require("hero_progress_bar")(p,x,y,w,22,f)
end
local function pct(n) return string.format("%g%%",n/100) end
local function attrs(p,x,y,w,rows,locked,after)
    for i,r in ipairs(T.sum(rows)) do
        local a=y+43*(i-1)
        local col=locked and gray or jade
        local name=require("hero_attributes").definition(r.type).nameCN
        if i%2==1 then box(p,x,a,w,40,locked and "#DAE3EC" or "#D3EBFD",nil,7) end
        D.word(p,name,x-w*.27,a,w*.43,38,21,locked and gray or ink)
        local prev=after and after[r.type]
        if after then txt(p,prev and "+"..pct(prev) or "未解锁",x+w*.07,a,w*.26,37,20,prev and ink or gray) end
        txt(p,"+"..pct(r.up+r.scale),x+w*.34,a,w*.30,37,21,col)
    end
end
local function index(rows)
    local t={}
    for _,r in ipairs(T.sum(rows)) do t[r.type]=r.up+r.scale end
    return t
end
local parts={}
for i,r in ipairs(C.parts) do parts[i]=r end
table.sort(parts,function(a,b)return a.order<b.order or a.order==b.order and a.id<b.id end)
return function(api)
local tap,btn,dialog,help,draw=api.tap,api.btn,api.dialog,api.help,api.draw
local M={}
local function submit(v,q,label)
    if v.up then return end
    local ok,msg=api.change(v,q)
    if not ok or msg.duplicate then
        draw(v)
        v.opt.notify(not ok and tostring(msg) or "进度已变化，请重新确认")
        return
    end
    v.changed,v.up,v.clock=true,0,0
    draw(v)
    v.opt.notify(label,"success")
    return true
end
local function source(v,id,need)
    local extra=id==1903 and {{name="器灵",action="分解获取",page="power"}} or nil
    require("hero_item_access_ui").open(v.opt,id,function(route)
        if route.page=="power" then
            local spirit=require("hero_spirit")
            if not spirit.open(v.st) then v.opt.notify(spirit.lockHint(v.st));return end
            api.close(v)
            require("hero_spirit_ui").open(v.opt,function()v.back(true)end)
        else api.close(v);v.opt.go(route) end
    end,extra,need)
end
local function confirm(p,close,h,label,fn)
    D.button(p,"duobao_cancel","取消",184,h-68,true,close)
    D.button(p,"duobao_confirm",label,414,h-68,false,fn)
end
local function action(v,p,id,x,name,fn)
    Blue.shortcut(p,x,42,name,id=="all" and "info" or "help")
    tap(p,id,x,46,93,86,fn)
end
local function suit(v,i)
    local row=C.suit[i]
    local n,s,lv=T.suit(v.st)
    local p,close=dialog(v,row.name,708)
    local lines={"按目标生命上限造成真实伤害","削减目标生命上限，持续到战斗结束","追加基于自身攻击的真实伤害","提高助战概率，首次必定助战提前至9秒"}
    D.word(p,lines[i],299,120,514,47,23,ink)
    D.word(p,"需"..row.parts.."件  ·  已铸"..n.."件  ·  总计"..s.."星",299,173,497,47,22,n>=row.parts and jade or gray)
    for j,gate in ipairs(row.gates) do
        local on=lv[i]>=j
        local y=227+(j-1)*56
        box(p,299,y,510,50,on and "#D8EACD" or "#E2E0DB",nil,9)
        local amount=({pct(C.pvp[1].damage+100*j),pct(C.pvp[1].damage+100*j),
            pct(C.pvp[1].attack+10000*j),pct(C.pvp[1].odds+200*j)})[i]
        txt(p,j.."级    "..gate.."星    "..amount,242,y,339,48,22,on and jade or gray)
        txt(p,on and "已生效" or "未解锁",482,y,115,44,20,on and jade or gray)
    end
    D.button(p,"duobao_ok","知道了",299,635,false,close)
end
local function allParts(v)
    local _,_,got=T.attributes(v.st)
    local full={}
    for _,r in ipairs(parts) do
        if r.closed==0 then
            for _,a in ipairs(T.partAttrs(r.id,#C.stars)) do full[#full+1]=a end
        end
    end
    local current,max={},{}
    local prev=index(got)
    for _,a in ipairs(T.sum(full)) do
        local name=require("hero_attributes").definition(a.type).nameCN
        current[#current+1]={name,prev[a.type] and "+"..pct(prev[a.type]) or "未解锁",muted=not prev[a.type]}
        max[#max+1]={name,"+"..pct(a.up+a.scale)}
    end
    require("hero_detail_ui").attributes(v.opt,{{title="当前加成",rows=current},{title="十二件满星预览",rows=max}},
        function(h)return dialog(v,"金身属性",h)end)
end
local function forge(v,r,s,cost)
    local p,close=dialog(v,s<0 and "铸造金身" or "部件升星",715)
    fx.relic(p,v,299,171,112,function()return art(p,"part"..r.id,299,171,112)end)
    txt(p,r.name.."  ·  "..(s<0 and "铸成" or s.."星 -> "..(s+1).."星"),299,265,489,49,25,ink)
    attrs(p,299,327,508,T.partAttrs(r.id,s+1),false,index(T.partAttrs(r.id,s)))
    require("hero_detail_ui").cost(p,r.item,cost,count(v.st,r.item),299,536,380,52)
    confirm(p,close,715,s<0 and "铸造" or "升星",function()
        v.oldLevels=select(3,T.suit(v.st))
        submit(v,{op="forge",id=r.id,star=s},r.name..(s<0 and "已铸成" or "升至"..(s+1).."星"))
    end)
end
function M.guard(v,p)
    local space=v.extra
    local scene=v.body
    local paper=put(scene,UI.Panel{pointerEvents="none"},360,427,720,720)
    P.mount(paper,"js_bg_01")
    P.title(p,"guard",0)
    action(v,p,"help",659,"说明",function()
        help(v,"护法金身",{
            {"铸造与升星","每件消耗同组神石，铸成后为零星。","同组都达到当前星级后方可升星。","封神擂台周榜前50名可获得四种神石。"},
            {"金身助战","件数解锁助战，总星数强化助战。","对战每3秒判定一次，基础概率20%，第15秒必定助战。",
                "铸齐12件解锁先机，每级增加2个百分点，必定助战提前到第9秒。"}
        })
    end)
    action(v,p,"all",559,"总属性",function()allParts(v)end)
    p=scene
    local n,stars,levels=T.suit(v.st)
    fx.relic(p,v,360,296,300,function()return art(p,"guard",360,296,300)end)
    put(p,D.label("韦护 · 降魔金身",32,red,"#FFF7D2"),360,493,370,54)
    txt(p,"已铸 "..n.." / 12 件    总星 "..stars,360,542,396,44,23,ink)
    p=api.band(v,space*.12)
    for i,r in ipairs(C.suit) do
        local x=114+(i-1)*164
        local on=levels[i]>0
        Blue.art(p,on and "jb_btn_02" or "js_bg_02",x,611,153,85)
        txt(p,r.name,x,593,141,38,22,on and ink or gray)
        txt(p,on and levels[i].."级" or r.parts.."件解锁",x,628,141,36,19,on and jade or gray)
        tap(p,"suit_"..i,x,611,153,85,function()suit(v,i)end)
        if v.up and on and levels[i]>(v.oldLevels and v.oldLevels[i] or 0) then fx.burst(p,v,x,610,36,.17,.7,"duobao_suit_"..i) end
    end
    p=api.band(v,space*.37)
    local sel=v.part or 1
    local sc=put(p,UI.ScrollView{id="duobao_parts",scrollX=true,scrollY=false,bounces=false,showScrollbar=false},360,743,680,151)
    v.opt.setupScroll(sc)
    local grid=UI.Panel{width=#parts*204,height=226,flexShrink=0,pointerEvents="box-none"}
    sc:AddChild(grid)
    for i,r in ipairs(parts) do
        local x=(i-.5)*136
        local s=T.star(v.st,r.id)
        Blue.art(grid,i==sel and "jb_btn_02" or "qc_bg_02",x,74,125,139)
        art(grid,"part"..r.id,x,57,91,s<0)
        if s<0 then P.glyph(grid,35,x,59,41) end
        txt(grid,s<0 and (r.closed==1 and "未开放" or "待铸造") or s.."星",x,120,111,40,21,s<0 and gray or jade)
        if not select(2,T.quote(v.st,r.id)) then dot(grid,x+49,19) end
        tap(grid,"part_"..r.id,x,74,125,139,function()
            if i~=sel then v.part=i;v.clock=0;v.up=nil;draw(v) end
        end)
    end
    sc:SetScrollDirect(math.max(0,math.min(sel-3,#parts-5))*204,0)
    p=api.band(v,space*.72)
    local r=parts[sel]
    local s=T.star(v.st,r.id)
    local cost,why=T.quote(v.st,r.id)
    frame(p,360,1004,682,347+space*.55)
    fx.relic(p,v,128,941,112,function()return art(p,"part"..r.id,128,941,112,r.closed==1)end)
    if v.up then fx.burst(p,v,128,941,73,0,.86,"duobao_forged") end
    txt(p,r.name,128,1044,175,46,25,ink)
    txt(p,s<0 and "铸成后生效" or s.."星",128,1082,173,42,19,s<0 and gray or jade)
    local center=453
    attrs(p,center,879,422,T.partAttrs(r.id,math.max(s,0)),s<0)
    p=api.band(v,space*.82)
    if cost then
        require("hero_detail_ui").cost(p,r.item,cost,count(v.st,r.item),center,1064,372,46)
        tap(p,"source",center,1064,386,51,function()source(v,r.item,cost)end)
    end
    local label=not cost and why or why=="神石不足" and "获取途径" or s<0 and "铸造" or "升星"
    btn(v,api.band(v,space),"forge",label,1128,253,66,why and why~="神石不足",function()
        if why=="神石不足" then source(v,r.item,cost) elseif why then v.opt.notify(why) elseif not v.up then forge(v,r,s,cost) end
    end,center)
end
local function formation(v,eyes,rank,row)
    local p,close=dialog(v,eyes<4 and "点亮阵眼" or "太虚阵升阶",675)
    local goal=eyes<4 and row.name.."阵眼" or "太虚阵 "..row.level.."阶"
    txt(p,goal,299,120,450,48,27,red)
    txt(p,"属性",155,183,180,41,21,ink)
    txt(p,"当前",336,183,122,41,21,ink)
    txt(p,"提升后",465,183,130,41,21,jade)
    attrs(p,299,234,506,T.formationAttrs(math.min(4,eyes+1),eyes<4 and 0 or rank+1),false,index(T.formationAttrs(eyes,rank)))
    txt(p,row.skill>0 and "复活时恢复 "..pct(C.pvp[1].heals[row.skill-199700]).." 生命" or "四象齐聚后解锁太虚回生",299,472,497,48,22,row.skill>0 and jade or gray)
    txt(p,eyes<4 and "只核对收集进度，不消耗器灵" or "消耗太虚本源 ×"..row.count,299,523,485,40,22,ink)
    confirm(p,close,675,eyes<4 and "点亮" or "升阶",function()
        submit(v,{op="array",eyes=eyes,rank=rank},goal..(eyes<4 and "已点亮" or "已达成"))
    end)
end
function M.array(v,p)
    local space=v.extra
    local scene=v.body
    local paper=put(scene,UI.Panel{pointerEvents="none"},360,427,720,720)
    P.mount(paper,"js_bg_01")
    P.title(p,"array",0)
    action(v,p,"help",659,"说明",function()
        help(v,"太虚阵",{
            {"点亮四象","累计获得赛季品质10器灵，依次点亮四象。","每件只计一次，分解后仍保留记录。"},
            {"升阶与胜场","四象齐聚后可消耗太虚本源升阶。","分解品质11器灵可得太虚本源。","归墟胜场按通关与重战胜利累计。"}
        })
    end)
    p=scene
    local eyes,rank,own,tries,row,why=T.array(v.st)
    local on=eyes==4
    fx.relic(p,v,360,312,304,function()return art(p,"circle",360,312,304,eyes==0)end)
    for i,e in ipairs(C.eyes) do
        local x,y=i%2==1 and 106 or 614,i<=2 and 205 or 401
        local active=eyes>=i
        Blue.art(p,active and "jb_btn_02" or "js_bg_02",x,y,151,78)
        txt(p,e.name,x-16,y-14,92,40,23,active and jade or gray)
        P.glyph(p,active and 45 or 35,x+39,y-14,30)
        txt(p,active and "已点亮" or "收集"..e.amount.."件",x,y+18,131,33,18,active and jade or gray)
        tap(p,"eye_"..i,x,y,154,85,function()
            local q,close=dialog(v,e.name.."阵眼",510)
            txt(q,active and "已点亮" or "收集"..e.amount.."件赛季器灵后点亮",299,119,476,48,23,active and jade or gray)
            attrs(q,299,177,485,T.formationAttrs(i,0),not active)
            D.button(q,"duobao_ok","知道了",299,441,false,close)
        end)
        if v.up and eyes==i and rank==0 then fx.burst(p,v,x,y,48,0,.9,"duobao_eye") end
    end
    if v.up then fx.burst(p,v,360,312,138,.05,.92,"duobao_light") end
    put(p,D.label(on and "太虚阵 · "..rank.."阶" or "四象阵眼  "..eyes.." / 4",32,red,"#FFFADB"),360,521,470,54)
    p=api.band(v,space*.35)
    frame(p,360,704,644,278+space*.60)
    txt(api.band(v,space*.19),eyes==0 and "青龙阵眼预览" or "阵法加成",360,588,436,42,24,eyes==0 and gray or ink)
    attrs(p,360,632,551,T.formationAttrs(math.max(1,eyes),rank),eyes==0)
    p=api.band(v,space*.79)
    Blue.art(p,"qc_bg_02",360,911,630,110)
    P.glyph(p,on and 45 or 35,118,910,55)
    txt(p,"太虚回生",385,890,426,46,25,on and jade or gray)
    D.word(p,on and "对战阵亡时恢复"..pct(T.heal(v.st)).."生命，每场一次" or "点亮四个阵眼后解锁",389,933,460,40,21,on and ink or gray)
    tap(p,"revive",360,911,630,110,function()
        help(v,"太虚回生",{
            {"复活条件","玩家对战中仅能复活一次。"},
            {"生命恢复","四象齐聚 · 恢复25%生命","8阶 · 恢复50%生命","20阶 · 恢复75%生命","28阶 · 恢复全部生命"}
        })
    end)
    p=api.band(v,space)
    if not on then
        txt(p,"下一阵眼 · "..row.name.."    赛季器灵 "..own.." / "..row.amount,360,1016,564,49,24,why and gray or jade)
        meter(p,360,1056,508,own/row.amount)
    elseif row then
        txt(p,row.attempts==0 and "本阶无归墟胜场要求" or "归墟胜场 "..tries.." / "..row.attempts,360,1000,474,45,22,tries<row.attempts and gray or jade)
        require("hero_detail_ui").cost(p,row.item,row.count,count(v.st,row.item),360,1054,365,48)
        tap(p,"source",360,1055,374,58,function()source(v,row.item,row.count)end)
    else txt(p,"四象归位，已臻圆满",360,1036,580,66,26,jade) end
    btn(v,p,"activate",not row and "已满阶" or on and "升阶" or "点亮阵眼",1126,238,73,why~=nil,function()
        if why=="太虚本源不足" then source(v,row.item,row.count)
        elseif why then v.opt.notify(why) elseif not v.up then formation(v,eyes,rank,row) end
    end)
end
local function pot(v,flash)
    local p,close=dialog(v,"祭炼宝鼎",975)
    local lv,exp=T.pot(v.st)
    local target=C.pot[lv+1]
    fx.relic(p,v,299,186,162,function()return art(p,"furnace",299,186,162)end)
    txt(p,"宝鼎 "..lv.."级",299,293,345,43,24,red)
    meter(p,299,335,478,target and exp/target.count or 1)
    txt(p,target and exp.." / "..target.count or "已满级",299,370,450,42,22,jade)
    if flash then
        fx.burst(p,v,299,186,85,0,.68,"duobao_furnace")
        fx.fly(p,v,299,186,299,335)
        fx.burst(p,v,299,335,42,.48,.5,"duobao_exp")
    end
    local q={0,0,0}
    local preview=txt(p,"",299,789,532,46,21,jade)
    local cost=txt(p,"",299,834,522,42,20,ink)
    local quantities,balances={},{}
    local function update()
        local to,remain,gain=T.preview(v.st,q)
        for i,setQuantity in pairs(quantities) do
            setQuantity(q[i])
            local s=require("hero_detail_ui").amount(q[i],count(v.st,C.relics[i].material))
            balances[i]:SetText(s)
        end
        preview:SetText("经验 +"..gain.."    祭炼后 "..to.."级"..(to==#C.pot and " · 圆满" or "   余 "..remain))
        cost:SetText("本次消耗余料 "..(q[1]+q[2]+q[3]).." 枚")
    end
    for i,r in ipairs(C.relics) do
        local y=460+(i-1)*108
        local have=count(v.st,r.material)
        local ready=T.maxed(v.st,i)
        local active=ready and target~=nil
        local row=Blue.art(p,"js_bg_02",299,y,518,94)
        if not active then row:SetStyle{imageTint={215,220,228,255}} end
        D.icon(p,r.material,87,y,53)
        require("hero_item_access_ui").hit(p,r.material,87,y,60,60)
        balances[i]=D.word(p,active and "" or "持有 "..GD.fmtNum(have),205,y-18,174,39,20,active and jade or gray)
        txt(p,"每枚 "..r.value.." 经验",202,y+19,172,37,18,active and jade or gray)
        if active then
            local minusX,plusX=319,441
            quantities[i]=require("hero_detail_ui").stepper(p,minusX,plusX,y,21)
            for j,a in ipairs({{"minus",minusX},{"plus",plusX},{"max",510,"最大"}}) do
                local w=j==3 and 71 or 51
                if j==3 then
                    Blue.actionFace(p,a[2],y,w,52,false)
                    Blue.actionLabel(p,a[3],a[2],y,w,45,20)
                end
                tap(p,"pot_"..a[1]..i,a[2],y,w,58,function()
                    if j>1 and have==0 then return require("hero_item_access_ui").show(r.material,1) end
                    local low,high=0,math.min(have,9999)
                    if j<3 then high=math.max(0,math.min(high,q[i]+(j==1 and -1 or 1))) end
                    while low<high do
                        local mid=(low+high+1)//2
                        q[i]=mid
                        if select(4,T.preview(v.st,q)) then high=mid-1 else low=mid end
                    end
                    q[i]=low
                    update()
                end)
            end
        else D.word(p,not target and "已满级" or r.name.."满级后解锁",411,y,248,47,20,gray) end
    end
    update()
    D.button(p,"duobao_pot_attr","属性",182,906,true,function()
        local rows={}
        for _,a in ipairs(T.accumulate(C.pot,math.max(1,lv))) do
            rows[#rows+1]={require("hero_attributes").definition(a.type).nameCN,"+"..pct(a.up+a.scale)}
        end
        local previous=v.modal
        require("hero_detail_ui").attributes(v.opt,{{title=lv==0 and "一级预览" or "当前 "..lv.."级",rows=rows}},
            function(h)
                return dialog(v,"宝鼎属性",h,previous)
            end)
    end)
    D.button(p,"duobao_feed",target and "祭炼" or "已满级",415,906,not target,function()
        if not target or v.up then return end
        if q[1]+q[2]+q[3]==0 then
            local shortage
            for i,r in ipairs(C.relics) do
                if T.maxed(v.st,i) then
                    if count(v.st,r.material)>0 then return v.opt.notify("请先选择满级神器的余料") end
                    shortage=shortage or r.material
                end
            end
            if shortage then return require("hero_item_access_ui").show(shortage,1) end
            return v.opt.notify("请先将一件神器升至满级")
        end
        if submit(v,{op="pot",amounts=q,level=lv,exp=exp},"祭炼成功") then pot(v,true) end
    end)
end
function M.potEntry(v,p)
    art(p,"furnace",558,40,55)
    txt(p,"宝鼎",558,78,91,33,18,ink)
    tap(p,"pot",558,48,97,91,function()pot(v)end)
    for k,r in ipairs(C.relics) do
        if T.maxed(v.st,k) and T.pot(v.st)<#C.pot and count(v.st,r.material)>0 then dot(p,585,21);break end
    end
end
return M
end
