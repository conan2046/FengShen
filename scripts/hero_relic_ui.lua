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
local S=require("hero_scroll_skin")
local progress=require("hero_progress_bar")
local entry=require("hero_recruit_entry")
local fx=require("hero_recruit_fx")
local put,text,word,rect=D.put,F.text,D.word,D.rect
local ink,green,white,edge="#284F70","#14685D","#FFFFFF","#94BCD6"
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
    for i,id in ipairs(ids) do
        local n=i-1
        index[id]={x=2+n%21*96,y=2+n//21*96,w=92,h=92}
    end
end
-- 同一张图集。每个 96 像素格子只显示中间的 92 像素。
local Gray=require("ui_grayscale")
local icons="image/ui_atlases/icons_1.png"
local lockedIcons=Gray.image(icons,2048,2048,{
    luma={.30,.58,.12},gain={.83,.82,.78},bias={32/255,29/255,28/255}
})
local iconSize=92
function M.portrait(id,side,locked)
    local image=UI.Panel{width=side,height=side,flexShrink=0,pointerEvents="none",backgroundFit="fill",backgroundImage=icons,opacity=locked and .66 or 1}
    Gray.bind(image,locked and lockedIcons or nil,index[id])
    return image
end
local function icon(p,v,x,y,size,locked)
    return put(p,M.portrait(v.id,size*1.5,locked),x,y,size,size)
end
local function tap(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="relic_"..id,onClick=fn},x,y,w,h)
end
local dot=require("hero_auto_fx").diamond
local function button(p,id,x,y,w,h,s,on,fn)
    local b=tap(p,id,x,y,w,h,fn)
    local secondary=not on or id=="return"
    S.paint(b,secondary)
    S.actionLabel(b,s,w/2,h/2-1,w-6,h,h>60 and 26 or 22,secondary)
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
    S.art(p,"df_ys_16",360,y,396,48)
    word(p,s,360,y,310,40,25,white,"#214A76")
end
local function dismiss()
    if c and c.mask then c.mask:Destroy();c.mask=nil end
end
local function modal(title,h)
    dismiss()
    local center
    c.mask,center=F.pageMask(c.layer,"relic_mask",{8,23,44,166},dismiss)
    local p=put(center,UI.Panel{onClick=function()end},360,640,606,h)
    S.frame(p,title,"relic_close",dismiss,nil,c.opt.bindPressFeedback)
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
    h=h+c.extra
    local grid=UI.VirtualList{id="relic_list",width=1014,height=h*1.5,itemHeight=step*1.5,data=rows,
        createItem=function()return UI.Panel{width=1014,height=step*1.5,pointerEvents="box-none"}end,
        bindItem=function(cell,row)
            if cell.box then cell.box:Destroy() end
            cell.box=put(cell,UI.Panel{pointerEvents="box-none"},338,step/2,676,step)
            bind(cell.box,row)
        end,showScrollbar=false,poolBuffer=1}
    put(c.root,grid,360,y+c.extra/2,676,h)
    local sc=grid.scrollView_
    c.opt.setupScroll(sc)
    sc:SetScrollDirect(0,math.min(c.offset[c.tab] or 0,math.max(0,#rows*step-h)*1.5))
    c.sc=sc
    return sc
end
local function show(tab,offset)
    dismiss()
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
    local panel=modal(title,h)
    local y=94+(h-136)/2
    S.art(panel,"jb_bg_01",303,y,550,h-114)
    local body=scroll(panel,"info",303,y,524,h-136,#rows*60)
    for i,s in ipairs(rows) do
        if i%2==1 then rect(body,262,i*60-30,520,56,"#EAF6FC",nil,6) end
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
    for _,a in pairs(total) do
        if a.up~=0 or a.scale~=0 or a.res~=0 then
            local name=require("hero_attributes").definition(a.type).note
            rows[#rows+1]={name,describe(a):sub(#name+2),a.type}
        end
    end
    table.sort(rows,function(a,b)return a[3]<b[3]end)
    require("hero_detail_ui").attributes(c.opt,{{title="灵宝常驻加成",rows=rows,empty="合成灵宝后获得常驻加成"}},
        function(h)return modal("属性详情",h)end,{
            titleBackground=function(p,x,y)S.art(p,"df_ys_16",x,y,280,42)end,
            titleColor=white,divider=edge})
end
local function rates()
    local rows={}
    for _,id in ipairs({P.normal,P.high}) do
        rows[#rows+1]=id==P.normal and "普通寻宝" or ("每第 "..P.guarantee.." 次寻宝")
        local pool,total=Q.rates(id)
        for _,r in ipairs(pool) do
            rows[#rows+1]=r.label.."    "..string.format("%.2f%%",r.weight*100/total)
        end
    end
    info("寻宝概率",rows)
end
local function help()
    require("hero_help_ui").show(c.opt,606,function(h)return modal("封神灵宝说明",h)end,{
        {"寻宝与消耗","第 "..P.openDay.." 天且主线领奖 "..P.tasks.." 条后开启。",
            "每日免费 "..P.daily.." 抽，完整观看视频可再抽 "..P.ad.." 次，次日重置。",
            "其余每抽消耗一把开宝锤，十连、百连按整档消耗。每日最多 "..P.dailyLimit.." 抽。",
            "每次获得灵砂或同名残片，每第 "..P.guarantee.." 抽获得地品或天品残片 50 枚。"},
        {"合成与升星","集齐 "..P.pieces.." 枚残片后合成，灵砂用于提升等级。",
            "升星消耗同名残片，五星后改用同品质精华。","五星时剩余及新得残片自动等量转化为精华。"},
        {"灵宝与典故","合成后属性常驻，计次效果从合成后开始累计。","集齐同组灵宝可点亮典故，全员升星可提升典故。"}
    })
end
local starPalette={[0]=0xB7B4AD,0xFFCA53,0xFC7352}
local function stars(p,x,y,n,size)
    require("hero_pet_detail").stars(p,x,y,n,size,nil,starPalette)
end
-- 残片使用统一拼片标记；灵砂和精华直接读取道具图集。
local function fragment(p,x,y,size)
    skin.ornament(p,x,y,size,size,function(path,_,vg)
        nvgScale(vg,size/32,size/32)
        nvgLineJoin(vg,NVG_ROUND)
        path({3,8,11,8,10,5,11,2,14,1,17,2,18,5,17,8,25,8,25,15,28,14,31,16,31,20,
            28,22,25,21,25,29,17,29,18,26,17,23,14,22,11,23,10,26,11,29,3,29,3,21,6,22,
            9,20,9,16,6,14,3,15},0xFFCC56,0x6D391B,1.8)
        path({5,10,21,10,21,12,7,12,7,13,5,13},0xFFF1AE)
    end)
end
M.fragment=fragment
local essenceArt=P.essenceIds
local function source(kind,have,need,v)
    local access=require("hero_item_access_ui")
    if kind then
        if kind==157 then return access.show(kind,need) end
        return access.show(kind,need,{amount=have,hideCount=false})
    end
    access.show({name=v.nameCN.."残片",description="寻宝获得，用于合成"..v.nameCN.."或将其升至五星。",
        amount=have,base=fills[v.grade],border=lines[v.grade],drawIcon=fragment,
        routes={{name="灵宝寻宝",action="前往寻宝",run=function()show(2)end}}},need)
end
local function material(p,x,y,id,kind,have,need,v)
    local amountText,color=require("hero_detail_ui").amount(need,have)
    local w=math.max(206,74+#amountText*14)
    S.art(p,"bb_bg_01",x,y,w,40).atlasSliceScale=.8
    text(p,amountText,x,y,w-56,36,23,color)
    local anchor
    anchor=tap(p,id,x-w/2+9,y,52,52,function()
        if c.entry then entry.stop(c);return end
        source(kind,have,need,v)
    end)
    if kind then D.icon(anchor,kind,26,26,48) else fragment(anchor,26,26,41) end
end
local function divider(p,y,label)
    S.art(p,"df_ys_16",321,y,240,39)
    word(p,label,321,y,140,40,23,white,"#214A76")
end
local function qualityTitle(p,v,a,locked)
    local q=v.grade
    local light=({{108,190,255},{192,141,255},{255,177,62},{255,92,67}})[q]
    local iconY=-142
    skin.ornament(p,321,iconY,292,292,function(_,_,vg)
        nvgBeginPath(vg)
        nvgCircle(vg,146,146,145)
        nvgFillPaint(vg,nvgRadialGradient(vg,146,146,35,145,
            nvgRGBA(light[1],light[2],light[3],187),nvgRGBA(light[1],light[2],light[3],0)))
        nvgFill(vg)
    end)
    icon(p,v,321,iconY,iconSize*2,locked):SetStyle{opacity=1}
    -- 四个品质共用底牌，仅名称按品质着色。
    S.art(p,"df_ys_16",321,42,364,58)
    stars(p,321,-15,a.star,32)
    local tint=({"#79CCFF","#D493FF","#FFB439","#FF7260"})[q]
    word(p,v.nameCN,321,42,180,46,30,tint,"#172C4A")
    word(p,math.max(1,a.level).."级",449,42,66,36,22,white,"#214A76")
end
local function passiveText(v,a)
    local r=Q.passive(v,a)
    return r and describe(r) or "寻宝不享受额外灵砂加成"
end
local function compare(p,y,current,nextValue)
    if not nextValue or current==nextValue then word(p,current,321,y,523,40,24,ink);return end
    word(p,current,181,y,235,40,22,ink)
    skin.ornament(p,321,y,26,20,function(path)
        path({0,7,15,7,15,1,25,10,15,19,15,13,0,13},0x72B5DC,0x346899,1)
    end)
    word(p,nextValue,461,y,235,40,22,green)
end
local function action(v,op)
    local out=commit({op=op,id=v.id})
    if out then
        detail(v,op=="star" and "star" or "level")
        if op=="compose" then
            local rows={}
            for i,r in ipairs(v.attrs) do rows[i]=describe(Q.attr(r,0)) end
            require("hero_reward_ui").relic(c.layer,v.nameCN,v.grade,M.portrait(v.id,276),rows)
        else
            c.opt.notify((op=="level" and "升级成功  " or "升星成功  ")..v.nameCN,"success")
        end
    end
end
detail=function(v,tab,maximum)
    local a=Q.info(c.x,v.id)
    local can,star,level,cost,price,balance=Q.cost(c.x,v,c.st)
    local owned=a.level>0
    tab=tab or (price and "level" or "star")
    if v.maxLevel==1 then tab="star" end
    local mode=not owned and "compose" or tab
    dismiss()
    local center
    c.mask,center=F.pageMask(c.layer,"relic_mask",{8,23,44,194},dismiss)
    require("hero_item_access_ui").bindShopReturn(c.mask,function()
        show(c.tab)
        detail(v,tab,maximum)
    end)
    local p=S.card(center,360,706,642,568,"relic_detail","qc_bg_02")
    local t=v.passive
    local preview={level=maximum and v.maxLevel or math.max(1,a.level),star=maximum and v.maxStar or a.star,
        hits=maximum and t[1]==0 and t[3] or a.hits}
    local nextValue
    if not maximum and owned and ((mode=="level" and price) or (mode=="star" and cost)) then
        nextValue={level=a.level+(mode=="level" and 1 or 0),star=a.star+(mode=="star" and 1 or 0),hits=a.hits}
    end
    qualityTitle(p,v,preview,not owned)
    -- 关闭热区下沿为面板内 17，预览按钮上沿为 20。
    local top=put(center,UI.Panel{pointerEvents="box-none"},649,410,102,78)
    S.panelClose(top,"relic_close",dismiss,c.opt.bindPressFeedback)
    if C.stories[v.story] then
        button(p,"related",79,42,116,44,"典故预览",false,function()show(3,(v.story-1)*342*1.5)end)
    end
    button(p,"max",562,42,116,44,maximum and "返回详情" or "满级预览",false,function()detail(v,tab,not maximum)end)
    if maximum then
        word(p,"满级预览   "..v.maxLevel.."级   "..v.maxStar.."星",321,106,506,46,24,colors[v.grade])
    elseif owned then
        for i,k in ipairs({"level","star"}) do
            if k=="star" or v.maxLevel>1 then
                local x=v.maxLevel==1 and 321 or 228+(i-1)*186
                button(p,"mode_"..k,x,108,174,45,i==1 and "升级" or "升星",tab==k,function()detail(v,k)end)
                if (i==1 and level) or (i==2 and star) then dot(p,x+78,88) end
            end
        end
    else
        word(p,"未合成 · 合成后生效",321,103,500,37,21,ink)
    end
    divider(p,163,"基础属性")
    S.art(p,"jb_bg_01",321,228,558,88)
    for i,row in ipairs(v.attrs) do
        compare(p,208+(i-1)*39,describe(Q.attr(row,preview.star)),nextValue and describe(Q.attr(row,nextValue.star)))
    end
    divider(p,304,"被动效果")
    S.art(p,"jb_bg_01",321,369,558,88)
    if t[1]==0 then
        local modes={[2]="主线首领首通",[4]="灵兽牧场",[6]="器灵秘境",[8]="封神擂台"}
        local function perHit(state)
            return passiveText(v,{level=state.level,star=state.star,hits=1})
        end
        compare(p,349,"每次"..perHit(preview),nextValue and "每次"..perHit(nextValue))
        local total=preview.hits==0 and "尚未累计" or ("累计"..passiveText(v,preview))
        word(p,modes[t[2]].."  "..preview.hits.."/"..t[3].."    "..total,321,389,532,36,20,green)
    else
        compare(p,369,passiveText(v,preview),nextValue and passiveText(v,nextValue))
    end
    if maximum then
        button(p,"return",321,490,209,61,"返回详情",true,function()detail(v,tab)end)
        return
    end
    local ready,need,have,kind,label
    if mode=="compose" then
        ready,need,have,label=can,P.pieces,a.pieces,"合成"
    elseif mode=="level" then
        ready,need,have,kind,label=level,price,c.x.sand,158,"升级"
    else
        ready,need,have,label=star,cost,balance,"升星"
        kind=a.star>=5 and essenceArt[v.grade] or nil
    end
    if not need then
        word(p,mode=="level" and "已满级" or "已满星",321,486,426,46,26,green)
        return
    end
    material(p,321,450,"material",kind,have,need,v)

    local b=button(p,mode,321,512,202,58,label,ready,function()
        if ready then action(v,mode) else source(kind,have,need,v) end
    end)
    if ready then dot(b,196,5) end
end
local function collectible(p,v,x,y,w,id)
    local a=Q.info(c.x,v.id)
    local can,star,level=Q.cost(c.x,v,c.st)
    rect(p,x,y+50,93,8,"#BAD8E9",nil,18)
    icon(p,v,x,y,iconSize,a.level==0)
    if a.level>0 then
        word(p,a.level.."级",x+39,y+46,55,25,17,white,"#21476D")
        stars(p,x,y+76,a.star,18)
    else
        if can then
            S.actionFace(p,x,y+32,83,35,false)
            S.actionLabel(p,"合成",x,y+31,82,35,22,false)
        end
        progress(p,x,y+76,116,25,a.pieces/P.pieces)
        fragment(p,x-48,y+76,23)
        D.progressText(text(p,a.pieces.."/"..P.pieces,x+6,y+76,92,25,18,white))
    end
    name(p,v,x,y+113,w)
    if can or star or level then dot(p,x+w/2-13,y-49) end
    tap(p,id..v.id,x,y+38,w+8,198,function()detail(v)end)
end
local function album()
    local p=c.root
    local y=626+c.extra/2
    S.art(p,"qc_bg_02",360,y,698,930+c.extra)
    S.art(p,"jb_bg_01",360,y,676,906+c.extra)
    local rows,counts={},{}
    for _,g in ipairs({3,4,2,1}) do
        local stats={owned=0,stars=0}
        counts[g]=stats
        local row
        for _,v in ipairs(Q.byGrade[g]) do
            local a=Q.info(c.x,v.id)
            if a.level>0 then stats.owned=stats.owned+1;stats.stars=stats.stars+a.star end
            if c.filter==1 or select(c.filter-1,Q.cost(c.x,v,c.st)) then
                if not row or #row==4 then row={grade=g};rows[#rows+1]=row end
                row[#row+1]=v
            end
        end
    end
    if #rows==0 then
        text(p,"暂无符合条件的灵宝",360,y-91,510,50,26,ink)
        button(p,"empty",360,y+4,185,62,"去寻宝",true,function()show(2)end)
    else
        local sc=list(rows,626,906,222,function(cell,row)
            for i,v in ipairs(row) do collectible(cell,v,92+(i-1)*164,78,148,"item_") end
            if row~=rows[#rows] then rect(cell,338,221,636,1,edge) end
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
        button(p,"filter_"..i,x,1136+c.extra,148,51,s,i==c.filter,function()c.filter=i;show(1,0)end)
        if c.flags[i] then dot(p,x+65,1114+c.extra) end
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
    header(c.root,"已点亮  "..owned.." / "..#C.stories,126)
    S.art(c.root,"jb_bg_01",360,671+c.extra/2,696,1038+c.extra)
    list(C.stories,671,1026,342,function(p,s)
        local n,can,count,need=Q.story(c.x,s)
        S.art(p,"qc_bg_02",338,171,674,326)
        S.art(p,"js_bg_02",338,35,660,44)
        word(p,s.nameCN,80,33,135,40,24,ink)
        rect(p,150,33,1,24,edge)
        word(p,s.definitionCN,354,33,388,39,19,ink)
        text(p,count.."/"..#s.members,580,33,68,42,20,green)
        S.art(p,"phb_btn_01",634,33,30,30)
        tap(p,"story_info_"..s.id,338,33,670,48,function()storyInfo(s)end)
        for j,id in ipairs(s.members) do
            collectible(p,C.items[id],338+(j-(#s.members+1)/2)*math.min(200,636/#s.members),122,139,"member_")
        end
        rect(p,338,264,630,1,edge)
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
local function rewards(p,result,extra)
    local rows=result.rows
    local one,hundred=#rows==1,#rows==100
    local h=hundred and 681+extra or 507
    if hundred then
        put(p,UI.Panel{pointerEvents="none",backgroundGradient={type="linear",direction="to-bottom",
            from={21,47,78,0},to={21,47,78,255}}},360,536,676,158)
        rect(p,360,700+extra/2,676,178+extra,"#152F4E",nil,12)
    end
    rect(p,360,108+h/2,676,h,{8,26,47,174},nil,14)
    local heading=word(p,"寻宝所得",360,145,580,47,29,white,"#153452")
    local bands={}
    local function reward(host,i,y)
        local row=rows[i]
        local v=C.items[row.id]
        local x=one and 331.5 or 67+132.4*((i-1)%5)
        local size=one and iconSize or 81
        if row.sand then
            D.icon(host,158,x,y,size)
            word(host,"灵宝灵砂",x,y+(one and 95 or 60),one and 340 or 126,40,one and 32 or 21,"#AAE1FF","#301913")
            word(host,"×"..row.sand,x,y+(one and 141 or 93),180,38,one and 27 or 19,white,"#301913")
            tap(host,"result_"..i,x,y+32,one and 252 or 129,172,function()
                if c.entry then entry.stop(c) else source(158,c.x.sand) end
            end)
            return
        end
        fx.backlight(host,x*1.5,y*1.5,size*1.5,v.grade-2,i)
        icon(host,v,x,y,size)
        local tone=({"#AAE1FF","#E4B7FF","#FFD570","#FF917E"})[v.grade]
        word(host,v.nameCN,x,y+(one and 95 or 60),one and 340 or 126,40,one and 32 or 21,tone,"#301913")
        word(host,row.pieces>0 and ("残片 ×"..row.pieces) or ("精华 ×"..row.essence),x,y+(one and 141 or 93),180,38,one and 27 or 19,white,"#301913")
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
        local grid=UI.VirtualList{id="relic_results",width=994.5,height=(540+extra)*1.5,itemHeight=270,data=data,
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
        put(p,grid,360,452+extra/2,663,540+extra)
        local sc=grid.scrollView_
        c.opt.setupScroll(sc)
    else
        for i=1,one and 1 or 3 do
            bands[i]=put(p,UI.Panel{pointerEvents="box-none"},360,365,663,368)
        end
        for i=1,#rows do reward(bands[columns[(i-1)%5+1]],i,one and 123 or 61+(i-1)//5*180) end
    end
    local summary="本次寻宝 "..#rows.." 次"
    if result.sand>0 then summary=summary.."    灵砂合计 +"..result.sand end
    word(p,(hundred and "上下滑动查看全部 100 件     " or "")..summary,360,hundred and 754+extra or 577,625,40,20,"#FFE3A3","#362017")
    return heading,bands
end
local function seekCost(p,need,y)
    if c.left>0 and need==1 then
        word(p,"剩余免费次数  "..c.left,360,y,600,56,26,green)
        return true
    end
    material(p,360,y,"hammer",157,c.hammers,need)
    return c.hammers>=need
end
local function seek()
    -- 图片贴近标题。安全区内新增的高度分给操作面板，只移动行中心，不缩放文字、控件和热区。
    local p=c.root
    local panelTop,panelH=641.5,533
    local function at(y) return y+(y-panelTop)*c.extra/panelH end
    local dividerY,checkY,buttonY=at(804),at(877),at(1085)
    local resultExtra=dividerY-804
    local x=c.x
    S.art(p,"qc_bg_02",360,panelTop+(panelH+c.extra)/2,676,panelH+c.extra)
    put(p,UI.Panel{backgroundImage="image/ui_bg/seek.jpg",backgroundFit="fill",pointerEvents="none",borderRadius=16},360,361.5,676,507)
    local heading,bands
    if c.result then heading,bands=rewards(p,c.result,resultExtra) end
    if not c.result or #c.result.rows~=100 then
        local n=x.total%P.guarantee
        word(p,"再寻宝 "..(P.guarantee-n).." 次，必得地品或天品残片 50 枚",360,at(700),620,48,25,ink)
        progress(p,360,at(755),550,20,n/P.guarantee)
    end
    for _,d in ipairs({-1,1}) do rect(p,360+d*156,dividerY,283,1.2,edge) end
    rect(p,360,dividerY,9,9,"#6398C1",nil,0):SetStyle{rotate=45}
    local batch=x.count
    local free=c.left>0 and batch==1
    for i,s in ipairs({"百连寻宝","十连寻宝","跳过动画"}) do
        local count=i==1 and 100 or 10
        local disabled=i~=3 and c.capacity<count and x.count~=count
        local active=i==3 and x.skip==1 or i~=3 and batch==count
        local center=91+(i-1)*209
        rect(p,center,checkY,31,31,active and "#DAF3ED" or "#E6F3FC","#7098BC",6)
        if active then
            put(p,require("ui_atlas_images").checkmark(),center,checkY,31,31)
        end
        text(p,s,center+73,checkY,110,44,22,disabled and "#73899D" or ink)
        tap(p,"check_"..i,center+47,checkY,162,65,function()
            if c.entry then entry.stop(c);return end
            if disabled then c.opt.notify("今日可寻宝次数不足");return end
            c.result=nil
            local skip=x.skip==1
            if i==3 then skip=not skip end
            commit({op="prefs",count=i==3 and x.count or active and 1 or count,skip=skip})
        end)
    end
    local enough=seekCost(p,batch,at(978))
    local title=batch==100 and "百连寻宝" or batch==10 and "十连寻宝" or "寻宝"
    if free then title="免费" end
    local bx=c.ads>0 and 209 or 360
    local btn=button(p,"draw",bx,buttonY,266,75,title,enough and batch<=c.capacity,function()
        if c.entry then entry.stop(c);return end
        if c.pendingAd then return end
        local _,available=Q.view(c.st,day())
        if available~=c.left then show(2);return end
        if batch>c.capacity then return c.opt.notify("今日剩余 "..c.capacity.." 次") end
        if not enough then return source(P.hammer,c.hammers,batch) end
        commit({op="draw",count=batch,free=free})
    end)
    if c.ads>0 then
        button(p,"video",511,buttonY,266,75,"看视频寻宝 ("..c.ads..")",true,function()
            local ctx=c
            if ctx.entry then entry.stop(ctx);return end
            if ctx.pendingAd or ctx.busy then return end
            local adDay=day()
            local finished=false
            ctx.pendingAd=true
            require("gameui").gameShowAd(function(ok)
                if finished or c~=ctx then return end
                finished=true
                ctx.pendingAd=false
                if not ok then return ctx.opt.notify("未完整观看视频") end
                if adDay~=day() then show(2);return ctx.opt.notify("日期已变化，请重新寻宝") end
                commit({op="draw",count=1,ad=true,videoCompleted=true,adDay=adDay,free=false})
            end,"relic_draw")
        end)
    end
    if heading and x.skip==0 then
        -- 动画期间用透明热区接住跳过操作，避免连点重复扣次数。
        local skip=tap(p,"skip",360,451+resultExtra/2,676,687+resultExtra,function()entry.stop(c)end)
        local hit=tap(p,"skip_button",bx,buttonY,266,75,function()entry.stop(c)end)
        entry.play(c,heading,bands,btn)
        local restore=c.entry.restore
        c.entry.restore=function()restore();skip:Destroy();hit:Destroy()end
    end
end
local function leave()
    local ctx=c
    entry.stop(ctx)
    c=nil
    ctx.layer:Destroy()
    if ctx.close then ctx.close() end
end
render=function()
    entry.stop(c)
    if c.root then c.root:Destroy() end
    c.st=Save.read(GD.main)
    c.x,c.left,c.hammers,c.ads,c.capacity=Q.view(c.st,day())
    c.flags=Q.dots(c.x,c.st)
    local h=1280+c.extra
    local p=put(c.content,UI.Panel{pointerEvents="box-none"},360,h/2,720,h)
    c.root=p
    require("hero_item_access_ui").bindShopReturn(p,function()show(c.tab)end)
    skin.titlePlate(p,"封神灵宝 · "..tabs[c.tab],167,48,310,34,51)
    rect(p,560,42,50,50,"#E1F6FF","#5989B8",39)
    F.glyph(p,c.tab==2 and 38 or 40,560,42,42)
    S.art(p,"phb_btn_01",659,42,48,48)
    word(p,c.tab==2 and "寻宝概率" or "属性详情",560,79,92,30,21,white,"#21476D")
    word(p,"说明",659,79,83,30,21,white,"#21476D")
    tap(p,"stats",560,51,92,93,c.tab==2 and rates or stats)
    tap(p,"help",659,51,83,93,help)
    if c.tab==1 then album() elseif c.tab==2 then seek() else stories() end
    local navY=h-46
    F.back(p,c.opt,"relic_back",leave,navY)
    local dots={c.flags.album,c.left>0 or c.ads>0 or c.capacity>0 and c.hammers>0,c.flags.story}
    for i,s in ipairs(tabs) do
        local x=F.tabX(i,#tabs)
        F.bottomTab(p,x,navY,s,c.tab==i)
        if dots[i] then dot(p,x+57,navY-24) end
        tap(p,"tab_"..i,x,navY,152,72,function()if i~=c.tab then show(i) end end)
    end
end
function M.closeForSource() if c then leave() end end
function M.open(opt,close,tab)
    if c or not Q.open(GD.main.heroResources) then return end
    c={tab=tab or 1,filter=1,offset={},opt=opt,close=close}
    local layer=F.mount(UI.Panel{id="relic_main",zIndex=9800,onClick=function()end},"js_bg_01")
    c.layer=layer
    opt.root:AddChild(layer)
    F.watchPage(layer,1280,function(content,h)
        if c.sc then c.offset[c.tab]=select(2,c.sc:GetScroll());c.sc=nil end
        c.content,c.extra=content,h-1280
        render()
    end)
end
return M
