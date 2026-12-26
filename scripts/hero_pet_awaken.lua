local UI=require("urhox-libs/UI")
local G=require("hero_pet_growth")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local Skin=require("hero_scroll_skin")
local part=require("hero_pet_detail").parts
local txt,plate,put,glyph=F.text,F.plate,D.put,F.glyph
local area,im,button=part.area,part.im,part.button
local ink,brown,jade,paper,red="#402E23","#805537","#235A50","#FFF8E6","#A83C24"
local function value(v) return ("+%g%%"):format((v or 0)/100) end
local function section(p,y,s)
    im(p,"atlas:hero_pets:qc_ys_18_1",310,y,205,44)
    txt(p,s,310,y,166,39,24,paper):SetStyle{textStroke={width=2,color="#325C81"}}
end
local function label(p,s,x,y,w,h,size,color)
    return put(p,UI.Label{text=s,fontSize=size,fontWeight="bold",fontColor=color or ink,
        textAlign="left",verticalAlign="middle",lineHeight=1.15,whiteSpace="normal",pointerEvents="none"},x+w/2,y,w,h)
end
local function panel(c,title,id,h,back)
    if c.modal then c.modal:Destroy() end
    c:setDetailVisible(false)
    local shade
    local function close()
        if c.modal~=shade then return end
        c.modal=nil
        shade:Destroy()
        if back then back() else c:setDetailVisible(true) end
    end
    shade=area(c.mask,"wake_shade",360,c.ctx.height/2,720,c.ctx.height,close)
    c.modal=shade
    shade:SetStyle{backgroundColor={22,20,19,175}}
    local compact=id=="wake_choices"
    local p=Skin.card(shade,360,c.center,620,h,id,compact and "hz_bg_01" or "jb_bg_02",compact and 0 or 42)
    require("hero_realm_skin").titlePlate(p,title,310,4,256,27,60)
    if id=="wake_choices" then Skin.panelClose(p,"wake_close",close,c.ctx.opt.bindPressFeedback)
    elseif id~="wake_main" then Skin.closeButton(p,"wake_close",close,c.ctx.opt.bindPressFeedback) end
    return p,close
end
local function effect(v,r)
    if r.slot>0 then
        local before=G.cfg.awake[r.item*100+r.stage-2]
        local diff=r.cap-(before and before.cap or G.cfg.rules.starLimit)
        return "突破上限",("开启第%d天赋槽，自选天赋，星级上限 +%d。"):format(r.slot,diff)
    end
    local slot=r.aura>0 and 4 or 3
    local future={s=v.s,level=v.level,step=r.step,aura=r.aura}
    local skill,level,args=G.skill(future,slot)
    return skill.name,G.skillText(skill,args),skill,level,slot
end
local function rowCard(c,p,r,y,preview)
    local v=c.v
    local name,desc,skill,level,slot=effect(v,r)
    local locked=r.stage>v.awake
    local h=preview and 179 or 127
    Skin.art(p,"qc_bg_02",preview and 280 or 310,y,554,h)
    local left=preview and 20 or 50
    local cy=preview and y+20 or y
    if preview then
        local lead=("觉醒 %d 阶"):format(r.stage)
        label(p,lead,left,y-63,145,38,22,jade)
        txt(p,"攻击、生命、防御各 "..value(r.attrs[1][3]),280,y-63,292,36,18,brown)
        txt(p,locked and "未解锁" or "已解锁",492,y-63,105,36,18,locked and brown or jade)
        D.rect(p,280,y-41,518,1,"#A6CADD")
    end
    local x=left+40
    plate(p,x,cy,80,82,slot==4 and "#DDECD9" or slot==3 and "#E7E5F6" or "#D5EBFA","#83ABC3")
    if skill then
        glyph(p,skill.icon,x,cy-10,49)
        txt(p,(slot==4 and "光环" or "主动")..level.."级",x,cy+24,78,24,16,brown)
    else
        glyph(p,35,x,cy-10,42)
        txt(p,"天赋槽",x,cy+24,80,26,17,brown)
    end
    local tx=left+95
    label(p,name,tx,cy-36,235,34,22,ink)
    local tag=preview and (r.cap>0 and ("星级上限 "..r.cap) or slot==4 and ("光环 "..r.aura.." 级") or ("主动 "..r.step.." 阶")) or (locked and ("觉醒 "..r.stage.." 阶解锁") or "已解锁")
    txt(p,tag,tx+336,cy-36,163,34,18,(preview or not locked) and jade or red)
    label(p,desc,tx,cy+15,420,76,19,brown)
    if skill then
        area(p,"wake_skill_"..r.stage,x,cy,83,87,function() c:notice(name.." · "..desc) end)
    end
end
local show
local function preview(c)
    local v=c.v
    local p=panel(c,"觉醒预览","wake_preview",958,function()show(c)end)
    local all={}
    while true do
        local r=G.cfg.awake[v.s.item*100+#all+1]
        if not r then break end
        all[#all+1]=r
    end
    txt(p,v.s.name.."   ·   "..(v.awake>0 and ("觉醒 "..v.awake.." 阶") or "未觉醒"),310,76,390,45,24,jade)
    local list=put(p,UI.ScrollView{id="wake_stages",showScrollbar=false,scrollY=true},310,516,560,814)
    c.ctx.opt.setupScroll(list)
    local body=UI.Panel{width=840,height=#all*193*1.5,flexShrink=0,pointerEvents="box-none"}
    list:AddChild(body)
    for i,r in ipairs(all) do rowCard(c,body,r,93+(i-1)*193,true) end
end
local function submit(c,row,chosen)
    if c:submit{action="awaken",stage=row.stage,choice=chosen} then
        show(c)
        c:notice(c.v.s.name.."已觉醒至 "..row.stage.." 阶")
    end
end
local function choose(c,row,ids)
    local p=panel(c,"选择天赋","wake_choices",523,function()show(c)end)
    txt(p,("为%s的第 %d 个天赋槽选择一项天赋"):format(c.v.s.name,row.slot),310,91,538,44,23,ink)
    local selected,marks
    marks={}
    for i,id in ipairs(ids) do
        local x=310+(i-(#ids+1)/2)*182
        local check=put(p,UI.Panel{pointerEvents="none"},x,326,45,40)
        glyph(check,45,22,20,31)
        check:SetVisible(false)
        part.tile(p,{ids=ids,ranks={1,1,1}},i,x,221,161,156,nil,function()
            selected=id
            for j,pair in ipairs(marks) do
                pair[1]:SetVisible(i==j)
                pair[2]:SetVisible(i==j)
            end
        end)
        local frame=D.selection(p,x,221,161,156)
        frame:SetVisible(false)
        marks[i]={frame,check}
    end
    part.price(p,row.cost[1],row.cost[2],310,385)
    button(p,"detail_awake_ok","确认觉醒",310,454,211,function()
        if not c.modal or p.parent~=c.modal then return end
        if not selected then c:notice("请先选择一项天赋");return end
        submit(c,row,selected)
    end,false,true)
end
function show(c)
    local v=c.v
    local p,close=panel(c,"灵宠觉醒","wake_main",1006)
    local art=put(p,UI.Panel{overflow="hidden",borderRadius=16,pointerEvents="none"},310,205,574,330)
    im(art,"image/ui_bg/bg_pets.jpg",287,114,574,612)
    Skin.closeButton(p,"wake_close",close,c.ctx.opt.bindPressFeedback)
    im(p,v.s.art,310,269-v.s.h/2,v.s.w,v.s.h)
    im(p,"atlas:hero_pets:cw_ys_04",76,92,50,50)
    glyph(p,39,76,92,43)
    txt(p,"说明",76,130,84,30,19,paper):SetStyle{textStroke={width=3,color="#315575"}}
    area(p,"wake_help",76,103,82,88,function()c:notice("升星后可觉醒，觉醒加成计入灵宠的角色加成")end)
    Skin.art(p,"df_ys_16",310,297,183,42)
    txt(p,v.s.name,310,297,174,40,24,paper):SetStyle{textStroke={width=2,color="#24496B"}}
    txt(p,v.awake>0 and ("觉醒 "..v.awake.." 阶") or "未觉醒",310,343,210,36,22,brown)
    Skin.actionFace(p,519,326,106,45,false)
    txt(p,"预览",519,326,96,43,21,ink)
    area(p,"wake_look",519,326,120,63,function()preview(c)end)
    local now=G.cfg.awake[v.s.item*100+v.awake]
    Skin.art(p,"qc_bg_02",310,405,554,58)
    txt(p,"觉醒加成",101,405,113,42,21,brown)
    for j,k in ipairs({1,3,2}) do
        local x=196+137*(j-1)
        txt(p,({"攻击","生命","防御"})[j],x,405,55,36,20,ink)
        txt(p,value(now and now.attrs[k][3]),x+62,405,78,36,21,jade)
    end
    section(p,470,"觉醒效果")
    local row,limit,current=G.awakeStatus(v,c.ctx.view)
    if not row then
        txt(p,"已达最高觉醒阶数",310,952,530,48,24,jade)
    end
    local first=row and row.stage or v.awake
    while first>1 and not G.cfg.awake[v.s.item*100+first+2] do first=first-1 end
    for j=0,2 do
        local r=G.cfg.awake[v.s.item*100+first+j]
        if r then rowCard(c,p,r,564+j*138,false) end
    end
    if limit then
        local hint=limit[1]==0 and ("达到 %d 星后可觉醒"):format(limit[2]) or
            ("需 %d 只灵宠觉醒至 %d 阶"):format(limit[2],limit[3])
        txt(p,hint.."  ("..current.."/"..limit[2]..")",310,952,554,50,23,brown)
    elseif row then
        part.price(p,row.cost[1],row.cost[2],190,952)
        button(p,"wake_do","觉 醒",426,952,196,function()
            if v.pending then return c:notice("请先处理洗练结果") end
            if c.v~=v or not c.modal or p.parent~=c.modal then return end
            if part.balance(row.cost[1])<row.cost[2] then
                return c:notice(require("hero_item_art_config")[row.cost[1]].nameCN.."不足")
            end
            local ids=G.choices(v,row)
            if ids then choose(c,row,ids) else submit(c,row) end
        end,false,true)
    end
end
return show
