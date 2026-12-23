-- 封神灵宝。所有显示坐标以 720 宽为基准，库存只经资源事务提交。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Save=require("hero_resource_save")
local day=require("hero_gear_battle").day
local Q=require("hero_relic")
local C,P=Q.cfg,Q.rule
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local skin=require("hero_realm_skin")
local entry=require("hero_recruit_entry")
local fx=require("hero_recruit_fx")
local put,text,word,rect=D.put,F.text,D.word,D.rect
local ink,green,cream,edge="#61371F","#246558","#FFF8EB","#BF8856"
local colors={"#235B88","#733690","#974010","#AE2C21"}
local fills={"#D9EFFF","#EEE0FA","#FBD097","#FFDBCD"}
local lines={"#85B5D9","#C297DB","#D38A42","#DC8164"}
local tabs={"图鉴","寻宝","典故"}
local M={}
local c,render,detail,storyInfo
local index={}
do
    local ids={}
    for id in pairs(C.items) do ids[#ids+1]=id end
    table.sort(ids)
    for i,id in ipairs(ids) do index[id]=i-1 end
end
-- 彩色和灰态共用 21 列的坐标。每个 96 像素格子只显示中间的 92 像素。
local iconSize=92
local function icon(p,v,x,y,size,locked)
    local i=index[v.id]
    local k=size*1.5/iconSize
    local clip=put(p,UI.Panel{pointerEvents="none",overflow="hidden",opacity=locked and .66 or 1},x,y,size,size)
    clip:AddChild(UI.Panel{position="absolute",pointerEvents="none",backgroundFit="fill",
        backgroundImage=locked and "image/hero_relic/locked_1.png" or "image/hero_relic/icons_1.png",
        left=-(2+i%21*96)*k,top=-(2+i//21*96)*k,width=2048*k,height=2048*k})
end
local function tap(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="relic_"..id,onClick=fn},x,y,w,h)
end
local function dot(p,x,y)
    rect(p,x,y,12,12,"#EF341E","#53160B",0):SetStyle{rotate=45}
end
local function button(p,id,x,y,w,h,s,on,fn)
    local b=tap(p,id,x,y,w,h,fn)
    rect(b,w/2,h/2,w,h,on and green or "#FFF2D4",on and "#835132" or edge,11)
    text(b,s,w/2,h/2,w-6,h,h>60 and 26 or 22,on and cream or ink)
    return b
end
local function name(p,v,x,y,w)
    local g=v.grade
    rect(p,x,y,w,36,fills[g],lines[g],6)
    for _,d in ipairs({-1,1})do rect(p,x+d*(w/2-10),y,4,4,lines[g],nil,0):SetStyle{rotate=45} end
    word(p,v.nameCN,x,y,w-27,31,21,colors[g])
end
local function header(p,s,y)
    y=y or 133
    for _,d in ipairs({-1,1})do
        rect(p,360+d*242,y,161,1,edge)
        rect(p,360+d*150,y,7,7,"#AF713A",nil,0):SetStyle{rotate=45}
    end
    word(p,s,360,y,280,40,25,ink)
end
local function dismiss()
    if c and c.mask then c.mask:Destroy();c.mask=nil end
end
local function modal(title,h)
    dismiss()
    c.mask=put(c.root,UI.Panel{id="relic_mask",backgroundColor={15,8,10,178},onClick=dismiss},360,640,720,1280)
    local p=D.card(c.mask,360,640,606,h,c.opt)
    skin.heading(p,title,"relic_close",dismiss,c.opt.bindPressFeedback)
    return p
end
local function scroll(p,id,x,y,w,h,length)
    local sc=put(p,UI.ScrollView{id="relic_"..id,scrollY=true,showScrollbar=false},x,y,w,h)
    c.opt.setupScroll(sc)
    local body=UI.Panel{width=w*1.5,height=length*1.5,flexShrink=0,pointerEvents="box-none"}
    sc:AddChild(body)
    return body
end
local function list(rows,y,h,step,bind)
    local grid=UI.VirtualList{id="relic_list",width=1014,height=h*1.5,itemHeight=step*1.5,data=rows,
        createItem=function()return UI.Panel{width=1014,height=step*1.5,pointerEvents="box-none"}end,
        bindItem=function(cell,row)
            if cell.box then cell.box:Destroy() end
            cell.box=put(cell,UI.Panel{pointerEvents="box-none"},338,step/2,676,step)
            bind(cell.box,row)
        end,showScrollbar=false,poolBuffer=1}
    put(c.root,grid,360,y,676,h)
    local sc=grid.scrollView_
    c.opt.setupScroll(sc)
    sc:SetScrollDirect(0,math.min(c.offset[c.tab] or 0,math.max(0,#rows*step-h)*1.5))
    c.sc=sc
    return sc
end
local function show(tab,offset)
    if c.sc then c.offset[c.tab]=select(2,c.sc:GetScroll());c.sc=nil end
    if offset then c.offset[tab]=offset end
    if tab~=2 then c.result=nil end
    c.tab=tab
    render()
end
local function commit(req)
    local ctx=c
    if ctx.busy then return end
    ctx.busy=true
    req.day=day()
    local ok,out=GD.ChangeHeroResources("relic",(ctx.st.sequence.relic or 0)+1,req)
    ctx.busy=false
    if not ok then ctx.opt.notify((tostring(out):gsub("^.-:%d+: ","")));return end
    if out.duplicate then ctx.opt.notify("灵宝已变化，请重新选择");show(ctx.tab);return end
    if req.op=="draw" then ctx.result=out end
    show(ctx.tab)
    return out
end
local function amount(n,percent)
    if percent then return string.format("%+.4g%%",n/100) end
    return string.format("%+g",n)
end
local function describe(a)
    local s=require("hero_attributes").definition(a.type).note
    if a.up~=0 then s=s.." "..amount(a.up,a.type>6) end
    if a.scale~=0 then s=s.." "..amount(a.scale,true) end
    if a.res~=0 then s=s.." "..amount(a.res,true) end
    return s
end
local function attrs(rows,n)
    local a={}
    for i,r in ipairs(rows) do a[i]=describe(Q.attr(r,n)) end
    return table.concat(a,"   ")
end
local function info(title,rows)
    local h=math.min(870,153+#rows*60)
    local body=scroll(modal(title,h),"info",303,94+(h-136)/2,524,h-136,#rows*60)
    for i,s in ipairs(rows) do
        if i%2==1 then rect(body,262,i*60-30,520,56,"#F8E7CB") end
        word(body,s,262,i*60-30,504,55,22,ink)
    end
end
local function stats()
    local total={}
    for _,group in ipairs({Q.attributes(c.x)}) do
        for _,r in ipairs(group) do
            local a=total[r.type] or {type=r.type,up=0,scale=0,res=0}
            for _,k in ipairs({"up","scale","res"}) do a[k]=a[k]+r[k] end
            total[r.type]=a
        end
    end
    local rows={}
    for _,a in pairs(total) do if a.up~=0 or a.scale~=0 or a.res~=0 then rows[#rows+1]=describe(a) end end
    table.sort(rows)
    if #rows==0 then rows[1]="合成灵宝后获得常驻加成" end
    info("属性详情",rows)
end
local function rates()
    local groups,total=Q.pool(c.st)
    local rows={"普通寻宝按当前可掉落的品质计算"}
    for i,g in ipairs(groups) do
        rows[#rows+1]=Q.quality[i].."   "..(#g==0 and "暂无掉落" or string.format("%.2f%%",100*P.weights[i]/total))
    end
    rows[#rows+1]="同品质内等概率，"..(P.fullChance/100).."% 获得 "..P.pieces.." 残片，其余 "..P.fragment.." 残片"
    rows[#rows+1]="每 "..P.guarantee.." 次优先随机补齐一件未集齐的灵宝"
    rows[#rows+1]="当前可获得的灵宝均已集齐时，改得整份残片"
    info("寻宝概率",rows)
end
local function help()
    info("封神灵宝",{"通关第 "..Q.threshold.." 关开启，推进主线可寻得更多灵宝",
        "每日免费增加 "..P.daily.." 次，每首通一关增加 "..P.perStage.." 次","免费次数可累积，寻宝同时获得灵砂与对应品质精华",
        "次数包含开宝锤，免费次数不足时每次消耗一把",
        "集齐 "..P.pieces.." 枚残片后合成，灵砂用于提升等级","升星消耗同名残片，五星后改用同品质精华",
        "五星时剩余及新得残片自动等量转化为精华","合成后属性常驻，计次效果从合成后开始累计",
        "集齐同组灵宝可点亮典故，全员升星可提升典故"})
end
local function action(v,op)
    local out=commit({op=op,id=v.id})
    if out then
        detail(v)
        c.opt.notify(({compose="已合成",level="升级成功  ",star="升星成功  "})[op]..v.nameCN,"success")
    end
end
detail=function(v)
    local a=Q.info(c.x,v.id)
    local can,star,level,cost,price,balance=Q.cost(c.x,v)
    local owned=a.level>0
    local p=modal("灵宝详情",792)
    icon(p,v,303,152,iconSize,false)
    name(p,v,303,238,220)
    word(p,Q.quality[v.grade].."    "..(owned and (a.level.." 级   "..a.star.." 星") or "尚未合成"),303,285,500,40,23,colors[v.grade])
    local preview=owned and a or {star=0,level=1,hits=0}
    local r,extra=Q.passive(v,preview)
    local t=v.passive
    rect(p,303,409,532,190,"#F9E8CE","#D9B183",10)
    word(p,(owned and "当前" or "合成后").."    "..attrs(v.attrs,a.star),303,345,503,45,22,ink)
    if a.star<v.maxStar then word(p,"下一星    "..attrs(v.attrs,a.star+1),303,385,503,42,21,green) end
    word(p,r and ("灵效    "..describe(r)) or ("寻宝灵砂    "..amount(extra,true)),303,431,503,44,22,ink)
    if t[1]==0 then
        local modes={[2]="主线首领首通",[4]="灵兽牧场",[6]="器灵秘境",[8]="封神擂台"}
        word(p,(modes[t[2]] or "历练").."结算    "..a.hits.."/"..t[3],303,475,504,38,19,ink)
    elseif owned and price then
        local b,e=Q.passive(v,{level=a.level+1,star=a.star,hits=a.hits})
        word(p,"下一级    "..(b and describe(b) or ("寻宝灵砂 "..amount(e,true))),303,475,504,38,19,green)
    end
    if owned then
        word(p,price and ("灵砂  "..c.x.sand.."/"..price) or "等级已满",172,551,243,42,21,ink)
        word(p,cost and ((a.star>=5 and Q.quality[v.grade].."精华" or "残片").."  "..balance.."/"..cost) or "星级已满",434,551,245,42,21,ink)
        for i,k in ipairs({"level","star"}) do
            local yes=(k=="level" and level) or (k=="star" and star)
            button(p,k,172+262*(i-1),612,204,61,i==1 and "升级" or "升星",yes,function()
                if yes then action(v,k) else c.opt.notify("已满或材料不足") end
            end)
        end
    else
        word(p,v.gate>c.st.gear.cleared and ("通关第 "..v.gate.." 关后可寻得") or ("残片    "..a.pieces.."/"..P.pieces),303,550,511,45,23,ink)
        button(p,"compose",303,613,220,60,can and "合成" or "去寻宝",true,function()
            if can then action(v,"compose") else show(2) end
        end)
    end
    local s=C.stories[v.story]
    if s then button(p,"related",303,714,352,53,"典故 · "..s.nameCN,false,function()show(3,(s.id-1)*342*1.5)end)
    else word(p,"此宝独立成篇",303,711,480,45,21,ink) end
end
local function collectible(p,v,x,y,w,id)
    local a=Q.info(c.x,v.id)
    local can,star,level=Q.cost(c.x,v)
    rect(p,x,y+50,93,8,"#F1E3CF",nil,18)
    icon(p,v,x,y,iconSize,a.level==0 and not can)
    if a.level>0 then
        word(p,a.level.."级",x+39,y+46,55,25,17,cream,"#482515")
        for i=1,5 do
            local col=a.star>=i+5 and "#EF7850" or a.star>=i and "#FFCC5F" or "#F0E3C9"
            rect(p,x+(i-3)*20,y+76,12,12,col,a.star>=i and "#874423" or "#B39D80",1):SetStyle{rotate=45}
        end
    else
        if can then
            rect(p,x,y+32,83,35,green,"#FFE1A3",23)
            text(p,"合成",x,y+32,82,35,22,cream)
        end
        rect(p,x,y+76,116,25,can and green or "#E9D8BE",nil,10)
        if not can and a.pieces>0 then
            local fill=a.pieces*116/P.pieces
            rect(p,x-58+fill/2,y+76,fill,25,"#ECBD71",nil,9)
        end
        text(p,a.pieces.."/"..P.pieces,x,y+76,115,25,18,can and cream or ink)
    end
    name(p,v,x,y+113,w)
    if can or star or level then dot(p,x+w/2-13,y-49) end
    tap(p,id..v.id,x,y+38,w+8,198,function()detail(v)end)
end
local function album()
    local p=c.root
    rect(p,360,626,676,916,cream,edge,16)
    local rows,counts={},{}
    for _,g in ipairs({3,4,2,1}) do
        local stats={owned=0,stars=0}
        counts[g]=stats
        local row
        for _,v in ipairs(Q.byGrade[g]) do
            local a=Q.info(c.x,v.id)
            if a.level>0 then stats.owned=stats.owned+1;stats.stars=stats.stars+a.star end
            if c.filter==1 or select(c.filter-1,Q.cost(c.x,v)) then
                if not row or #row==4 then row={grade=g};rows[#rows+1]=row end
                row[#row+1]=v
            end
        end
    end
    if #rows==0 then
        text(p,"暂无符合条件的灵宝",360,535,510,50,26,ink)
        button(p,"empty",360,630,185,62,"去寻宝",true,function()show(2)end)
    else
        local sc=list(rows,626,906,222,function(cell,row)
            for i,v in ipairs(row) do collectible(cell,v,92+(i-1)*164,78,148,"item_") end
            rect(cell,338,221,636,1,"#DBB78D")
        end)
        local holder=put(p,UI.Panel{pointerEvents="none"},360,133,720,50)
        local last
        local function update()
            local i=math.max(1,math.min(#rows,1+math.floor(select(2,sc:GetScroll())/333)))
            local g=rows[i].grade
            if g==last then return end
            last=g
            if holder.title then holder.title:Destroy() end
            holder.title=put(holder,UI.Panel{pointerEvents="none"},360,25,720,50)
            local a=counts[g]
            header(holder.title,Q.quality[g].."灵宝   "..a.owned.."/"..#Q.byGrade[g].."   "..a.stars.." 星",25)
        end
        update()
        holder.Update=update
    end
    for i,s in ipairs({"全部","可合成","可升星","可升级"}) do
        local x=114+(i-1)*164
        button(p,"filter_"..i,x,1136,148,51,s,i==c.filter,function()c.filter=i;show(1,0)end)
        if c.flags[i] then dot(p,x+65,1114) end
    end
end
storyInfo=function(s)
    local n=Q.story(c.x,s)
    local rows={s.definitionCN}
    for i,r in ipairs(s.stars) do
        rows[#rows+1]=(i<=n and "已达成    " or "")..(r==0 and "集齐" or "全员 "..r.." 星").."    "..attrs(s.attrs,i)
    end
    info(s.nameCN,rows)
end
local function stories()
    local owned=0
    for _ in pairs(c.x.stories) do owned=owned+1 end
    header(c.root,"已点亮  "..owned.." / "..#C.stories)
    list(C.stories,671,1026,342,function(p,s)
        local n,can,count,need=Q.story(c.x,s)
        local tone=({colors[4],green,ink})[(s.id-1)%3+1]
        rect(p,338,171,674,326,cream,edge,15)
        rect(p,338,34,670,47,({"#F8E8D9","#E5EEE7","#F4EAD7"})[(s.id-1)%3+1],nil,8)
        word(p,s.nameCN,80,33,135,40,24,tone)
        rect(p,150,32,1,24,"#C99C73")
        word(p,s.definitionCN,354,33,388,39,19,"#644C35")
        text(p,count.."/"..#s.members,580,33,68,42,20,tone)
        rect(p,634,33,28,28,"#FFF7DD",edge,22)
        text(p,"?",634,33,27,26,20,ink)
        tap(p,"story_info_"..s.id,338,33,670,48,function()storyInfo(s)end)
        for j,id in ipairs(s.members) do
            collectible(p,C.items[id],338+(j-(#s.members+1)/2)*math.min(200,636/#s.members),122,139,"member_")
        end
        rect(p,338,264,630,1,"#DFBA91")
        local label=not need and "已圆满" or need==0 and "集齐点亮" or ("全员 "..need.." 星")
        word(p,label,88,298,137,41,21,ink)
        word(p,attrs(s.attrs,need and n+1 or n),316,298,308,42,22,green)
        button(p,"story_"..s.id,571,298,151,48,can and (n==0 and "点亮" or "提升") or not need and "已圆满" or count<#s.members and "去寻宝" or "查看",can,function()
            if can then
                if commit({op="story",id=s.id}) then c.opt.notify(s.nameCN..(n==0 and "已点亮" or "已提升"),"success") end
            elseif count<#s.members then show(2) else storyInfo(s) end
        end)
        if can then dot(p,638,277) end
    end)
end
local function rewards(p,result)
    local rows=result.rows
    local one,hundred=#rows==1,#rows==100
    local h=hundred and 681 or 507
    if hundred then
        put(p,UI.Panel{pointerEvents="none",backgroundGradient={type="linear",direction="to-bottom",
            from={52,36,44,0},to={52,36,44,255}}},360,536,676,158)
        rect(p,360,700,676,178,"#34242C",nil,12)
    end
    rect(p,360,108+h/2,676,h,{36,19,31,172},nil,14)
    local heading=word(p,"寻宝所得",360,145,580,47,29,"#FFEDC4","#311E1A")
    local bands={}
    local function reward(host,i,y)
        local row=rows[i]
        local v=C.items[row.id]
        local x=one and 331.5 or 67+132.4*((i-1)%5)
        local size=one and iconSize or 81
        fx.backlight(host,x*1.5,y*1.5,size*1.5,v.grade-2,i)
        icon(host,v,x,y,size)
        local tone=({"#AAE1FF","#E4B7FF","#FFD570","#FF917E"})[v.grade]
        word(host,v.nameCN,x,y+(one and 95 or 60),one and 340 or 126,40,one and 32 or 21,tone,"#301913")
        word(host,row.pieces>0 and ("残片 ×"..row.pieces) or ("精华 ×"..row.essence),x,y+(one and 141 or 93),180,38,one and 27 or 19,cream,"#301913")
        tap(host,"result_"..i,x,y+32,one and 252 or 129,172,function()
            if c.entry then entry.stop(c) else detail(v) end
        end)
    end
    local columns={1,1,2,3,3}
    if hundred then
        -- 回执顺序固定。仅为虚拟列表的可见行和缓冲行建节点，三列组分别接入共用入场动画。
        local data={}
        for i=1,#rows,5 do data[#data+1]=i end
        for j=1,3 do
            bands[j]={props={pointerEvents="box-none"},cells={},SetStyle=function(self,style)
                for _,cell in ipairs(self.cells) do cell:SetStyle(style) end
            end}
        end
        local grid=UI.VirtualList{id="relic_results",width=994.5,height=810,itemHeight=270,data=data,
            showScrollbar=false,poolBuffer=1,
            createItem=function()
                local cell=UI.Panel{width=994.5,height=270,pointerEvents="box-none"}
                cell.columns={}
                for j,band in ipairs(bands) do
                    local host=put(cell,UI.Panel{pointerEvents="box-none"},331.5,90,663,180)
                    cell.columns[j]=host
                    band.cells[#band.cells+1]=host
                end
                return cell
            end,
            bindItem=function(cell,first)
                for _,host in ipairs(cell.columns) do host:ClearChildren() end
                for j,col in ipairs(columns) do reward(cell.columns[col],first+j-1,61) end
            end}
        put(p,grid,360,452,663,540)
        local sc=grid.scrollView_
        c.opt.setupScroll(sc)
    else
        for i=1,one and 1 or 3 do
            bands[i]=put(p,UI.Panel{pointerEvents="box-none"},360,365,663,368)
        end
        for i=1,#rows do reward(bands[columns[(i-1)%5+1]],i,one and 123 or 61+(i-1)//5*180) end
    end
    local essence=0
    for _,row in ipairs(rows) do if row.pieces>0 then essence=essence+row.essence end end
    local summary="灵砂 +"..result.sand..(essence>0 and ("    精华 +"..essence) or "")
    word(p,(hundred and "上下滑动查看全部 100 件     " or "")..summary,360,hundred and 754 or 577,625,40,20,"#FFE3A3","#362017")
    return heading,bands
end
local function seek()
    local p,x=c.root,c.x
    rect(p,360,908,676,533,cream,edge,16)
    put(p,UI.Panel{backgroundImage="image/hero_relic/seek.png",backgroundFit="fill",pointerEvents="none",borderRadius=16},360,361.5,676,507)
    local heading,bands
    if c.result then heading,bands=rewards(p,c.result) end
    if not c.result or #c.result.rows~=100 then
        local missing=false
        for _,v in ipairs(Q.sorted) do
            local a=Q.info(x,v.id)
            if v.gate<=c.st.gear.cleared and a.level==0 and a.pieces<P.pieces then missing=true;break end
        end
        local n=x.total%P.guarantee
        local hint=missing and "必定集齐一件新灵宝" or ("必得 "..P.pieces.." 枚同名残片")
        word(p,"再寻宝 "..(P.guarantee-n).." 次，"..hint,360,700,620,48,25,ink)
        local step=550/P.guarantee
        for i=1,P.guarantee do
            rect(p,85+(i-.5)*step,755,step-4,15,i<=n and "#DA9244" or "#EFDEBF",i<=n and "#A46528" or "#DABC8F",6)
        end
    end
    for _,d in ipairs({-1,1}) do rect(p,360+d*156,804,283,1.2,"#D3A46B") end
    rect(p,360,804,9,9,"#9F6231",nil,0):SetStyle{rotate=45}
    for i,s in ipairs({"百连寻宝","十连寻宝","跳过动画"}) do
        local count=i==1 and 100 or 10
        local active=i==3 and x.skip==1 or i~=3 and x.count==count
        local center=91+(i-1)*209
        rect(p,center,877,31,31,active and green or "#FFF5DD",edge,7)
        if active then
            rect(p,center-6,881,5,12,cream,nil,1):SetStyle{rotate=-45}
            rect(p,center+4,876,5,22,cream,nil,1):SetStyle{rotate=37}
        end
        text(p,s,center+73,877,110,44,22,ink)
        tap(p,"check_"..i,center+47,877,162,65,function()
            if c.entry then entry.stop(c);return end
            c.result=nil
            local skip=x.skip==1
            if i==3 then skip=not skip end
            commit({op="prefs",count=i==3 and x.count or active and 1 or count,skip=skip})
        end)
    end
    local enough=c.left>=x.count
    local tone=enough and ink or colors[4]
    word(p,"剩余 "..c.left.." 次",235,975,217,56,24,tone)
    word(p,"本次消耗 "..x.count.." 次",475,975,235,56,24,tone)
    if c.hammers>0 then
        local use=math.min(c.hammers,math.max(0,x.count-c.left+c.hammers))
        word(p,"含开宝锤 "..c.hammers.." 把，本次使用 "..use.." 把",360,1019,560,34,19,ink)
    end
    local btn=button(p,"draw",360,1085,266,75,x.count==100 and "百连寻宝" or x.count==10 and "十连寻宝" or "寻宝",enough,function()
        if c.entry then entry.stop(c);return end
        if select(2,Q.view(c.st,day()))<x.count then c.opt.notify("次数不足，首通主线或次日可获得次数");return end
        commit({op="draw",count=x.count})
    end)
    if heading and x.skip==0 then
        -- 动画期间用透明热区接住跳过操作，避免连点重复扣次数。
        local skip=tap(p,"skip",360,451,676,687,function()entry.stop(c)end)
        local hit=tap(p,"skip_button",360,1085,266,75,function()entry.stop(c)end)
        entry.play(c,heading,bands,btn)
        local restore=c.entry.restore
        c.entry.restore=function()restore();skip:Destroy();hit:Destroy()end
    end
end
local function leave()
    local ctx=c
    entry.stop(ctx)
    c=nil
    ctx.root:Destroy()
    if ctx.close then ctx.close() end
end
render=function()
    entry.stop(c)
    if c.root then c.root:Destroy();c.mask=nil end
    c.st=Save.read(GD.main)
    c.x,c.left,c.hammers=Q.view(c.st,day())
    c.flags=Q.dots(c.x)
    local p=F.mount(put(c.opt.root,UI.Panel{id="relic_main",zIndex=9800,onClick=function()end},360,640,720,1280))
    c.root=p
    word(p,"封神灵宝",116,48,190,59,44,"#412618")
    rect(p,227,49,19,33,"#BD3420",nil,4)
    for i=1,2 do text(p,tabs[c.tab]:sub(i*3-2,i*3),227,29+i*13,18,16,12,cream) end
    F.action(p,560,42,c.tab==2 and "寻宝概率" or "属性详情",c.tab==2 and 38 or 40)
    F.action(p,659,42,"说明",39)
    tap(p,"stats",560,51,92,93,c.tab==2 and rates or stats)
    tap(p,"help",659,51,83,93,help)
    if c.tab==1 then album() elseif c.tab==2 then seek() else stories() end
    F.back(p,c.opt,"relic_back",leave)
    local dots={c.flags.album,c.left>0,c.flags.story}
    for i,s in ipairs(tabs) do
        local x=207+(i-1)*162
        F.tab(p,x,1234,s,c.tab==i)
        if dots[i] then dot(p,x+57,1210) end
        tap(p,"tab_"..i,x,1234,152,72,function()if i~=c.tab then show(i) end end)
    end
end
function M.open(opt,close)
    if c or not Q.open(GD.main.heroResources) then return end
    D.prepare()
    c={tab=1,filter=1,offset={},opt=opt,close=close}
    render()
end
return M
