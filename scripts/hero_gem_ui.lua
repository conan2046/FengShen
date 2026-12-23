-- 720 宽表现坐标。页面和候选选择不写档，确认操作才进入主线事务。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local skin=require("hero_realm_skin")
local GD=require("gamedata")
local Book=require("hero_gear_battle")
local G=require("hero_gems")
local art=require("hero_art")
local icons=require("equipment_icons")
local dot=require("hero_auto_fx").diamond
local put,word,rect=D.put,D.word,D.rect
local ink,red,light,jade="#4B2914","#983A1D","#FFF4D8","#225E52"
local M={}
local active,draw,choose,merge
local function state() return GD.main.heroResources end
local function text(p,t,x,y,w,h,n,col,edge,id)
    return put(p,D.label(t,n,col or ink,edge,id),x,y,w,h)
end
local function image(p,key,x,y,w,h)
    if not key:find("/",1,true) then key="image/hero_gems/"..key..".png" end
    return put(p,UI.Panel{backgroundImage=key,backgroundFit="contain",pointerEvents="none"},x,y,w,h or w)
end
local function hot(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="gem_"..id,onClick=fn},x,y,w,h)
end
local function scroll(c,p,id,x,y,w,h,content)
    local sc=put(p,UI.ScrollView{id="gem_"..id,scrollY=true,showScrollbar=false,scrollbarInteractive=false},x,y,w,h)
    c.opt.setupScroll(sc)
    local body=UI.Panel{width=w*1.5,height=math.max(content,h)*1.5,flexShrink=0,pointerEvents="box-none"}
    sc:AddChild(body)
    return body,sc
end
local function button(c,p,id,x,y,title,fn,combine)
    local b=hot(p,id,x,y,254,72,function() if fn then fn() end end)
    image(b,"action",127,37,254,72)
    if combine then image(b,"synthesis",55,36,54,52) end
    text(b,title,combine and 153 or 127,36,166,46,26,light)
    if c.opt.bindPressFeedback then c.opt.bindPressFeedback(b) end
    return b
end
local function dismiss(c)
    if c.modal then c.modal:Destroy();c.modal=nil end
end
local function modal(c,title,h)
    dismiss(c)
    local function close() dismiss(c) end
    local shade=hot(c.root,"shade",360,c.h/2,720,c.h,close)
    c.modal=shade
    shade:SetStyle{backgroundColor={26,17,11,163},zIndex=10}
    local p=D.card(shade,360,c.h/2,640,h,c.opt,"gem_modal")
    skin.heading(p,title,"gem_close",close,c.opt.bindPressFeedback)
    return p
end
local function overview(c,help)
    local p=modal(c,help and "宝石说明" or "宝石总属性",660)
    if help then
        local lines={"每个装备部位有 3 个孔，随角色等级开放。","每种宝石仅适用于对应部位，可重复镶嵌。",
            "更换装备保留宝石，替换和卸下无损返还。","只有已镶嵌的宝石提供常驻属性。",
            "3 颗同部位、同等级的宝石可合成高一级。","快速合成连续升级背包中的宝石，最高 20 级。",
            "已镶嵌的宝石不参加合成。","参与器灵秘境可获得宝石。"}
        for i,v in ipairs(lines) do word(p,v,320,66+i*64,540,50,22,ink,nil,"left") end
    else
        local totals=G.totals(state())
        for i,s in ipairs(G.attrs) do
            local y=66+64*i
            word(p,s.label,172,y,186,48,23,ink,nil,"left")
            word(p,"+"..G.format(s,totals[s.attr] or 0),415,y,276,48,24,jade,nil,"right")
            if i<#G.attrs then rect(p,320,y+32,486,1,"#DFBF94") end
        end
    end
end
local function commit(c,req)
    if active~=c or c.busy or not c.modal then return end
    req.action="gem"
    c.busy=true
    local ok,res=Book.change(req)
    c.busy=false
    if not ok then c.opt.notify(res);return end
    dismiss(c)
    c.opt.changed("gem")
    if c.opt.gemChanged then c.opt.gemChanged() end
    draw(c)
    if req.op=="merge" then
        require("hero_reward_ui").enqueue(c.opt.root,true,res,false,"宝石合成成功")
    elseif req.op=="remove" then
        choose(c,req.pos)
    else
        c.opt.notify(req.previous>0 and "替换成功" or "镶嵌成功","success")
    end
end
local function badge(p,id,x,y,sz)
    image(p,icons.Gem(id),x,y,sz)
    text(p,(id%1000).."级",x,y+sz*.41,sz+12,26,sz>72 and 20 or 16,light,"#422310")
end
choose=function(c,pos)
    local st,s=state(),c.selected
    if not G.unlocked(st,s,pos) then c.opt.notify("角色达到"..s.holes[pos].."级后开启");return end
    local old=G.current(st,s,pos)
    local bag=G.bag(st,s)
    local p=modal(c,s.part.."镶嵌",804)
    local owner=c.modal
    local function submit(id)
        if c.modal==owner then
            commit(c,{op=id and "equip" or "remove",slot=s.slot,pos=pos,previous=old,id=id})
        end
    end
    image(p,old>0 and "slot_filled" or "slot_empty",104,128,86)
    if old>0 then
        badge(p,old,104,122,65)
        word(p,(old%1000).."级"..s.part.."宝石",291,107,251,42,24,ink,nil,"left")
        word(p,G.effect(old),291,148,251,39,22,jade,nil,"left")
        local remove=hot(p,"remove",506,128,142,65,function() submit(nil) end)
        F.plate(remove,71,32,138,60,"#FFE2B1","#AA6138")
        text(remove,"卸下",71,32,123,43,23)
    else
        text(p,"未镶嵌宝石",262,128,222,54,26)
    end
    rect(p,320,428,548,466,"#F1E3CE","#D6B88D",13)
    local list=scroll(c,p,"candidates",320,428,538,456,#bag*114)
    local selected,choices,prompt=nil,{}
    local ready=button(c,p,"install",320,725,"镶嵌",function() if selected and selected~=old then submit(selected) end end)
    ready:SetStyle{opacity=.42}
    local arrow=dot(ready,245,9,"gem_install_dot")
    arrow:SetVisible(false)
    if #bag==0 then
        word(list,"暂无"..s.part.."宝石",269,208,480,42,24,ink)
        word(list,"参与器灵秘境可获得宝石",269,257,480,42,20,red)
    end
    for i,item in ipairs(bag) do
        local id=item.id
        local row=hot(list,"candidate_"..id,269,57+(i-1)*114,528,105,function()
            if c.modal~=owner then return end
            if selected then choices[selected]:SetVisible(false) end
            selected=id
            choices[id]:SetVisible(true)
            if prompt then prompt:SetVisible(false) end
            arrow:SetVisible(id>old)
            ready:SetStyle{opacity=id==old and .42 or 1}
        end)
        choices[id]=rect(row,264,52,524,102,"#FFEDBF","#C37F32",10)
        choices[id]:SetVisible(false)
        if i==1 and id>old then prompt=dot(row,17,16,"gem_best") end
        badge(row,id,66,48,68)
        word(row,item.level.."级"..s.part.."宝石",262,34,270,40,23,ink,nil,"left")
        word(row,G.effect(id),262,74,270,40,22,jade,nil,"left")
        word(row,"拥有 "..item.count,451,53,132,43,20,ink)
        if i<#bag then rect(row,264,109,493,1,"#D2BA92") end
    end
end

merge=function(c)
    local st=state()
    local bag,plan=G.bag(st),G.plan(st)
    local p=modal(c,"宝石合成",900)
    local owner=c.modal
    rect(p,320,403,576,658,"#EFE3D1","#D6BE9D",14)
    local list=scroll(c,p,"bag",320,403,555,648,math.ceil(#bag/5)*108)
    for i,item in ipairs(bag) do
        local id=item.id
        local ok=item.level<20 and item.count>=G.cfg.cost
        local b=hot(list,"bag_"..id,55.5+(i-1)%5*111,54+(i-1)//5*108,104,102,function(cell)
            if c.modal==owner then require("hero_item_access_ui").detail(c.opt.root,id,cell) end
        end)
        image(b,ok and "bag_ready" or "bag_normal",52,51,102,100)
        image(b,icons.Gem(id),46,49,65)
        text(b,item.level.."级",79,19,46,24,16,ink,light)
        text(b,item.spec.part,29,85,47,23,15,ink,light)
        word(b,tostring(item.count),79,84,48,29,19,ok and red or ink,light)
        if ok then dot(b,17,17,"gem_can_"..id) end
    end
    if #bag==0 then word(list,"暂无未镶嵌的宝石",277,324,496,49,23,ink) end
    word(p,"3 颗同部位、同等级的宝石可合成 1 颗高一级宝石",320,757,561,36,21,ink)
    if plan.times>0 then word(p,"消耗背包宝石 "..plan.spent.." 颗，连续合成 "..plan.times.." 次",320,790,548,31,18,red) end
    local action=button(c,p,"merge",320,840,"快速合成",function()
        if c.modal==owner and plan.times>0 then commit(c,{op="merge"}) end
    end,true)
    if plan.times==0 then action:SetStyle{opacity=.42} end
end
local function equipment(s)
    local item=state().gear.worn[s.slot]
    return art.icon(s.slot,item and tonumber(item.configId))
end
local function socketCaption(p,x,value,color)
    local size,face=20,Theme.FontFace(nil,"bold")
    while size>10 and UI.MeasureTextWidth(value,Theme.FontSize(size),face)>196*1.5-3 do
        size=size-.5
    end
    text(p,value,x,405,196,42,size,color)
end
local function refreshStage(c)
    if c.stage then c.stage:Destroy() end
    local p=put(c.page,UI.Panel{id="gem_stage",pointerEvents="box-none"},360,284,720,468)
    c.stage=p
    local st,s=state(),c.selected
    image(p,"stage",360,115,456,228)
    image(p,equipment(s),360,109,156,157)
    image(p,"nameplate",360,216,320,46)
    text(p,s.part,360,216,122,41,23,light)
    local hint=G.suggest(st,s)
    for i=1,3 do
        local opened,id=G.unlocked(st,s,i),G.current(st,s,i)
        local x=158+202*(i-1)
        local b=hot(p,"socket_"..i,x,317,174,150,function()choose(c,i)end)
        image(b,not opened and "socket_locked" or id>0 and "socket_filled" or "socket_empty",87,75,160,138)
        if id>0 then
            badge(b,id,87,70,85)
            socketCaption(p,x,G.effect(id),"#71331B")
        elseif opened then
            text(b,"＋",87,73,74,78,46,"#965F31")
            socketCaption(p,x,"待镶嵌",ink)
        else
            F.glyph(b,35,87,75,54)
            if i==1 or G.unlocked(st,s,i-1) then socketCaption(p,x,s.holes[i].."级解锁","#715A47") end
        end
        if hint==i then dot(b,136,32,"gem_slot_dot") end
    end
    for spec,highlight in pairs(c.highlights) do highlight:SetVisible(spec==s) end
end
local function row(c,list,st,s,i)
    local y=52+(i-1)*104
    local r=hot(list,"row_"..s.slot,330,y,654,104,function()
        if c.selected~=s and not c.modal then c.selected=s;refreshStage(c) end
    end)
    if i>1 then rect(r,327,0,598,1,"#D8BC98") end
    local hl=rect(r,327,52,642,99,"#FFEDBF","#AD6026",10)
    rect(hl,320,49,632,89,nil,"#DBA248",7)
    c.highlights[s]=hl
    image(r,equipment(s),67,52,66)
    text(r,s.part,150,52,97,44,23)
    rect(r,212,52,1,47,"#D6B582")
    local hint=G.suggest(st,s)
    for pos=1,3 do
        local x=293+135*(pos-1)
        local id=G.current(st,s,pos)
        local opened=G.unlocked(st,s,pos)
        image(r,not opened and "slot_locked" or id>0 and "slot_filled" or "slot_empty",x,52,68)
        if id>0 then badge(r,id,x,49,51)
        elseif opened then text(r,"＋",x,51,61,59,32,"#996738")
        else
            F.glyph(r,35,x,57,29)
            if pos==1 or G.unlocked(st,s,pos-1) then text(r,s.holes[pos].."",x,36,61,25,15,light,ink) end
        end
    end
    if hint then dot(r,628,19,"gem_dot_"..s.slot) end
end

draw=function(c)
    local old,offset=c.page,0
    if c.scroll then local _,y=c.scroll:GetScroll();offset=y end
    local st=state()
    local h=c.h-c.top-c.bottom
    local p=put(c.root,UI.Panel{pointerEvents="box-none"},360,c.top+h/2,720,h)
    c.page,c.stage,c.highlights=p,nil,{}
    text(p,"宝石",73,48,110,57,37)
    F.plate(p,135,48,19,32,"#AF3622","#AF3622")
    text(p,"封",135,41,17,15,11,light)
    text(p,"神",135,54,17,15,11,light)
    for i,label in ipairs({"总属性","说明"}) do
        local b=hot(p,"info_"..i,62,139+(i-1)*95,95,90,function() overview(c,i==2) end)
        rect(b,48,34,52,52,"#FFF1D6","#805539",40)
        if i==1 then image(b,"stats",48,34,40) else F.glyph(b,39,48,34,44) end
        text(b,label,48,72,91,30,17)
    end
    local height=h-656
    rect(p,360,522+(height+24)/2,672,height+24,"#FFF7E9","#A7815A",17)
    local list,sc=scroll(c,p,"slots",360,534+height/2,660,height,#G.slots*104)
    c.scroll=sc
    for i,s in ipairs(G.slots) do row(c,list,st,s,i) end
    if offset>0 then
        local update=sc.Update
        function sc:Update(dt)
            if update then update(self,dt) end
            if self:GetAbsoluteLayout().h>0 then self:SetScroll(0,offset);self.Update=update end
        end
    end
    refreshStage(c)
    F.back(p,c.opt,"gem_back",function()
        if c.modal then return end
        active=nil
        c.root:Destroy()
        c.close()
    end,h-46)
    local b=button(c,p,"synthesis",360,h-47,"宝石合成",function()merge(c)end,true)
    if G.plan(st).times>0 then dot(b,244,10,"gem_merge_dot") end
    if old then old:Destroy() end
end
function M.open(opt,close)
    if active then return end
    if not G.open(state()) then opt.notify((G.hint(state())));return end
    D.prepare()
    local height=opt.sh/1.5
    local extra=math.max(0,height-1280)
    local bottom=math.min(extra,(opt.bottomInset or 0)/1.5)
    local top=math.min(extra-bottom,(opt.topInset or 0)/1.5)
    local root=put(opt.root,UI.Panel{id="hero_gems",zIndex=420,backgroundColor="#FAEFDF",onClick=function()end},
        opt.sw/3,height/2,720,height)
    F.mount(root)
    local first=G.bySlot[opt.gemSlot] or G.slots[1]
    if not opt.gemSlot and tonumber(state().gear.gemTask)==0 then first=G.bySlot.gloves end
    local c={opt=opt,root=root,h=height,top=top,bottom=bottom,close=close,selected=first}
    active=c
    local destroy=root.Destroy
    function root:Destroy()
        if active==c then active=nil end
        return destroy(self)
    end
    draw(c)
end
return M
