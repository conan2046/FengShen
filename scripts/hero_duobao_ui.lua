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
local sizes={seal={321,310},banner={242,268},jade={236,268},exchange={64,66},
    attrs={44,38},boost={43,56},slot={56,58},dial={454,454},hall={720,840}}
local relics={"seal","banner","jade"}
local fx=require("hero_duobao_fx")
local M={}
local current
local draw
local function icon(p,key,x,y,d,dim)
    local w,h=table.unpack(sizes[key])
    local k=d/math.max(w,h)
    local locked=dim and (key=="slot" or key=="boost")
    return put(p,UI.Panel{backgroundImage="image/duobao/"..key..(locked and "_locked" or "")..".png",backgroundFit="contain",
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
local function rank(lv)
    if lv==0 then return "未修炼" end
    if lv==#C.artifact then return "五阶·圆满" end
    if lv%10==0 then return num[lv//10].."阶 · "..lv.."级" end
    return (lv<10 and "初始" or num[lv//10].."阶").." · "..num[lv%10].."重"
end
local function attrText(id,up,scale)
    return require("hero_attributes").definition(id).nameCN..string.format(" +%g%%",(up+scale)/100)
end
local function effect(row)
    if row.unlock>0 then return "开启第四被动位" end
    if row.enhance>0 then return "强化第"..num[row.enhance].."被动位" end
    return attrText(table.unpack(row.attrs[1]))
end
local function dialog(v,title,h)
    local mask=UI.Panel{id="duobao_modal",position="absolute",top=0,left=0,width="100%",height="100%",
        backgroundColor={20,13,5,155},zIndex=50}
    local function close() if v.modal==mask then v.modal=nil;mask:Destroy() end end
    mask.props.onClick=close
    v.layer:AddChild(mask)
    v.modal=mask
    local card=D.card(mask,v.w/3,v.h/3,598,h,v.opt,"duobao_card")
    skin.heading(card,title,"duobao_close",close,v.opt.bindPressFeedback)
    return card,close
end
local function info(v,title,lines)
    local h=206+46*#lines
    local p,close=dialog(v,title,h)
    for i,t in ipairs(lines) do D.word(p,t,299,60+i*46,524,44,24,i==1 and jade or ink) end
    D.button(p,"duobao_ok","知道了",299,h-64,false,close)
end
local function details(v)
    local lines={"开天印 "..v.lv.."级  ·  累计常驻属性"}
    for _,a in ipairs(S.artifactAttributes(GD.main.heroResources)) do
        lines[#lines+1]=attrText(a.type,a.up,a.scale)
    end
    if v.lv==0 then lines[2]="尚未修炼，暂无属性加成" end
    info(v,"详细属性",lines)
end
local function commit(v,request)
    if v~=current or request.level~=v.lv then return end
    local ok,msg=GD.ChangeHeroResources("skills",v.seq+1,request)
    if not ok then draw(v);v.opt.notify(tostring(msg));return end
    if msg.duplicate then draw(v);v.opt.notify("进度已变化，请重新确认");return end
    if request.action=="artifact" then
        v.up=0;v.breaking=(request.level+1)%10==0
    end
    v.changed=true
    draw(v)
    local label=request.action=="artifactExchange" and "已兑换悟道晶 ×"..request.count
        or "开天印已升至"..v.lv.."级"
    if request.action=="artifact" and v.lv%10==0 then label=label.."，"..effect(C.artifact[v.lv]) end
    v.opt.notify(label,"success")
end
local function exchange(v)
    local deal=C.artifactExchange
    local st=GD.main.heroResources
    local have=count(st,deal.cost)
    local crystals=count(st,deal.item)
    local gap=math.max(0,v.row.count-crystals)
    local cap=math.min(have//deal.price,9007199254740991-crystals)
    local n=math.min(math.max(1,gap),cap)
    local p,close=dialog(v,"兑换悟道晶",492)
    D.icon(p,deal.cost,117,102,58)
    txt(p,"天工神心",212,102,134,45,23,ink)
    D.word(p,"持有 "..have,404,102,219,43,23,jade)
    txt(p,deal.price.." 枚天工神心可兑换 1 枚悟道晶",299,162,510,40,22,muted)
    local total=txt(p,"",299,322,535,45,23,ink)
    local qty=txt(p,"",217,244,146,44,25,ink)
    local function set(k)
        n=math.max(0,math.min(cap,math.max(1,k)))
        qty:SetText(GD.fmtNum(n))
        total:SetText(n==0 and "可兑换数量不足" or "消耗 "..GD.fmtNum(n*deal.price).." 枚，获得悟道晶 ×"..GD.fmtNum(n))
    end
    for _,a in ipairs({{"minus",105,"−",function()set(n-1)end},{"plus",330,"＋",function()set(n+1)end},
        {"fill",456,"补足本级",function()
            if gap==0 then v.opt.notify("本级悟道晶已足够");return end
            set(gap)
            if cap<gap then v.opt.notify("天工神心不足，已选可兑数量") end
        end}}) do
        local w=a[1]=="fill" and 154 or 61
        page.plate(p,a[2],244,w,57,"#FFE4AB","#96673C")
        txt(p,a[3],a[2],244,w,53,23,ink)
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
        info(v,"多宝殿",{"点选宝签可查看神器。","开天印与神通共用修炼等级。","每修炼十级，觉醒一项神器权能。","万灵幡、天机玉简暂未开放。"})
    end)
    icon(p,"hall",360,515,840)
    rect(p,360,95,720,2,"#7E4927")
    fx.relic(p,v,360,389,i==1 and 321 or 268,function()
        return icon(p,relics[i],360,389,i==1 and 321 or 268,i~=1)
    end)
    if i~=1 then page.glyph(p,35,360,400,77) end
    put(p,D.label(names[i],42,"#98351e","#fff5d7"),360,579,264,64)
    rect(p,360,633,218,45,"#225948","#654127",29)
    rect(p,360,633,210,37,nil,"#D7B473",26)
    txt(p,i==1 and rank(v.lv) or "暂未开放",360,631,202,40,24,"#FFF1C7")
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
    btn(v,p,"enter",i==1 and "前往修炼" or "暂未开放",803,246,77,i~=1,function()
        if i~=1 then v.opt.notify(names[i].."暂未开放");return end
        v.clock=0;v.training=true;draw(v)
    end)
    local strip=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},360,1048,720,268)
    put(strip,UI.Panel{backgroundImage="image/fengshen_ui/mist_terrace.png",backgroundFit="fill",pointerEvents="none"},360,360,720,720)
    rect(p,360,914,720,5,"#F2BD6E","#713E25")
    for j,name in ipairs(names) do
        local x,sel=140+(j-1)*220,i==j
        rect(p,x,1046,194,218,sel and "#F9CE78" or "#E9DAC3",sel and "#903B1A" or "#866444",24)
        rect(p,x,1046,176,200,sel and "#FFF1C6" or "#F6ECDA",sel and "#AA6527" or "#C4A783",15)
        icon(p,relics[j],x,1028,j==1 and 133 or 128,j~=1)
        rect(p,x,1124,175,44,sel and "#985022" or "#795E49",nil,9)
        txt(p,name,x,1122,164,40,23,"#FFF5D9")
        if j==1 then
            rect(p,x-53,959,66,28,"#915020",nil,7)
            txt(p,v.lv.."级",x-53,958,64,27,18,"#FFF7D4")
        else
            rect(p,x,1024,54,54,"#4A3528","#F8E5B6",45)
            page.glyph(p,35,x,1022,42)
        end
        if sel then page.glyph(p,45,x+80,954,36) end
        tap(p,"card_"..j,x,1046,194,218,function()select(j)end)
    end
    for j,name in ipairs({"神器","金身","太虚阵"}) do
        local x=207+(j-1)*162
        page.tab(p,x,1234,name,j==1)
        tap(p,"tab_"..j,x,1234,150,70,function()
            if j>1 then v.opt.notify(name.."暂未开放") end
        end)
    end
end
local function milestone(v,stage)
    local row=C.artifact[stage*10]
    local lines={stage.."阶 · 开天印"..(stage*10).."级解锁",effect(row)}
    if row.unlock>0 then lines[#lines+1]="角色达到"..C.fourthLevel.."级后可装配" end
    lines[#lines+1]=v.lv>=stage*10 and "已觉醒" or "尚未觉醒"
    info(v,"神器觉醒",lines)
end
local labels={{130,548,111},{72,433,111},{72,300,111},{140,156,146},{360,111,146},
    {580,156,146},{648,300,124},{648,433,124},{590,548,146}}
local function dial(v,p)
    local lv=v.lv
    local base=math.max(0,math.min(lv-(v.breaking and 1 or 0),#C.artifact-1)//10*10)
    icon(p,"dial",360,367,454)
    fx.dial(p,lv-base,labels)
    for i,pos in ipairs(labels) do
        local x,y=fx.point(i)
        local a,b,w=table.unpack(pos)
        local level=base+i
        local on=level==lv
        local title=effect(C.artifact[level])
        local d=on and 46 or 38
        local locked=level>lv
        rect(p,x,y,d,d,locked and "#C1BFBB" or on and "#F8CD6B" or "#F7DC99",locked and "#84827F" or "#725132",40)
        rect(p,x,y,d-10,d-10,locked and grayFill or on and red or jade,locked and grayEdge or "#805A35",34)
        txt(p,tostring(level),x,y,36,28,on and 18 or 15,locked and gray or "#FFF9DD")
        rect(p,a,b,w,34,locked and grayFill or on and red or "#E4F3DC",locked and grayEdge or on and "#7A361D" or "#69997B",12)
        txt(p,title,a,b-1,w-3,31,18,locked and gray or on and "#FFF3C9" or "#205946")
        local function peek()
            info(v,"修炼属性",{"开天印 "..level.."级",title,level<=lv and "已生效" or "修炼至该等级后生效"})
        end
        tap(p,"node_"..i,x,y,50,51,peek)
        tap(p,"attr_"..i,a,b,w,46,peek)
        if v.up and (v.breaking or on) then fx.burst(p,v,x,y,22,(i-1)*(v.breaking and .06 or 0),.62,"duobao_flash_"..i) end
    end
    local row=C.artifact[base+10]
    local reached=lv>=base+10
    rect(p,360,578,80,80,reached and "#FFF0C2" or grayFill,reached and "#855227" or gray,61)
    rect(p,360,578,70,70,nil,reached and "#C89957" or grayEdge,56)
    icon(p,row.unlock>0 and "slot" or "boost",360,578,58,not reached)
    page.glyph(p,reached and 45 or 35,390,551,29)
    txt(p,(base+10).."级"..effect(row),360,643,368,45,22,reached and jade or gray)
    tap(p,"node_10",360,601,290,130,function()milestone(v,base//10+1)end)
    if v.breaking then fx.burst(p,v,360,578,40,.54,.66,"duobao_flash_10") end
    fx.relic(p,v,360,322,188,function()return icon(p,"seal",360,322,188)end)
    put(p,D.label("开天印",34,red,"#FFF3CF"),360,454,190,54)
    txt(p,rank(lv),360,495,213,42,23,ink)
    rect(p,59,606,56,56,"#FFF1CF","#93693F",44)
    icon(p,"attrs",59,606,44)
    txt(p,"详细属性",59,651,100,32,18,ink)
    tap(p,"details",59,618,108,102,function()details(v)end)
end
local function awakening(v,p)
    local stage=v.lv//10
    rect(p,360,894,678,437,"#FFF7E9","#9E7851",23)
    rect(p,360,894,670,429,nil,"#D6BC95",19)
    for _,d in ipairs({-1,1}) do
        rect(p,360+185*d,707,220,1.5,"#C6A578")
        rect(p,360+75*d,707,7,7,"#AD7941",nil,0):SetStyle{rotate=45}
    end
    txt(p,"神器觉醒",360,706,191,39,23,ink)
    rect(p,360,775,474,3,grayEdge)
    if stage>1 then rect(p,124+(stage-1)*59,775,(stage-1)*118,3,jade) end
    rect(p,360,980,592,224,"#F6EAD4","#BB9667",15)
    local list=put(p,UI.ScrollView{id="duobao_list",scrollY=true,showScrollbar=false,
        scrollbarInteractive=false},360,980,586,222)
    v.opt.setupScroll(list)
    local offset=0
    for i=1,#C.artifact//10 do
        local row=C.artifact[10*i]
        local on,near=i<=stage,i==stage+1
        local x=124+118*(i-1)
        local col=on and jade or gray
        rect(p,x,775,78,78,on and "#D6E8CF" or grayFill,col,61)
        rect(p,x,775,70,70,nil,on and "#95AD79" or grayEdge,55)
        icon(p,row.unlock>0 and "slot" or "boost",x,775,56,not on)
        page.glyph(p,on and 45 or 35,x+28,750,29)
        txt(p,on and i.."阶已觉醒" or i.."阶解锁",x,837,115,37,19,col)
        tap(p,"stage_"..i,x,794,111,126,function()milestone(v,i)end)
        local slot=row.unlock>0
        -- 初始窗口完整容纳三行。三阶后首屏定位最后三行，避免露出上一行的半截说明。
        local h=slot and 90 or (stage>=3 and i>=3) and 74 or 66
        local line=UI.Panel{id="duobao_line_"..i,width=879,height=h*1.5,flexShrink=0,
            backgroundColor=not on and "#E4E2DD" or nil,onClick=function()milestone(v,i)end}
        list:AddChild(line)
        if i>1 then rect(line,293,1,560,1.3,on and "#D3B58C" or "#BDBBB6") end
        txt(line,num[i].."阶",55,h/2,95,44,21,col)
        rect(line,109,h/2,1.3,29,on and "#C5A277" or grayEdge)
        txt(line,effect(row),235,h/2-(slot and 14 or 0),242,39,22,on and ink or gray)
        if slot then
            local ready=tonumber(GD.main.heroResources.actor.level)>=C.fourthLevel
            txt(line,ready and on and "可在神通页装配" or "角色达到"..C.fourthLevel.."级后可装配",244,h/2+18,266,33,17,on and "#87532B" or gray)
        end
        txt(line,on and "已觉醒" or near and "下一阶" or "未觉醒",515,h/2,109,43,20,col)
        if v.breaking and stage==i then
            fx.burst(p,v,x,775,40,0,.95,"duobao_awaken_fx")
            fx.row(line,v,586,h)
        end
        if i<math.min(stage,3) then offset=offset+h end
    end
    if offset>0 then list:SetScrollDirect(0,offset*1.5) end
end
local function training(v,p)
    page.title(p,"kaitian",0)
    page.action(p,659,42,"说明",39)
    page.action(p,562,42,"神器特性",38)
    tap(p,"help",659,48,91,84,function()
        info(v,"神器修炼",{"消耗悟道晶，每次修炼一级。","点击圆盘刻度可查看对应属性。","每十级觉醒一阶，解锁对应权能。","向上滑动觉醒列表可查看后续效果。","天工神心可兑换悟道晶，兑换后手动修炼。"})
    end)
    tap(p,"features",562,48,94,84,function()
        local lines={"开天印 · 强化被动神通"}
        for i=1,#C.artifact//10 do lines[#lines+1]=i.."阶   "..(i*10).."级   "..effect(C.artifact[i*10]) end
        lines[#lines+1]="第四被动位还需角色达到"..C.fourthLevel.."级"
        info(v,"神器特性",lines)
    end)
    dial(v,p)
    awakening(v,p)
    local row=v.row
    if not row then
        txt(p,"已臻圆满",360,1150,380,51,25,jade)
        btn(v,p,"upgrade","已满级",1222,218,71,true,function()v.opt.notify("开天印已满级")end)
        return
    end
    local have=count(GD.main.heroResources,row.item)
    local enough=have>=row.count
    D.icon(p,row.item,249,1150,48)
    txt(p,"悟道晶",314,1150,84,46,21,ink)
    D.word(p,GD.fmtNum(have).." / "..row.count,434,1150,157,45,24,enough and jade or red)
    local function source()
        require("hero_item_access_ui").open(v.opt,row.item,function(route)
            if route.page=="duobao" then exchange(v);return end
            M.close()
            v.back(v.changed)
            v.opt.go(route)
        end,{{name="多宝殿",action="天工神心兑换",page="duobao"}})
    end
    tap(p,"material",365,1150,300,59,function()if not v.up then source() end end)
    btn(v,p,"upgrade","修炼",1222,218,71,not enough or v.breaking,function()
        if v.up then return end
        if not enough then v.opt.notify("悟道晶不足，还需 "..(row.count-have).." 枚");return end
        commit(v,{action="artifact",level=v.lv})
    end)
    icon(p,"exchange",652,1203,66)
    txt(p,"兑换",652,1251,94,42,21,ink)
    tap(p,"exchange",652,1213,106,114,function()if not v.up then exchange(v) end end)
end
function M.active() return current~=nil end
function M.close()
    if current then current.layer:Destroy();current=nil end
end
draw=function(v)
    local st=GD.main.heroResources
    v.lv,v.row=S.artifact(st)
    v.seq=tonumber(st.sequence.skills or 0)
    v.layer:ClearChildren()
    v.modal=nil
    local h=(v.h-v.bottom-v.top)/1.5
    local p=put(v.layer,UI.Panel{pointerEvents="box-none"},v.w/3,v.top/1.5+h/2,720,1280)
    if h<1280 then p:SetStyle{scale=h/1280} end
    if v.training then training(v,p) else home(v,p) end
    page.back(p,v.opt,"duobao_back",function()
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
    D.prepare()
    local layer=UI.Panel{id="duobao",position="absolute",left=0,top=0,backgroundColor="#FCF3E7",
        zIndex=170,onClick=function()end}
    opt.root:AddChild(layer)
    page.mount(layer)
    local v={opt=opt,layer=layer,back=back or function()end,training=direct,direct=direct,selected=1,clock=0}
    current=v
    local watch=require("gameui_layout").watchViewport(function(w,h,area)
        v.w,v.h,v.top,v.bottom=w,h,math.max(area.sysTopInset,area.menuBottomInset),area.bottomInset
        layer:SetStyle{width=w,height=h}
        draw(v)
    end)
    watch(true)
    function layer:Update(dt)
        if current~=v then return end
        watch()
        v.clock=v.clock+dt
        if v.up then
            v.up=v.up+dt
            if v.up>=(v.breaking and 1.2 or 1) then
                local flip=v.breaking
                v.up=nil;v.breaking=nil
                if flip then draw(v) end
            end
        end
    end
end
return M
