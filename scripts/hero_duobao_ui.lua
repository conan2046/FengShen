-- 多宝殿沿用神通存档。殿内选择只决定预览，绝不写入装配。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local page=require("hero_fullscreen")
local skin=require("hero_realm_skin")
local C=require("hero_skill_config")
local S=require("hero_skill")
local count=require("hero_rune").count
local put,rect,txt=D.put,D.rect,page.text
local ink,jade,red,muted="#422C20","#226C60","#A73D24","#78634D"
local gray,grayFill,grayEdge="#605F5D","#DCDAD5","#9B9995"
local names={"开天印","万灵幡","天机玉简"}
local num={[0]="零","一","二","三","四","五","六","七","八","九"}
local sizes={book={55,56},seal={321,310},banner={242,268},jade={236,268},exchange={64,66},
    attrs={44,38},boost={43,56},slot={56,58},dial={454,454},hall={720,840}}
local relics={"seal","banner","jade"}
local fx=require("hero_duobao_fx")
local T=require("hero_duobao")
local dot=require("hero_auto_fx").diamond
local M={}
local current
local draw
local function icon(p,key,x,y,d,dim)
    local w,h=table.unpack(sizes[key])
    local k=d/math.max(w,h)
    local locked=dim and (key=="slot" or key=="boost")
    return put(p,UI.Panel{backgroundImage="atlas:duobao:"..key..(locked and "_locked" or ""),backgroundFit="contain",
        opacity=locked and .73 or dim and .48 or 1,pointerEvents="none"},x,y,w*k,h*k)
end
local function tap(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="duobao_"..id,onClick=fn},x,y,w,h)
end
local function btn(v,p,id,label,y,w,h,off,fn)
    local b=tap(p,id,360,y,w,h,fn)
    skin.ornament(b,w/2,h/2,w,h,function(line,box)
        box(1,1,w-2,h-2,12,off and 0xaa9b84 or 0x8e3524,off and 0x736452 or 0x542a1b,2.4)
        box(4,3,w-8,h-9,10,off and 0xd0c2ae or 0xc0502e,off and 0xf5e8ce or 0xffc167,1.8)
        box(8,6,w-16,h-16,7,nil,off and 0xb3a38c or 0xe77a43,1.3)
        for _,x in ipairs({20,w-20}) do
            local m=h/2-1
            line({x,m-5,x+5,m,x,m+5,x-5,m},off and 0x8c7c64 or 0xf5bd64)
        end
    end)
    put(b,D.label(label,30,off and "#655c50" or "#fff4d9",off and "#e8ddca" or "#7f2a18"),w/2,h/2-3,w-48,52)
    if not off and v.opt.bindPressFeedback then v.opt.bindPressFeedback(b,nil,1.04) end
end
for i=10,21 do num[i]=(i<20 and "" or "二").."十"..(i%10==0 and "" or num[i%10]) end
local function rank(lv,max)
    if lv==0 then return "未修炼" end
    if lv==max then return num[lv//10].."阶·圆满" end
    if lv%10==0 then return num[lv//10].."阶 · "..lv.."级" end
    return (lv<10 and "初始" or num[lv//10].."阶").." · "..num[lv%10].."重"
end
local function attrText(id,up,scale)
    return require("hero_attributes").definition(id).nameCN..string.format(" +%g%%",(up+scale)/100)
end
local function effect(row)
    if (row.unlock or 0)>0 then return "开启第四被动位" end
    if row.name and row.name~="" then return row.name end
    if (row.enhance or 0)>0 then return "强化第"..num[row.enhance].."被动位" end
    return attrText(table.unpack(row.attrs[1]))
end
-- 标题、正文和底栏独立定位。长屏只延展下方卡区和列表，短屏仅压缩中间展示区。
local function band(v,dy)
    if dy==0 then return v.body end
    return put(v.body,UI.Panel{pointerEvents="box-none"},360,640+dy,720,1280)
end
local function dialog(v,title,h,previous)
    local mask=UI.Panel{id=previous and "duobao_child_modal" or "duobao_modal",position="absolute",top=0,left=0,width="100%",height="100%",
        backgroundColor={20,13,5,155},zIndex=previous and 51 or 50}
    if previous then previous:SetVisible(false) end
    local function close()
        if v.modal~=mask then return end
        v.modal=previous
        mask:Destroy()
        if previous then previous:SetVisible(true) end
    end
    mask.props.onClick=close
    v.layer:AddChild(mask)
    v.modal=mask
    local card=D.card(mask,v.w/3,(v.top+v.h-v.bottom)/3,598,h,v.opt,previous and "duobao_child_card" or "duobao_card")
    if h+70>v.height then card:SetStyle{scale=v.height/(h+70)} end
    skin.heading(card,title,previous and "duobao_child_close" or "duobao_close",close,v.opt.bindPressFeedback)
    return card,close
end
local function info(v,title,lines,showStage)
    local h=206+46*math.min(15,#lines)
    local p,close=dialog(v,title,h)
    local list=put(p,UI.ScrollView{scrollY=true,showScrollbar=false,scrollbarInteractive=false},299,h/2-18,528,h-206)
    v.opt.setupScroll(list)
    for i,t in ipairs(lines) do
        local line=UI.Panel{width=792,height=69,flexShrink=0}
        if showStage and i>1 then
            line.id="duobao_feature_"..((i-1)*10)
            line.props.id=line.id
            line.props.onClick=function()close();showStage(i-1)end
        end
        list:AddChild(line)
        D.word(line,t,264,23,524,44,23,i==1 and jade or ink)
    end
    D.button(p,"duobao_ok","知道了",299,h-64,false,close)
end
local function details(v)
    local rows={}
    for _,a in ipairs(T.accumulate(v.book,v.lv)) do
        local name=require("hero_attributes").definition(a.type).nameCN
        rows[#rows+1]={name,string.format("+%g%%",(a.up+a.scale)/100)}
    end
    local groups={{title=names[v.selected].." "..v.lv.."级  ·  "..(v.selected==2 and "灵宠属性加成" or "角色属性加成"),
        rows=rows,empty="尚未修炼，暂无属性加成"}}
    local b=v.selected==2 and T.banner(v.st)
    if b and (b.talent>0 or b.inherit>0) then
        local extra={}
        if b.talent>0 then extra[#extra+1]={"天赋等级","+"..b.talent} end
        if b.inherit>0 then extra[#extra+1]={"三维继承",string.format("+%g%%",b.inherit/100)} end
        groups[2]={title="灵宠额外加成",rows=extra}
    end
    require("hero_detail_ui").attributes(v.opt,groups,function(h)return dialog(v,"详细属性",h)end)
end
local function change(v,q)
    q.action,q.revision="duobao",v.revision
    return require("hero_gear_battle").change(q)
end
local extra=require("hero_duobao_pages")({band=band,tap=tap,btn=btn,dialog=dialog,info=info,change=change,
    draw=function(v)draw(v)end,close=function(v)M.close();v.back(v.changed)end})
local function commit(v,request)
    if v~=current or request.level~=v.lv then return end
    local ok,msg
    if v.selected==1 then
        ok,msg=GD.ChangeHeroResources("skills",v.seq+1,request)
    else
        ok,msg=change(v,{k=v.selected,level=v.lv,count=request.count,
            op=request.action=="artifact" and "upgrade" or request.action=="invite" and "invite" or "exchange"})
    end
    if not ok then draw(v);v.opt.notify(tostring(msg));return end
    if msg.duplicate then draw(v);v.opt.notify("进度已变化，请重新确认");return end
    if request.action=="artifact" then
        v.up=0;v.breaking=(request.level+1)%10==0
    end
    if request.action=="invite" then v.clock=0;v.up=0 end
    v.changed=true
    draw(v)
    local label=request.action=="artifactExchange" and "已兑换"..v.material.." ×"..request.count
        or request.action=="invite" and "已请得"..names[v.selected] or names[v.selected].."已升至"..v.lv.."级"
    if request.action=="artifact" and v.lv%10==0 then label=label.."，"..effect(v.book[v.lv]) end
    v.opt.notify(label,"success")
end
local function exchange(v)
    local deal={cost=C.artifactExchange.cost,price=C.artifactExchange.price,item=v.row.item}
    local st=GD.main.heroResources
    local have=count(st,deal.cost)
    local crystals=count(st,deal.item)
    local gap=math.max(0,v.row.count-crystals)
    local cap=math.min(have//deal.price,9007199254740991-crystals)
    local n=math.min(math.max(1,gap),cap)
    local p,close=dialog(v,"兑换"..v.material,492)
    local payment
    txt(p,deal.price.." 枚天工神心可兑换 1 枚"..v.material,299,162,510,40,22,muted)
    local total=txt(p,"",299,322,535,45,23,ink)
    local setQuantity=require("hero_detail_ui").quantity(p,217.5,244,144,57,25)
    local function set(k)
        n=math.max(0,math.min(cap,math.max(1,k)))
        setQuantity(GD.fmtNum(n))
        if payment then payment:Destroy() end
        payment=put(p,UI.Panel{pointerEvents="none"},299,103,500,58)
        require("hero_detail_ui").cost(payment,deal.cost,math.max(1,n)*deal.price,have,250,29,492,54)
        total:SetText(n==0 and "可兑换数量不足" or "获得"..v.material.." ×"..GD.fmtNum(n))
    end
    for _,a in ipairs({{"minus",105,nil,function()set(n-1)end},{"plus",330,nil,function()set(n+1)end},
        {"fill",456,"补足本级",function()
            if gap==0 then v.opt.notify("本级"..v.material.."已足够");return end
            set(gap)
            if cap<gap then v.opt.notify("天工神心不足，已选可兑数量") end
        end}}) do
        local w=a[1]=="fill" and 154 or 61
        if a[1]=="fill" then
            page.plate(p,a[2],244,w,57,"#FFE4AB","#96673C")
            txt(p,a[3],a[2],244,w,53,23,ink)
        else D.symbol(p,a[1],a[2],244,50) end
        tap(p,a[1],a[2],244,w,61,a[4])
    end
    set(n)
    D.button(p,"duobao_cancel","取消",184,408,true,close)
    D.button(p,"duobao_confirm","兑换",414,408,false,function()
        if n==0 then v.opt.notify("可兑换数量不足");return end
        commit(v,{action="artifactExchange",level=v.lv,count=n})
    end)
end
local function home(v,p)
    local i=v.selected
    page.title(p,"duobao",0)
    page.action(p,659,42,"说明",39)
    tap(p,"help",659,49,94,86,function()
        info(v,"多宝殿",{"点选宝签可查看神器。","开天印与神通共用修炼等级。","每修炼十级，觉醒一项神器权能。","任一神器满级后，可将对应余料投入宝鼎。"})
    end)
    for k=1,3 do
        if T.maxed(v.st,k) then
            extra.potEntry(v,p)
            break
        end
    end
    local space=v.extra
    p=v.body
    -- 大殿以原始宽高比贴在标题下。长屏余量全部留给分界线以下的卡片区。
    local hall=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},360,457,720,914)
    icon(hall,"hall",360,515,840)
    rect(p,360,95,720,2,"#7E4927")
    fx.relic(p,v,360,389,i==1 and 321 or 268,function()
        return icon(p,relics[i],360,389,i==1 and 321 or 268,v.lv<0)
    end)
    if v.lv<0 then page.glyph(p,35,360,400,77) end
    put(p,D.label(names[i],42,"#98351e","#fff5d7"),360,579,264,64)
    rect(p,360,633,218,45,"#225948","#654127",29)
    rect(p,360,633,210,37,nil,"#D7B473",26)
    txt(p,v.lv>=0 and rank(v.lv,#v.book) or "尚未请宝",360,631,202,40,24,"#FFF1C7")
    local function select(j) if v.selected~=j then v.clock=0;v.selected=j;draw(v) end end
    for _,d in ipairs({-1,1}) do
        if names[i+d] then
            local x=360+293*d
            skin.ornament(p,x,625,38,70,function(path)
                local dx=19-16*d
                path({dx,3,19+13*d,35,dx,67,19-12*d,47,19-3*d,35,19-12*d,23},0xffd477,0x58311f,3)
            end)
            tap(p,d==1 and "next" or "prev",x,625,84,111,function()select(i+d)end)
        end
    end
    btn(v,p,"enter",v.lv>=0 and "前往修炼" or "请宝",803,246,77,false,function()
        if v.lv<0 then
            local q,close=dialog(v,"请宝入殿",465)
            icon(q,relics[i],299,174,150)
            txt(q,names[i],299,286,300,50,28,red)
            txt(q,i==2 and "修炼后强化灵宠出战和候补" or "修炼后强化典籍与供奉效果",299,333,485,40,22,ink)
            D.button(q,"duobao_cancel","取消",185,391,true,close)
            D.button(q,"duobao_invite","请宝",412,391,false,function()commit(v,{action="invite",level=-1})end)
            return
        end
        v.clock=0;v.training=true;draw(v)
    end)
    -- 卡区透出整页九宫纸底，上沿贴分隔线，下沿随底栏移动。
    rect(p,360,914,720,5,"#F2BD6E","#713E25")
    local cardH=218+space
    local cardY=937+cardH/2
    local iconY=cardY-18
    local nameY=cardY+cardH/2-31
    for j,name in ipairs(names) do
        local x,sel=140+(j-1)*220,i==j
        rect(p,x,cardY,194,cardH,sel and "#F9CE78" or "#E9DAC3",sel and "#903B1A" or "#866444",24)
        rect(p,x,cardY,176,cardH-18,sel and "#FFF1C6" or "#F6ECDA",sel and "#AA6527" or "#C4A783",15)
        local lv=T.level(v.st,j)
        icon(p,relics[j],x,iconY,j==1 and 133 or 128,lv<0)
        rect(p,x,nameY,175,44,sel and "#985022" or "#795E49",nil,9)
        txt(p,name,x,nameY-2,164,40,23,"#FFF5D9")
        if lv>=0 then
            rect(p,x-53,959,66,28,"#915020",nil,7)
            txt(p,lv.."级",x-53,958,64,27,18,"#FFF7D4")
        else
            rect(p,x,iconY-4,54,54,"#4A3528","#F8E5B6",45)
            page.glyph(p,35,x,iconY-6,42)
        end
        if T.ready(v.st,j) then dot(p,x+86,970) end
        if sel then page.glyph(p,45,x+80,954,36) end
        tap(p,"card_"..j,x,cardY,194,cardH,function()select(j)end)
    end
end
local function tabs(v,p)
    local dots={T.dots(v.st)}
    for j,name in ipairs({"神器","金身","太虚阵"}) do
        local x=207+(j-1)*162
        page.tab(p,x,1234,name,j==v.tab)
        if dots[j] then dot(p,x+67,1210) end
        tap(p,"tab_"..j,x,1234,150,70,function()
            if j~=v.tab then v.tab=j;v.up=nil;v.clock=0;draw(v) end
        end)
    end
end
local function milestone(v,stage)
    local row=v.book[stage*10]
    local lines={stage.."阶 · "..names[v.selected]..(stage*10).."级解锁",effect(row)}
    if row.passive and row.passive>0 then
        local aura={[69998]="入场恢复100点灵韵，获得3秒保护",
            [69999]="在场时敌方防御及两类抗性降低10%",
            [69997]="在场时敌方防御及两类伤害降低10%",
            [69996]="敌方攻防及两类抗性降低15%，替代破甲",
            [69995]="敌方攻防及两类伤害降低15%，替代镇魔"}
        lines[#lines+1]=aura[row.passive]
    elseif row.seat and #row.seat[1]>0 then
        lines[#lines+1]="对应供奉位加成提高"..(row.seat[2]//100).."%"
    elseif row.real and row.real>0 then
        lines[#lines+1]=stage==8 and "真残卷概率20%，其中50%多一条词条" or "必得真残卷，拼合后有三条词条"
    end
    if (row.unlock or 0)>0 then lines[#lines+1]="角色达到"..C.fourthLevel.."级后可装配" end
    lines[#lines+1]=v.lv>=stage*10 and "已觉醒" or "尚未觉醒"
    info(v,"神器觉醒",lines)
end
local labels={{130,548,111},{72,433,111},{72,300,111},{140,156,146},{360,111,146},
    {580,156,146},{648,300,124},{648,433,124},{590,548,146}}
local function dial(v,p)
    local lv=v.lv
    local base=math.max(0,math.min(lv-(v.breaking and 1 or 0),#v.book-1)//10*10)
    icon(p,"dial",360,367,454)
    fx.dial(p,lv-base,labels)
    for i,pos in ipairs(labels) do
        local x,y=fx.point(i)
        local a,b,w=table.unpack(pos)
        local level=base+i
        local on=level==lv
        local title=effect(v.book[level])
        local d=on and 46 or 38
        local locked=level>lv
        rect(p,x,y,d,d,locked and "#C1BFBB" or on and "#F8CD6B" or "#F7DC99",locked and "#84827F" or "#725132",40)
        rect(p,x,y,d-10,d-10,locked and grayFill or on and red or jade,locked and grayEdge or "#805A35",34)
        txt(p,tostring(level),x,y,36,28,on and 18 or 15,locked and gray or "#FFF9DD")
        rect(p,a,b,w,34,locked and grayFill or on and red or "#E4F3DC",locked and grayEdge or on and "#7A361D" or "#69997B",12)
        txt(p,title,a,b-1,w-3,31,18,locked and gray or on and "#FFF3C9" or "#205946")
        local function peek()
            info(v,"修炼属性",{names[v.selected].." "..level.."级",title,level<=lv and "已生效" or "修炼至该等级后生效"})
        end
        tap(p,"node_"..i,x,y,50,51,peek)
        tap(p,"attr_"..i,a,b,w,46,peek)
        if v.up and (v.breaking or on) then fx.burst(p,v,x,y,22,(i-1)*(v.breaking and .06 or 0),.62,"duobao_flash_"..i) end
    end
    local row=v.book[base+10]
    local reached=lv>=base+10
    rect(p,360,578,80,80,reached and "#FFF0C2" or grayFill,reached and "#855227" or gray,61)
    rect(p,360,578,70,70,nil,reached and "#C89957" or grayEdge,56)
    icon(p,reached and v.selected==3 and "book" or (row.unlock or 0)>0 and "slot" or "boost",360,578,58,not reached)
    page.glyph(p,reached and 45 or 35,390,551,29)
    txt(p,(base+10).."级 · "..effect(row),360,643,432,45,22,reached and jade or gray)
    tap(p,"node_10",360,601,290,130,function()milestone(v,base//10+1)end)
    if v.breaking then fx.burst(p,v,360,578,40,.54,.66,"duobao_flash_10") end
    fx.relic(p,v,360,322,188,function()return icon(p,relics[v.selected],360,322,188)end)
    put(p,D.label(names[v.selected],34,red,"#FFF3CF"),360,454,190,54)
    txt(p,rank(lv,#v.book),360,495,213,42,23,ink)
    rect(p,59,606,56,56,"#FFF1CF","#93693F",44)
    icon(p,"attrs",59,606,44)
    txt(p,"详细属性",59,651,100,32,18,ink)
    tap(p,"details",59,618,108,102,function()details(v)end)
end
local function awakening(v,p,grow)
    local stage=v.lv//10
    rect(p,360,894+grow/2,678,437+grow,"#FFF7E9","#9E7851",23)
    rect(p,360,894+grow/2,670,429+grow,nil,"#D6BC95",19)
    for _,d in ipairs({-1,1}) do
        rect(p,360+185*d,707,220,1.5,"#C6A578")
        rect(p,360+75*d,707,7,7,"#AD7941",nil,0):SetStyle{rotate=45}
    end
    txt(p,"神器觉醒",360,706,191,39,23,ink)
    local head=put(p,UI.ScrollView{scrollX=true,scrollY=false,flexDirection="row",showScrollbar=false,
        scrollbarInteractive=false},360,793,590,140)
    v.opt.setupScroll(head)
    local majors,passed,total=0,0,0
    for i=10,#v.book,10 do if v.selected==1 or v.book[i].large==1 then total=total+1 end end
    local strip=UI.Panel{width=177*total,height=210,flexShrink=0,pointerEvents="box-none"}
    head:AddChild(strip)
    rect(p,360,980+grow/2,592,224+grow,"#F6EAD4","#BB9667",15)
    local list=put(p,UI.ScrollView{id="duobao_list",scrollY=true,showScrollbar=false,
        scrollbarInteractive=false},360,980+grow/2,586,222+grow)
    v.opt.setupScroll(list)
    local visible=math.min(#v.book//10,3+math.floor(grow/74))
    local height=(222+grow)/visible
    local offset=0
    for i=1,#v.book//10 do
        local row=v.book[10*i]
        local on,near=i<=stage,i==stage+1
        local col=on and jade or gray
        if v.selected==1 or row.large==1 then
            majors=majors+1
            if on then passed=majors end
            local cell=UI.Panel{id="duobao_stage_"..i,width=177,height=209,flexShrink=0,onClick=function()milestone(v,i)end}
            put(strip,cell,(majors-.5)*118,70,118,140)
            if majors>1 then rect(cell,30,52,60,3,col) end
            if majors<total then rect(cell,89,52,60,3,col) end
            rect(cell,59,52,78,78,on and "#D6E8CF" or grayFill,col,61)
            rect(cell,59,52,70,70,nil,on and "#95AD79" or grayEdge,55)
            icon(cell,on and v.selected==3 and "book" or (row.unlock or 0)>0 and "slot" or "boost",59,52,56,not on)
            page.glyph(cell,on and 45 or 35,87,27,29)
            txt(cell,on and i.."阶已觉醒" or i.."阶解锁",59,114,115,37,19,col)
            if v.breaking and stage==i then fx.burst(cell,v,59,52,40,0,.95,"duobao_awaken_fx") end
        end
        local slot=(row.unlock or 0)>0
        -- 初始窗口完整容纳三行。三阶后首屏定位最后三行，避免露出上一行的半截说明。
        local h=grow>0 and height or v.selected~=1 and 74 or slot and 90 or (stage>=3 and i>=3) and 74 or 66
        local line=UI.Panel{id="duobao_line_"..i,width=879,height=h*1.5,flexShrink=0,
            backgroundColor=not on and "#E4E2DD" or nil,onClick=function()milestone(v,i)end}
        list:AddChild(line)
        if i>1 then rect(line,293,1,560,1.3,on and "#D3B58C" or "#BDBBB6") end
        txt(line,num[i].."阶",55,h/2,95,44,21,col)
        rect(line,109,h/2,1.3,29,on and "#C5A277" or grayEdge)
        txt(line,effect(row),280,h/2-(slot and 14 or 0),326,39,22,on and ink or gray)
        if slot then
            local ready=tonumber(GD.main.heroResources.actor.level)>=C.fourthLevel
            txt(line,ready and on and "可在神通页装配" or "角色达到"..C.fourthLevel.."级后可装配",244,h/2+18,266,33,17,on and "#87532B" or gray)
        end
        txt(line,on and "已觉醒" or near and "下一阶" or "未觉醒",515,h/2,109,43,20,col)
        if v.breaking and stage==i then
            fx.row(line,v,586,h)
        end
        if i<math.min(stage,#v.book//10-visible+1) then offset=offset+h end
    end
    if majors>5 then head:SetScrollDirect(math.min(majors-5,math.max(0,passed-2))*177,0) end
    if offset>0 then list:SetScrollDirect(0,offset*1.5) end
end
local function training(v,p)
    page.title(p,"kaitian",0)
    page.action(p,659,42,"说明",39)
    page.action(p,562,42,"神器特性",38)
    tap(p,"help",659,48,91,84,function()
        info(v,"神器修炼",{"消耗"..v.material.."，每次修炼一级。","点击圆盘刻度可查看对应属性。","每十级觉醒一阶，解锁对应权能。","向上滑动觉醒列表可查看后续效果。","天工神心可兑换"..v.material.."，兑换后手动修炼。"})
    end)
    tap(p,"features",562,48,94,84,function()
        local lines={names[v.selected]..({" · 强化被动神通"," · 强化出战灵宠"," · 强化典籍供奉"})[v.selected]}
        for i=1,#v.book//10 do lines[#lines+1]=i.."阶   "..(i*10).."级   "..effect(v.book[i*10]) end
        if v.selected==1 then lines[#lines+1]="第四被动位还需角色达到"..C.fourthLevel.."级" end
        info(v,"神器特性",lines,v.selected==3 and function(i)milestone(v,i)end)
    end)
    dial(v,v.body)
    awakening(v,v.body,v.extra)
    p=v.footer
    local row=v.row
    if not row then
        txt(p,"已臻圆满",360,1150,380,51,25,jade)
        btn(v,p,"upgrade","已满级",1222,218,71,true,function()v.opt.notify(names[v.selected].."已满级")end)
        return
    end
    local have=count(GD.main.heroResources,row.item)
    local enough=have>=row.count
    require("hero_detail_ui").cost(p,row.item,row.count,have,360,1150,290,46)
    local function source()
        require("hero_item_access_ui").open(v.opt,row.item,function(route)
            if route.page=="duobao" then exchange(v);return end
            M.close()
            v.back(v.changed)
            if route.page=="compose" then
                require("hero_warehouse_ui").open(v.opt,function()v.back(true)end,v.opt.refreshAuto)
            else v.opt.go(route) end
        end,{{name="多宝殿",action="天工神心兑换",page="duobao"},{name="仓库",action="碎片合成",page="compose"}})
    end
    tap(p,"material",365,1150,300,59,function()if not v.up then source() end end)
    btn(v,p,"upgrade","修炼",1222,218,71,not enough or v.breaking,function()
        if v.up then return end
        if not enough then v.opt.notify(v.material.."不足，还需 "..(row.count-have).." 枚");return end
        commit(v,{action="artifact",level=v.lv})
    end)
    icon(p,"exchange",652,1203,66)
    txt(p,"兑换",652,1251,94,42,21,ink)
    tap(p,"exchange",652,1213,106,114,function()if not v.up then exchange(v) end end)
end
function M.active() return current~=nil end
function M.selected() return current and current.selected end
function M.close()
    if current then current.layer:Destroy();current=nil end
end
draw=function(v)
    local st=GD.main.heroResources
    v.st,v.book,v.lv=st,T.books[v.selected],T.level(st,v.selected)
    v.row=v.book[v.lv+1]
    v.material=require("hero_reward_view").describe(T.cfg.relics[v.selected].material).name
    v.revision=tonumber(T.read(st).revision) or 0
    v.seq=tonumber(st.sequence.skills or 0)
    v.layer:ClearChildren()
    v.modal=nil
    local h=v.height
    local p=put(v.layer,UI.Panel{id="duobao_page",pointerEvents="box-none"},v.w/3,v.top/1.5+h/2,720,h)
    v.extra=math.max(0,h-1280)
    v.body=put(p,UI.Panel{id="duobao_body",pointerEvents="box-none"},360,h/2,720,1280+v.extra)
    if h<1280 then
        local reserved=v.training and 168 or 94
        local scale=math.max(.1,(h-94-reserved)/(1280-94-reserved))
        v.body:SetStyle{scale=scale,top=(94+(640-94)*scale-640)*1.5}
    end
    v.footer=put(p,UI.Panel{id="duobao_footer",pointerEvents="box-none"},360,h-640,720,1280)
    if v.training then training(v,p)
    else
        if v.tab==1 then home(v,p) elseif v.tab==2 then extra.guard(v,p) else extra.array(v,p) end
        tabs(v,v.footer)
    end
    page.back(v.footer,v.opt,"duobao_back",function()
        if current~=v then return end
        if v.training and not v.direct then
            v.training=false;v.clock=0;v.up=nil;v.breaking=nil;draw(v)
        else
            M.close()
            v.back(v.changed)
        end
    end)
end
function M.open(opt,back,direct)
    local _,_,open,left=S.artifact(GD.main.heroResources)
    if not open then opt.notify("再完成 "..left.." 条主线任务后开放多宝殿");return end
    M.close()
    require("ui_atlas_images").prefetch({"duobao"})
    local layer=UI.Panel{id="duobao",position="absolute",left=0,top=0,backgroundColor="#FCF3E7",
        zIndex=170,onClick=function()end}
    opt.root:AddChild(layer)
    page.mount(layer)
    local v={opt=setmetatable({},{__index=opt}),layer=layer,back=back or function()end,training=direct,direct=direct,selected=1,clock=0}
    local relic,parts,array=T.dots(GD.main.heroResources)
    v.tab=parts and 2 or not relic and array and 3 or 1
    current=v
    local watch=require("gameui_layout").watchViewport(function(w,h,area)
        local top,bottom=math.max(area.sysTopInset,area.menuBottomInset),area.bottomInset
        if v.w==w and v.h==h and v.top==top and v.bottom==bottom then return end
        v.w,v.h,v.top,v.bottom=w,h,top,bottom
        v.height=(h-top-bottom)/1.5
        v.opt.sw,v.opt.sh,v.opt.topInset,v.opt.bottomInset=w,h,top,bottom
        layer:SetStyle{width=w,height=h}
        draw(v)
    end,true)
    watch(true)
    local poll=0
    function layer:Update(dt)
        if current~=v then return end
        poll=poll+dt
        watch(poll>=.5)
        if poll>=.5 then poll=0 end
        v.clock=v.clock+dt
        if v.up then
            v.up=v.up+dt
            if v.up>=(v.breaking and 1.2 or 1) then
                local flip=v.breaking
                v.up=nil;v.breaking=nil
                if flip and not v.modal then draw(v) end
            end
        end
    end
end
return M
