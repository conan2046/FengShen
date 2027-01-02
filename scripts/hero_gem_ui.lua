-- 720 宽表现坐标。页面和候选选择不写档，确认操作才进入主线事务。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local skin=require("hero_scroll_skin")
local GD=require("gamedata")
local Book=require("hero_gear_battle")
local G=require("hero_gems")
local art=require("hero_art")
local dot=require("hero_auto_fx").diamond
local put,word,rect=D.put,D.word,D.rect
local ink,red,light,jade="#254A6A","#B94430","#FFFFFF","#137468"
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
-- 大小孔位共用相同的锁定、空孔、已镶嵌三态。
local function socket(p,x,y,size,opened,filled)
    if filled then
        image(p,"kfkh_ys_04",x,y,math.floor(size*1.28+.5))
    else
        local frame=image(p,"common_title_2",x,y,size)
        if not opened then frame:SetStyle{imageTint={163,177,191,255}} end
    end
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
    skin.paint(b,false)
    if combine then image(b,"synthesis",55,36,54,52) end
    text(b,title,combine and 153 or 127,34,166,46,26,"#9C5920")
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
    shade:SetStyle{backgroundColor={8,26,51,164},zIndex=10}
    return skin.titledCard(shade,360,c.h/2,640,h,"gem_modal",title,"gem_close",close,68)
end
local function overview(c,help)
    if help then
        require("hero_help_ui").show(c.opt,640,function(h)return modal(c,"宝石说明",h)end,{
            {"镶嵌与替换","每个装备部位有 3 个孔，随角色等级开放。","每种宝石仅适用于对应部位，可重复镶嵌。",
                "更换装备保留宝石，替换和卸下无损返还。","只有已镶嵌的宝石提供常驻属性。"},
            {"获取与合成","参与器灵秘境可获得宝石。","3 颗同部位、同等级的宝石可合成高一级。",
                "快速合成连续升级背包中的宝石，最高 20 级。","已镶嵌的宝石不参加合成。"}
        })
    else
        local totals,rows=G.totals(state()),{}
        for i,s in ipairs(G.attrs) do rows[i]={s.label,"+"..G.format(s,totals[s.attr] or 0)} end
        require("hero_detail_ui").attributes(c.opt,{{title="已镶嵌宝石加成",rows=rows}},
            function(h)return modal(c,"宝石总属性",h)end,
            {titleBackground=function(p,x,y) skin.art(p,"df_ys_16",x,y,294,42) end,
             titleColor=light,divider="#A4C4DC"})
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
    D.icon(p,id,x,y,sz)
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
    socket(p,104,128,86,true,old>0)
    if old>0 then
        badge(p,old,104,122,65)
        require("hero_item_access_ui").hit(p,old,104,122,75,75)
        word(p,(old%1000).."级"..s.part.."宝石",291,107,251,42,24,ink,nil,"left")
        word(p,G.effect(old),291,148,251,39,22,jade,nil,"left")
        local remove=hot(p,"remove",506,128,142,65,function() submit(nil) end)
        skin.paint(remove,true)
        text(remove,"卸下",71,31,123,43,23,"#FFFFFF","#365F88")
    else
        text(p,"未镶嵌宝石",262,128,222,54,26)
    end
    skin.art(p,"qc_bg_02",320,428,558,474)
    local list=scroll(c,p,"candidates",320,428,538,456,#bag*114)
    local selected,choices,prompt=nil,{}
    local function source()
        require("hero_item_access_ui").show(require("equipment_icons").GemId(s.slot,1),1)
    end
    local ready=button(c,p,"install",320,725,"镶嵌",function()
        if #bag==0 then source() elseif selected and selected~=old then submit(selected) end
    end)
    ready:SetStyle{opacity=.42}
    local arrow=dot(ready,245,9,"gem_install_dot")
    arrow:SetVisible(false)
    if #bag==0 then
        word(list,"暂无"..s.part.."宝石",269,208,480,42,24,ink)
        hot(list,"empty_source",269,208,460,42,source)
        D.link(list,"gem_go_rift","前往器灵秘境获取宝石",269,257,460,52,22,function()
            if c.modal==owner then require("hero_item_access_ui").go("rift") end
        end)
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
        choices[id]=skin.art(row,"bb_bg_01",264,52,524,102)
        choices[id]:SetStyle{imageTint={255,230,161,255}}
        choices[id]:SetVisible(false)
        if i==1 and id>old then prompt=dot(row,17,16,"gem_best") end
        badge(row,id,66,48,68)
        require("hero_item_access_ui").hit(row,id,66,48,76,76)
        word(row,item.level.."级"..s.part.."宝石",262,34,270,40,23,ink,nil,"left")
        word(row,G.effect(id),262,74,270,40,22,jade,nil,"left")
        word(row,"拥有 "..item.count,451,53,132,43,20,ink)
        if i<#bag then rect(row,264,109,493,1,"#99C4E3") end
    end
end

merge=function(c)
    local st=state()
    local bag,plan=G.bag(st),G.plan(st)
    local p=modal(c,"宝石合成",900)
    local owner=c.modal
    skin.art(p,"qc_bg_02",320,405,580,654)
    local list=scroll(c,p,"bag",320,403,555,648,math.ceil(#bag/5)*108)
    for i,item in ipairs(bag) do
        local id=item.id
        local ok=item.level<20 and item.count>=G.cfg.cost
        local b=hot(list,"bag_"..id,55.5+(i-1)%5*111,54+(i-1)//5*108,104,102,function(cell)
            if c.modal==owner then require("hero_item_access_ui").show(id,item.level<20 and G.cfg.cost or nil) end
        end)
        local tile=skin.art(b,"bb_bg_01",52,51,102,100)
        if ok then tile:SetStyle{imageTint={255,230,161,255}} end
        D.icon(b,id,46,49,65)
        text(b,item.level.."级",76,18,51,25,21,ink,light)
        word(b,item.spec.part,29,85,49,25,21,ink,light)
        word(b,tostring(item.count),79,84,48,29,19,ok and red or ink,light)
        if ok then dot(b,17,17,"gem_can_"..id) end
    end
    if #bag==0 then
        D.emptyLink(list,"gem_merge_rift","暂无未镶嵌宝石，可前往器灵秘境获取，",277,324,536,function()
            if active~=c or c.modal~=owner then return end
            local opt,close,slot=c.opt,c.close,c.selected.slot
            require("hero_item_access_ui").visitBagSource("rift",function()
                c.root:Destroy()
            end,function()
                M.open(opt,close,slot)
            end)
        end)
    end
    word(p,"3 颗同部位、同等级的宝石可合成 1 颗高一级宝石",320,757,561,36,21,ink)
    if plan.times>0 then word(p,"消耗背包宝石 "..plan.spent.." 颗，连续合成 "..plan.times.." 次",320,790,548,31,18,red) end
    local action=button(c,p,"merge",320,840,"快速合成",function()
        if c.modal~=owner then return end
        if plan.times>0 then return commit(c,{op="merge"}) end
        for _,r in ipairs(bag) do
            if r.level<20 then return require("hero_item_access_ui").show(r.id,G.cfg.cost) end
        end
        if #bag>0 then return c.opt.notify("背包中的宝石已满级") end
        require("hero_item_access_ui").show(require("equipment_icons").GemId(c.selected.slot,1),G.cfg.cost)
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
    text(p,value,x,405,196,42,size,color,"#214C73")
end
local function refreshStage(c)
    if c.stage then c.stage:Destroy() end
    local p=put(c.page,UI.Panel{id="gem_stage",pointerEvents="box-none"},360,284,720,468)
    c.stage=p
    local st,s=state(),c.selected
    image(p,"dj_ys_04",360,115,452,220)
    image(p,equipment(s),360,109,156,157)
    skin.art(p,"df_ys_16",360,216,300,46)
    text(p,s.part,360,216,122,41,23,light,"#214C73")
    local best=G.bestLevel(st,s)
    for i=1,3 do
        local opened,id=G.unlocked(st,s,i),G.current(st,s,i)
        local x=158+202*(i-1)
        local b=hot(p,"socket_"..i,x,317,174,150,function()choose(c,i)end)
        socket(b,87,75,128,opened,id>0)
        if id>0 then
            badge(b,id,87,70,85)
            socketCaption(p,x,G.effect(id),"#FFF0AE")
        elseif opened then
            D.symbol(b,"slotPlus",87,75,48)
            socketCaption(p,x,"待镶嵌",light)
        else
            F.glyph(b,35,87,75,54)
            if i==1 or G.unlocked(st,s,i-1) then socketCaption(p,x,s.holes[i].."级解锁","#E6F5FF") end
        end
        if opened and best>id%1000 then dot(b,136,32,"gem_slot_dot_"..i) end
    end
    for spec,highlight in pairs(c.highlights) do highlight:SetVisible(spec==s) end
end
local function row(c,list,st,s,i)
    local y=52+(i-1)*104
    local function selectPart(pos)
        if active~=c or c.modal or c.busy then return end
        if c.selected~=s then c.selected=s;refreshStage(c) end
        if pos then choose(c,pos) end
    end
    local r=hot(list,"row_"..s.slot,330,y,654,104,function() selectPart() end)
    if i>1 then rect(r,327,0,598,1,"#99C4E3") end
    local hl=skin.art(r,"bb_bg_01",327,52,642,99)
    hl:SetStyle{imageTint={255,230,161,255}}
    c.highlights[s]=hl
    image(r,equipment(s),67,52,66)
    text(r,s.part,150,52,97,44,23)
    rect(r,212,52,1,47,"#99C4E3")
    local best=G.bestLevel(st,s)
    for pos=1,3 do
        local x=293+135*(pos-1)
        local id=G.current(st,s,pos)
        local opened=G.unlocked(st,s,pos)
        socket(r,x,52,68,opened,id>0)
        if opened then
            if id>0 then badge(r,id,x,49,51)
            else D.symbol(r,"slotPlus",x,52,36) end
            local key=id>0 and "filled_" or "plus_"
            local b=hot(r,key..s.slot.."_"..pos,x,52,88,88,function() selectPart(pos) end)
            if best>id%1000 then dot(b,70,21,"gem_dot_"..s.slot.."_"..pos) end
        else
            F.glyph(r,35,x,57,29)
            if pos==1 or G.unlocked(st,s,pos-1) then text(r,s.holes[pos].."",x,36,61,25,15,light,ink) end
        end
    end
end

draw=function(c)
    local old,offset=c.page,0
    if c.scroll then local _,y=c.scroll:GetScroll();offset=y end
    local st=state()
    local h=c.h-c.top-c.bottom
    local p=put(c.root,UI.Panel{pointerEvents="box-none"},360,c.top+h/2,720,h)
    c.page,c.stage,c.highlights=p,nil,{}
    F.title(p,"gem")
    for i,label in ipairs({"总属性","说明"}) do
        local b=hot(p,"info_"..i,62,139+(i-1)*95,95,90,function() overview(c,i==2) end)
        if i==1 then
            image(b,"kfkh_ys_04",48,34,72)
            image(b,"stats",48,34,36)
        else
            skin.art(b,"phb_btn_01",48,34,49,49)
        end
        text(b,label,48,72,91,30,18,light,"#214C73")
    end
    local height=h-656
    skin.art(p,"qc_bg_02",360,522+(height+24)/2,680,height+24)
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
function M.closeForSource()
    local c=active
    if c then c.root:Destroy();c.close() end
end
function M.open(opt,close,mergeSlot)
    if active then return end
    if not G.open(state()) then opt.notify((G.hint(state())));return end
    local height=opt.sh/1.5
    local extra=math.max(0,height-1280)
    local bottom=math.min(extra,(opt.bottomInset or 0)/1.5)
    local top=math.min(extra-bottom,(opt.topInset or 0)/1.5)
    local root=put(opt.root,UI.Panel{id="hero_gems",zIndex=420,backgroundColor="#E2F3FF",onClick=function()end},
        opt.sw/3,height/2,720,height)
    F.mount(root,"js_bg_01")
    local slot=mergeSlot or opt.gemSlot
    local first=G.bySlot[slot] or G.slots[1]
    if not slot and tonumber(state().gear.gemTask)==0 then first=G.bySlot.gloves end
    local c={opt=opt,root=root,h=height,top=top,bottom=bottom,close=close,selected=first}
    active=c
    local destroy=root.Destroy
    function root:Destroy()
        if active==c then active=nil end
        return destroy(self)
    end
    draw(c)
    if mergeSlot or slot=="merge" then merge(c) end
end
return M
