-- 铭印全屏页。复用秘境的存档事务和受保护的点击入口，选择草稿仅保留在当前窗口。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local Skin=require("hero_realm_skin")
local S=require("hero_scroll_skin")
local progress=require("hero_progress_bar")
local Art=require("hero_art")
local A=require("hero_attributes")
local Marks=require("hero_rift_marks")
local cfg=require("hero_rift_config")
local data=require("hero_marks_config")
local R=require("hero_resources")
local put=D.put
local M={}
local ink,jade,brown,white="#234867","#107466","#345D83","#FFFFFF"
local positions={[0]="核心","控制","强化","精通","掌控"}
local elements={[0]="火","冰","雷","光","暗"}
local markArt=require("hero_marks_art")
local function text(p,s,x,y,w,n,col,align)
    return D.word(p,tostring(s),x,y,w,n*1.52,n*1.26,col or ink,nil,align)
end
local function head(p,s,x,y,w)
    S.art(p,"df_ys_16",x,y,math.min(w,math.max(240,utf8.len(s)*25+80)),39)
    D.word(p,s,x,y,w-8,34,25,white,"#254E7B")
end
local function image(p,key,x,y,w,h,slice)
    return put(p,UI.Panel{backgroundImage="image/hero_marks/"..key..".png",pointerEvents="none",
        backgroundFit=slice and "sliced" or "contain",backgroundSlice=slice},x,y,w,h or w)
end
local dot=require("hero_auto_fx").diamond
local function tool(p,x,name,index)
    if index then
        D.rect(p,x,41,50,50,"#E1F6FF","#5989B8",39)
        F.glyph(p,index,x,41,42)
    else
        S.art(p,"phb_btn_01",x,41,48,48)
    end
    D.word(p,name,x,78,84,30,21,white,"#21476D")
end
local function icon(p,id,x,y,size)
    return put(p,markArt(id,size*1.5),x,y,size,size)
end
local function badge(p,m,x,y,w)
    local f=Art.frame("helmet",cfg.marks[m.id].quality+2)
    f.pointerEvents="none"
    put(p,UI.Panel(f),x,y,w,w)
    icon(p,m.id,x,y,w-14)
    if m.locked then F.glyph(p,35,x-w/2+15,y-w/2+15,29) end
    D.word(p,m.level.."级",x,y+w/2-14,w-9,25,20,white,"#281A13","right")
end
local function attr(a)
    local def=A.definition(a.type)
    local v=a.scale~=0 and a.scale or a.up
    return def.nameCN, (a.scale~=0 or def.viewType==1) and string.format("%g%%",v/100) or tostring(v)
end
local function entry(v)
    local name,value=attr(Marks.entry(v,cfg.entries[v.id].values[1]))
    return name.."  +"..value
end
local function paragraph(p,s,x,y,w,n)
    local row,chars="",0
    local max=math.floor(w/(n*1.06))
    for _,c in utf8.codes(s) do
        local add=c<128 and .62 or 1
        if chars+add>max and not ("，。！？、；）】"):find(utf8.char(c),1,true) then
            text(p,row,x,y,w,n,ink,"left");row,chars="",0;y=y+n*1.42
        end
        row=row..utf8.char(c);chars=chars+add
    end
    text(p,row,x,y,w,n,ink,"left")
    return y+n*1.42
end
-- 五孔与原画的阵心对齐，保留原来四条槽位连线。
local function chart(p,y)
    Skin.ornament(p,360,y,440,300,function(path)
        for _,x in ipairs({-183,183}) do for _,dy in ipairs({-115,118}) do
            path({220,150,220+x,150+dy},nil,0x5487BA,5)
            path({220,150,220+x,150+dy},nil,0xBCEDFF,2.5)
            local u,v=220+x*.57,150+dy*.57
            path({u-7,v,u,v+7,u+7,v,u,v-7},0xECFCFF,0x6398CE,2)
        end end
    end)
end
local function meter(p,x,y,w,count,need)
    progress(p,x,y,w,32,count/need)
    D.progressText(text(p,count.." / "..need,x,y,w-10,18,white))
end
function M.open(c,p,u)
    local s,r,st,opt,H=c.markUI,c.v.r,c.st,c.opt,c.markHeight
    s.page=s.page or "bag"
    s.filter=s.filter or {}
    u.c,u.s,u.r,u.st,u.opt,u.H,u.p=c,s,r,st,opt,H,p
    u.text,u.head,u.image,u.badge,u.icon,u.dot=text,head,image,badge,icon,dot
    u.positions,u.elements,u.entry,u.attr,u.paragraph,u.meter=positions,elements,entry,attr,paragraph,meter
    u.art,u.tool,u.progress=S.art,tool,progress
    u.ink,u.jade,u.brown,u.white=ink,jade,brown,white
    u.chart=function(y) chart(p,y) end
    function u.balance(id) return R.balance(st,id) end
    function u.go(key,value)
        return function() s[key]=value;u.refresh() end
    end
    function u.btn(parent,id,name,x,y,w,active,fn,h)
        h=h or 47
        local face=put(parent,UI.Panel{pointerEvents="none"},x,y,w,h)
        local secondary=id=="batch" or not active
        local label=text(face,name,w/2,h/2-1,w-10,21,ink)
        S.paint(face,secondary,false,label)
        u.tap(parent,"mark_"..id,x,y,w,h,fn,face)
    end
    function u.reward(parent,id,n,x,y,size)
        return D.reward(opt.root,parent,{itemId=id,count=n},x,y,size)
    end
    function u.modal(title,w,h,close,closeId)
        local function leave() if u.valid() then close() end end
        local mask=put(c.root,UI.Panel{onClick=leave,backgroundColor={8,26,51,164}},c.width/2,c.height/2,c.width,c.height)
        if closeId=="rift_mark_preview_close" then
            -- 部位加上最长六字铭印名称时，标题板留出左右两个按钮宽度。
            local preview=S.card(mask,c.width/2,c.centerY,w,h,nil,"hz_bg_01")
            S.art(preview,"df_ys_16",w/2,34,w-100,54)
            D.word(preview,title,w/2,34,w-152,52,36,white,"#204E85")
            S.closeButton(preview,closeId,leave,opt.bindPressFeedback,58,11,10,"hz_btn_03",24)
            return preview
        end
        local box=put(mask,UI.Panel{onClick=function()end},c.width/2,c.centerY,w,h)
        S.frame(box,title,closeId or "rift_close",leave,nil,opt.bindPressFeedback)
        return box
    end
    function u.summary(title,list,energy)
        local totals,order={},{}
        for _,a in ipairs(list) do
            local key=a.type.."/"..(a.arg or 0).."/"..(a.scale~=0 and 1 or 0)
            if not totals[key] then
                totals[key]={type=a.type,scale=0,up=0}
                order[#order+1]=totals[key]
            end
            local t=totals[key];t.scale=t.scale+a.scale;t.up=t.up+a.up
        end
        local rows={}
        for i,a in ipairs(order) do
            local name,val=attr(a)
            rows[i]={name,"+"..val}
        end
        local group=energy and "秘境灵韵   "..energy or "专精等级   "..((r.masterySteps or 0)//5)
        require("hero_detail_ui").attributes(opt,{{title=group,rows=rows}},function(h)
            return u.modal(title,606,h,u.go("popup"))
        end,{titleBackground=function(box,x,y) S.art(box,"df_ys_16",x,y,280,42) end,
             titleColor=white,divider="#A4C4DC"})
    end
    function u.help(lines)
        local box=u.modal("铭印说明",610,math.min(930,#lines*92+130),u.go("popup"))
        local h=math.min(930,#lines*92+130)-130
        local body=u.scroll(box,305,h/2+92,520,h,math.max(h,#lines*93))
        local y=21
        for _,line in ipairs(lines) do
            if #line<20 then head(body,line,260,y,506);y=y+52
            else y=paragraph(body,line,260,y,500,20)+15 end
        end
        body:SetStyle{height=math.max(h,y)*1.5}
    end
    if s.page=="rebuild" then
        p:SetStyle{backgroundImage="image/ui_bg/juling.jpg",backgroundFit="cover"}
    else
        local tree=s.page=="mastery"
        p:SetStyle{backgroundColor="#DFF0ED"}
        put(p,UI.Panel{backgroundImage=tree and "image/ui_bg/bg_pets.jpg" or "image/ui_bg/bg_wings.jpg",
            backgroundFit="contain",pointerEvents="none"},360,tree and 384 or 325,720,768)
    end
    Skin.titlePlate(p,"铭印",82,48,142,34,51)
    tool(p,659,"说明")
    u.tap(p,"mark_help",659,47,86,90,u.go("popup","help"))
    local function back()
        if s.pick or s.batch then s.pick,s.batch=nil,nil;u.refresh() else u.back() end
    end
    F.back(p,opt,"rift_mark_back",back,H-46)
    local ready=Marks.masteryOpen(st)
    local canUpgrade=u.balance(data.rule[1].exp)>=select(2,Marks.masteryPlan(r,0))
    for i=1,5 do
        local nextBuff=Marks.buff(r,i,true)
        if nextBuff and nextBuff.limit<=(r.masterySteps or 0)//5 then canUpgrade=true end
    end
    for i,key in ipairs({"mastery","rebuild","bag"}) do
        local x=F.tabX(i,3)
        F.bottomTab(p,x,H-46,({"专精","重构","铭印"})[i],s.page==key,false)
        if i==1 and ready and canUpgrade then dot(p,x+64,H-69) end
        u.tap(p,"mark_"..key,x,H-46,152,68,function()
            s.page,s.pick,s.batch,s.popup,s.uid,s.preview,s.draft=key,nil,nil,nil,nil,nil,nil
            u.refresh()
        end)
    end
    if s.page=="bag" then require("hero_marks_bag").main(u)
    else require("hero_marks_pages")[s.page](u) end
    if s.page=="bag" or s.pick then require("hero_marks_bag").draw(u) end
end
return M
