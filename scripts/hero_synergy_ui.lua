-- 一组对应三门神通，每门神通有两枚或三枚符文。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local GD=require("gamedata")
local S=require("hero_skill")
local B=require("hero_synergy")
local A=require("hero_attributes")
local p=require("hero_skill_ui").parts
local box,word=p.box,p.word
local cream,gold,muted=0xfff0c8,0xffcf67,0x93765c
local M={}
local function value(k,n)
    return A.definition(k).nameCN.." +"..string.format("%g%%",n/100)
end
local function summary(ctx,g,help)
    if help then
        local card=p.popup(ctx,"共鸣说明",1070,function()M.open(ctx,g)end)
        for i,s in ipairs({
            "激活传奇符文后，再获得同名副本，点阵图中的“激活”点亮玉符。数量表示可转化的副本，绿色数字为预计增加的经验。",
            "点击任一带数量的玉符，立即消耗本组所有已点亮玉符的全部副本，每枚增加 "..B.cfg[g].exp.." 点经验。已消耗的副本无法用于飞升。",
            "五组分别积累经验，两个掌控组独立计算。点击任一高亮行，激活本组全部已达到的档位。",
            "已激活的加成各门派共享，无需上阵对应神通。点击总加成可查看全部已激活属性。"
        }) do p.paragraph(card,s,470,245+(i-1)*209,780,209) end
        return
    end
    local rows={}
    for i,r in ipairs(B.attributes(GD.main.heroResources)) do
        rows[i]={A.definition(r.type).nameCN,string.format("+%g%%",(r.scale+r.up)/100)}
    end
    require("hero_detail_ui").attributes(ctx.access or {},{{title="各门派共享",rows=rows,empty="尚未激活共鸣加成"}},
        function(h)return p.popup(ctx,"共鸣总加成",h*1.5,function()M.open(ctx,g)end,true)end)
end
-- 复用境界面板的绘制工具、图鉴的切页资源、神通图集和现有玉符。
local skin=require("hero_realm_skin")
local function draw(host,x,y,w,h,paint)
    return skin.ornament(host,x/1.5,y/1.5,w/1.5,h/1.5,function(path,rect,c)
        nvgScale(c,2/3,2/3)
        paint(path,rect,c)
    end)
end
local function caption(host,title,x,y,w,h,size,color,edge)
    local t=word(host,title,x,y,w,h,size,color)
    if edge then t:SetStyle{textStroke={width=3,color=p.color(edge)}} end
    return t
end
local function mirror(c,w,fn)
    fn()
    nvgSave(c);nvgTranslate(c,w,0);nvgScale(c,-1,1);fn();nvgRestore(c)
end
-- 将已确认阵图的山门、石阶与法坛放在同一个绘制层，装配状态与点击留在上层。
local function hall(path,rect,c)
    nvgSave(c)
    nvgScale(c,900/540,690/416)
    nvgIntersectScissor(c,0,0,540,416)
    rect(0,0,540,416,0,0x343e42,nil,nil,0xecad63)
    nvgBeginPath(c);nvgCircle(c,270,178,268)
    nvgFillPaint(c,nvgRadialGradient(c,270,178,10,268,nvgRGBA(255,247,201,255),nvgRGBA(251,190,90,0)))
    nvgFill(c)
    for _,r in ipairs({139,147,153}) do
        nvgBeginPath(c);nvgCircle(c,270,158,r)
        nvgStrokeColor(c,nvgRGBA(255,236,179,95));nvgStrokeWidth(c,1);nvgStroke(c)
    end
    mirror(c,540,function()
        path({0,255,60,110,78,146,132,92,148,64,165,61,181,111,199,150,226,173,244,144,281,249,281,280,0,280},0x878678)
        path({147,70,164,61,155,97,150,91,139,156,137,103,129,116},0xc1b58d)
        path({4,216,80,129,138,180,166,158,204,136,192,169,220,211,272,243,0,298},0x737b74)
        path({91,137,117,128,136,111,149,128,177,136,152,140,152,157,170,163,98,163,113,157,113,140},0x61513c)
        rect(117,139,11,14,0,0xffdc97);rect(134,139,11,14,0,0xf6d299)
        path({0,0,213,0,142,23,137,41,104,50,83,66,74,235,102,270,89,323,0,322},0x422f24,0x302019,3)
        path({0,0,192,0,132,15,103,16,97,25,10,25},0x703f25,0x241913,3)
        rect(26,60,49,176,1,0x503728,0x291c17,3)
        path({57,65,72,65,68,230,54,230},0x745034)
        for _,y in ipairs({37,51,86,96,211,221,245,263,285}) do
            local w=y<60 and 92 or y>230 and 90 or 49
            rect(51-w/2,y,w,7,1,0x845836,0x362116,2)
        end
    end)
    rect(0,210,540,206,0,0x855b3c,nil,nil,0x41251d)
    for i=0,7 do
        local left=174-i*19
        local y=211+i*12
        path({left,y,540-left,y,556-left,y+8,left-16,y+8},0xaa804f,0x644021,1.4)
    end
    local function ellipse(y,w,h,col,edge)
        nvgBeginPath(c);nvgEllipse(c,270,y,w,h)
        nvgFillColor(c,nvgRGBA(col>>16,(col>>8)&255,col&255,255));nvgFill(c)
        nvgStrokeColor(c,nvgRGBA(edge>>16,(edge>>8)&255,edge&255,255));nvgStrokeWidth(c,2);nvgStroke(c)
    end
    ellipse(339,241,55,0x724329,0x392116)
    ellipse(330,228,50,0x90653b,0xdaa263)
    ellipse(326,170,33,0x68402a,0xd4ac6e)
    mirror(c,540,function()
        path({11,391,22,340,39,340,23,321,18,309,81,309,77,322,61,340,76,340,96,389},0x634332,0x351c12,3)
        path({34,308,28,296,45,278,43,291,57,268,69,294,63,308},0xffc467,0xffeabd,2)
        path({21,313,78,313,75,320,25,320},0xb3733c)
    end)
    nvgBeginPath(c);nvgRect(c,0,0,540,416)
    nvgFillPaint(c,nvgRadialGradient(c,270,191,100,311,nvgRGBA(41,20,10,0),nvgRGBA(41,20,10,168)))
    nvgFill(c)
    nvgRestore(c)
end
local function tabs(o,st,group,select)
    for i=1,5 do
        local on=i==group
        local b=box(o,470+(i-3)*176,on and 1418 or 1423,169,86,nil,0,nil,function()select(i)end,"synergy_tab_"..i)
        b:SetStyle{backgroundImage="image/evolution/Button_Skill_"..(on and "Selected" or "Normal")..".png",backgroundFit="fill"}
        local label=word(b,S.cfg.groups[i].name,84.5,42,165,80,25,on and 0x873b13 or 0x765435)
        if not on then label:SetStyle{fontWeight="normal"} end
        if B.dot(st,i) then p.dot(b,105,8) end
    end
end
-- 光效随宿主绘制，虚拟列表换行无需再创建计时器。
local function glow(c,x,y,r,alpha,hot)
    nvgBeginPath(c)
    nvgCircle(c,x,y,r)
    nvgFillPaint(c,nvgRadialGradient(c,x,y,2,r,
        nvgRGBA(255,hot and 244 or 153,hot and 156 or 16,math.floor(alpha)),nvgRGBA(255,131,14,0)))
    nvgFill(c)
end
local function star(path,x,y,r)
    local a=r*.24
    path({x-r,y,x-a,y-a,x,y-r*1.35,x+a,y-a,x+r,y,x+a,y+a,x,y+r*1.35,x-a,y+a},0xfffac5)
end
local function shine(path,c,x,y,f)
    local light=math.sin(math.pi*f)^2
    nvgSave(c)
    nvgTranslate(c,x,y)
    nvgScale(c,1,.73)
    glow(c,0,0,68+15*light,165+90*light)
    glow(c,0,0,41+12*light,80+80*light,true)
    for i=-1,1,2 do
        local u=(f+i*.25)%1
        star(path,(26+13*u)*i,-i*(24+16*u),9*math.sin(math.pi*u))
    end
    nvgRestore(c)
end
local function rowFlash(path,c,w,h,t)
    local f=t/(29/30)
    if f>=1 then return end
    nvgSave(c)
    nvgIntersectScissor(c,0,0,w,h)
    nvgGlobalAlpha(c,1-f)
    local x=-100+(w+260)*math.min(1,f*1.6)
    nvgBeginPath(c)
    nvgRect(c,0,0,w,h)
    nvgFillPaint(c,nvgLinearGradient(c,x-152,0,x,40,nvgRGBA(255,228,109,25),nvgRGBA(255,180,34,180)))
    nvgFill(c)
    path({x,0,x+65,0,x-12,h,x-77,h},0xfff9c8)
    for i=1,16 do
        local y=(i*49)%101+38-f*65
        star(path,(i-.5)*w/16,y,(6+5*math.sin(i+f*9)))
    end
    nvgRestore(c)
end
local function rewards(o,ctx,spec,level,claimed,claim,previous,offset)
    local started=time:GetElapsedTime()
    p.scrollFrame(o,470,1106,874,458)
    local w,h=864,150
    local function create()
        local cell=UI.Panel{width=w,height=h}
        draw(cell,w/2,h/2,w,h,function(path,rect,c)
            local fill=cell.taken and 0xffe5aa or cell.ready and 0xffedc9 or 0xfff3de
            rect(0,0,w,h,0,fill)
            if cell.ready then
                local phase=(time:GetElapsedTime()/.9)%1
                local pulse=math.sin(math.pi*phase)^2
                nvgSave(c)
                nvgGlobalAlpha(c,.5+.5*pulse)
                rect(9,8,w-18,h-16,6,nil,0xffbc39,12)
                rect(9,8,w-18,h-16,6,nil,0xb76a16,5)
                rect(9,8,w-18,h-16,6,nil,0xfff590,3)
                local sx=35+(w-70)*phase
                star(path,sx,9,12*pulse)
                star(path,w-sx,h-9,12*pulse)
                nvgRestore(c)
                shine(path,c,769,74,phase)
            elseif cell.taken then
                if previous and cell.rank>previous then rowFlash(path,c,w,h,time:GetElapsedTime()-started) end
                rect(704,46,130,58,12,0xffefc4,0xc99451,2)
            end
            path({192,26,192,h-26},nil,0xe2c393,1.5)
            if cell.rank<#spec.levels and not cell.ready then path({16,h-1,w-16,h-1},nil,0xdcb985,1.5) end
        end)
        cell.rankLabel=word(cell,"",96,50,150,69,31,0x97501e)
        word(cell,"共鸣",96,100,146,56,19,0x94653b):SetStyle{fontWeight="normal"}
        cell.lines={word(cell,"",442,48,442,60,22),word(cell,"",442,98,442,60,22)}
        cell.stateLabel=caption(cell,"激活",769,74,178,65,27,0xfff9b2,0x9e4509)
        cell.stamp=word(cell,"已激活",769,74,156,65,22,0x376444)
        cell.props.onClick=function()if cell.ready then claim() end end
        return cell
    end
    local function bind(cell,row,i)
        cell.rank=i
        cell.taken=i<=claimed
        cell.ready=i>claimed and i<=level
        cell.rankLabel:SetText(tostring(i))
        cell.rankLabel:SetStyle{fontColor=p.color(cell.taken and 0x426a44 or cell.ready and 0xb44410 or 0x896e53)}
        cell.stateLabel:SetVisible(cell.ready)
        cell.stamp:SetVisible(cell.taken)
        for j,label in ipairs(cell.lines) do
            local v=row.attrs[j]
            label:SetText(v and value(v[1],v[2]) or "")
            label:SetStyle{top=(#row.attrs==1 and 44 or 18+(j-1)*50),fontWeight="normal",fontColor=p.color(cell.taken and 0x582b0d or 0x806345)}
        end
        cell.id="synergy_claim_"..i
    end
    local viewport=h*3
    local list=UI.VirtualList{id="synergy_list",width=w,height=viewport,itemHeight=h,itemGap=0,
        data={},createItem=create,bindItem=bind,showScrollbar=false,poolBuffer=2}
    -- 与背包相同，首次布局前按固定视口取可见行，避免预建整张等级表。
    function list:CalculateVisibleRange()
        local count=#self.props.data
        if count==0 then return 0,0 end
        local y=math.max(0,math.min(count*h-viewport,self.scrollOffset_ or 0))
        return math.floor(y/h)+1,math.min(count,math.ceil((y+viewport)/h))
    end
    p.put(o,list,470,1106,w,viewport)
    list:SetData(spec.levels)
    if ctx.access and ctx.access.setupScroll then ctx.access.setupScroll(list.scrollView_) end
    local y=offset or math.max(0,claimed-1)*h
    if y>0 then list.scrollView_:SetScrollDirect(0,math.min(y,(#spec.levels-3)*h)) end
    return list,function(nextLevel)
        level=nextLevel
        list:Refresh()
    end
end
-- nd_skill 的配置顺序是左、上、右。符文从左下沿外圈依次排到右下。
local positions={{264,377},{450,246},{636,377}}
local outer={
    [2]={{{136,491},{136,276}},{{340,115},{560,115}},{{764,276},{764,491}}},
    [3]={{{133,483},{82,353},{150,228}},{{304,102},{450,70},{596,102}},{{750,228},{818,353},{767,483}}}
}
local function progressText(field,progress,extra,need)
    if extra==0 then
        caption(field,need>0 and progress.."/"..need or "已满级",450,516,424,52,22,cream,0x321b12)
        return
    end
    local parts={tostring(progress),"(+"..extra..")","/"..need}
    local widths,total={},0
    local face=Theme.FontFace(nil,"bold")
    local size=22
    repeat
        total=0
        for i,s in ipairs(parts) do
            widths[i]=UI.MeasureTextWidth(s,Theme.FontSize(size),face)+4
            total=total+widths[i]
        end
        if total<=418 or size<=16 then break end
        size=size-1
    until false
    local x=450-total/2
    for i,s in ipairs(parts) do
        caption(field,s,x+widths[i]/2,516,widths[i]+12,52,size,i==2 and 0xd6f58b or cream,i==2 and 0x214010 or 0x321b12)
        x=x+widths[i]
    end
end
local function halo(host)
    draw(host,64,64,166,166,function(path,_,c)
        local t=time:GetElapsedTime()
        local r=74+4*math.sin(t*1.5*math.pi)
        nvgBeginPath(c)
        nvgCircle(c,83,83,r)
        nvgFillPaint(c,nvgRadialGradient(c,83,83,44,r,nvgRGBA(255,198,64,10),nvgRGBA(255,213,98,165)))
        nvgFill(c)
        nvgStrokeColor(c,nvgRGBA(255,235,153,170))
        nvgStrokeWidth(c,2)
        nvgStroke(c)
        for j=1,4 do
            local a=t*1.6+j*math.pi/2
            local x,y=83+r*math.cos(a),83+r*math.sin(a)
            path({x-4,y,x,y-7,x+4,y,x,y+7},0xfff2b3)
        end
    end)
end
local function available(host)
    draw(host,64,63,150,108,function(path,_,c)
        shine(path,c,75,54,time:GetElapsedTime()%1.2/1.2)
    end)
    local label=caption(host,"激活",64,63,126,70,25,0xffed88,0x8e400f)
    function label:Update(dt)
        local t=time:GetElapsedTime()%1.2
        self:SetStyle{opacity=(150+105*math.abs(t-.6)/.6)/255}
    end
end
local function array(field,ctx,g,st,level,progress,need,offer)
    local runes=require("hero_rune_ui")
    local total,batch=B.pending(st,g)
    local extra=need>0 and total*B.cfg[g].exp or 0
    local skills={}
    for i=1,3 do skills[i]=S.cfg.active[3*(g-1)+i] end
    draw(field,450,345,900,690,function(path,rect,c)
        hall(path,rect,c)
        for i,s in ipairs(skills) do
            local pos=positions[i]
            local line={450,405,pos[1],pos[2]}
            path(line,nil,0x472819,19)
            path(line,nil,ctx.view.level>=s.level and 0xf89c38 or 0x846642,10)
            if ctx.view.level>=s.level then path(line,nil,0xffdf90,3) end
            for j,id in ipairs(s.variants) do
                local dest=outer[#s.variants][i][j]
                line={pos[1],pos[2],dest[1],dest[2]}
                path(line,nil,0x4a3222,12)
                if B.lit(st,id) then
                    path(line,nil,0xec7723,9)
                    path(line,nil,0xffcc69,4)
                else path(line,nil,0x947348,4) end
            end
        end
        path({378,405,450,333,522,405,450,477},0xbc7536,0x422416,5)
        path({386,405,450,341,514,405,450,469},0x355a56,0xffc864,3)
        path({395,405,450,350,505,405,450,460},nil,0xd2a15a,2)
        path({215,517,233,494,667,494,685,517,667,540,233,540},0x684430,0x341e16,3)
        path({223,517,236,500,664,500,677,517,664,534,236,534},0x221b20,0xdba460,2)
        if extra>0 then rect(238,504,math.min(424,(progress+extra)/need*424),26,5,0x945023) end
        local width=need==0 and 424 or math.floor(progress/need*424)
        if width>0 then rect(238,504,width,26,5,0xffd66a,nil,nil,0xc26422) end
        for _,x in ipairs({219,681}) do path({x-10,517,x,505,x+10,517,x,529},0xe8b465,0x4e2b1e,2) end
    end)
    for i,s in ipairs(skills) do
        local pos=positions[i]
        local function details(id)
            if ctx.view.level<s.level then ctx.tip(s.level.."级解锁");return end
            runes.details(ctx,s,id)
        end
        local tile=box(field,pos[1],pos[2],126,126,nil,nil,nil,function()details()end,"synergy_skill_"..s.id)
        -- 共鸣页只显示神通本体，解锁状态由上面的亮线表达。
        p.tile(tile,s.icon,63,63,126)
        for j,id in ipairs(s.variants) do
            local dest=outer[#s.variants][i][j]
            local lit=B.lit(st,id)
            local can=need>0 and B.available(st,id)>0
            local b=box(field,dest[1],dest[2],127,127,nil,0,nil,function()
                if can then offer(id,lit,total,batch) end
            end,"synergy_rune_"..id)
            if lit then
                if can then halo(b)
                else require("hero_rune_fx").available(b,64,64) end
            end
            runes.slotSeal(b,st,id,64,64,false,not lit)
            if can and not lit then
                require("hero_rune_fx").dimSeal(b,64,64,127*1.09)
                available(b)
            elseif lit and can then
                local s="x"..batch[id]
                caption(b,s,66,101,112,42,#s>6 and 16 or 20,0xffe884,0x572400):SetStyle{textAlign="right"}
            end
        end
    end
    caption(field,tostring(level),450,401,136,85,level>=100 and 29 or 40,gold,0x422717)
    caption(field,"共鸣等级",450,461,341,66,27,cream,0x4c2411)
    progressText(field,progress,extra,need)
    caption(field,"所有门派同类型神通的符文共鸣加成通用",450,632,860,75,22,0xffe2a3,0x3a1c10)
end
-- 回执已落档，阵图上的飞光和延迟刷新只影响本次打开的窗口。
local function unlock(path,c,x,y,t)
    local f=t/(17/30)
    if f>=1 then return end
    local spread=1-(1-f)^3
    nvgSave(c)
    nvgGlobalAlpha(c,1-f*f)
    glow(c,x,y,105,230,true)
    nvgBeginPath(c)
    nvgCircle(c,x,y,18+73*spread)
    nvgStrokeWidth(c,8-6*f)
    nvgStrokeColor(c,nvgRGBA(255,238,130,235))
    nvgStroke(c)
    for j=1,10 do
        local a=j*math.pi/5+.24
        local dx,dy=math.cos(a),math.sin(a)
        local r=(64+j%3*18)*spread
        path({x+dx*r*.65,y+dy*r*.65,x+dx*r,y+dy*r},nil,0xffcf56,4*(1-f))
        star(path,x+r*dx,y+r*dy,(6+j%3*3)*(1-f*f))
    end
    nvgRestore(c)
end
local function flight(field,g,ids,single,arrive,finish)
    local points={}
    for i=1,3 do
        local variants=S.cfg.active[3*(g-1)+i].variants
        for j,id in ipairs(variants) do
            if ids[id] then points[#points+1]=outer[#variants][i][j] end
        end
    end
    local t=0
    local fx=draw(field,450,345,900,690,function(path,_,c)
        nvgIntersectScissor(c,0,0,900,690)
        if single and points[1] then unlock(path,c,points[1][1],points[1][2],t) end
        if t<.3 then
            for _,point in ipairs(points) do
                local x,y=point[1],point[2]
                if not single then glow(c,x,y,92,220*(1-t/.3),true) end
                for k=6,0,-1 do
                    local f=(t-k*.013)/.2
                    if f>=0 and f<=1 then
                        local u,v=x+(450-x)*f,y+(517-y)*f
                        glow(c,u,v,38-4*k,245-k*22,true)
                        if k==0 then star(path,u,v,15) end
                    end
                end
            end
        elseif t<1.3 then
            local f=t-.3
            nvgSave(c)
            nvgGlobalAlpha(c,1-f)
            glow(c,450,517,100,205,true)
            for _,sign in ipairs({-1,1}) do
                local x=450+sign*218*(1-(1-f)^2)
                glow(c,x,517,68,240,true)
                star(path,x,517,18)
                for j=1,5 do
                    star(path,450+sign*j*41,515-f*(46+j%3*28),9*math.sin(math.pi*f))
                end
            end
            nvgRestore(c)
        end
    end)
    function fx:Update(dt)
        t=t+dt
        if t>=.3 and arrive then arrive();arrive=nil end
        if t>=1.3 then finish();self:SetVisible(false);self.Update=nil end
    end
end
function M.open(ctx,g,feedback)
    g=g or 1
    local st=GD.main.heroResources
    local spec=B.cfg[g]
    local level,progress,need,claimed=B.progress(st,g)
    local list,showLevel
    local cooldowns=feedback and feedback.cooldowns or {}
    local function update(req)
        req.group=g
        local offset=list.scrollOffset_
        local nextCtx=require("hero_rune_ui").save(ctx,req)
        if not nextCtx then return end
        local effect={offset=offset,cooldowns=cooldowns}
        if req.action=="activateThrough" then
            effect.previous=claimed
        else
            effect.ids=req.batch or {[req.id]=true}
            effect.before=st
            effect.oldLevel=level
            effect.single=req.action=="lightRune"
            cooldowns[req.id]=time:GetElapsedTime()+1
        end
        M.open(nextCtx,g,effect)
    end
    local o=p.popup(ctx,"符文共鸣",1570)
    local info=box(o,94,80,76,76,nil,0,nil,function()summary(ctx,g,true)end,"synergy_help")
    p.icon(info,39,38,38,63)
    local field=box(o,470,499,900,690,nil,0,nil,function()end)
    local layer=box(field,450,345,900,690,nil,0,nil,function()end)
    local function offer(id,lit,count,batch)
        if time:GetElapsedTime()<(cooldowns[id] or 0) then return end
        if lit then update({action="convertRunes",id=id,batch=batch,total=count})
        else update({action="lightRune",id=id}) end
    end
    local function refresh()
        layer:ClearChildren()
        array(layer,ctx,g,st,level,progress,need,offer)
    end
    if feedback and feedback.ids then
        local _,oldProgress,oldNeed=B.progress(feedback.before,g)
        array(layer,ctx,g,feedback.before,feedback.oldLevel,oldProgress,oldNeed,function()end)
        feedback.before=nil
        flight(field,g,feedback.ids,feedback.single,refresh,function()showLevel(level)end)
    else refresh() end
    local total=box(field,70,81,123,123,nil,0,nil,function()summary(ctx,g,false)end,"synergy_total")
    box(total,61,44,73,73,0x815032,37,0xffd991)
    draw(total,61,44,48,48,function(path)
        path({5,39,43,39,5,39},nil,cream,4)
        for i,h in ipairs({19,8,14}) do path({i*12,32,i*12,h},nil,cream,6) end
    end)
    caption(total,"总加成",61,101,138,47,19,cream,0x422014)
    list,showLevel=rewards(o,ctx,spec,feedback and feedback.oldLevel or level,claimed,function()
        update({action="activateThrough",rank=level,from=claimed})
    end,feedback and feedback.previous,feedback and feedback.offset)
    tabs(o,st,g,function(i)if i~=g then M.open(ctx,i) end end)
end
return M
