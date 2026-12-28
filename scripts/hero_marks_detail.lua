local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local M=require("hero_rift_marks")
local cfg=require("hero_rift_config")
local data=require("hero_marks_config")
local skin=require("hero_scroll_skin")
local P={}
local function name(u,id)
    return u.positions[cfg.marks[id].slot].." · "..data.book[id].nameCN
end
local function preview(u,id)
    local s,r,t=u.s,u.r,u.text
    local p=u.modal(name(u,id),464,932,u.go("preview"),"rift_mark_preview_close")
    local row,def=data.book[id],cfg.marks[id]
    local state=(r.markBook or {})[tostring(id)]
    local f=require("hero_art").frame("helmet",def.quality+2)
    D.put(p,UI.Panel(f),232,147,102,102)
    u.icon(p,id,232,147,80)
    u.head(p,"铭印预览",232,234,372)
    local base,rolls,holes=M.level({id=id,level=0}),{},0
    for _,lv in ipairs(cfg.markLevels) do
        if lv.levelGroup==def.levelGroup then
            if #lv.elements>0 then holes=holes+1 end
            for _=1,lv.rolls do rolls[#rolls+1]=lv.level end
        end
    end
    for i=1,holes do
        local x=232+(i-(holes+1)/2)*57
        u.art(p,"js_bg_02",x,286,38,38):SetStyle{imageTint={101,143,191,255}}
        t(p,"?",x,286,34,20,u.white)
    end
    u.head(p,"基础属性",232,343,372)
    t(p,"秘境灵韵   +"..base.attrs[1][2],232,389,370,21,u.jade)
    u.head(p,"随机属性",232,439,372)
    for i,lv in ipairs(rolls) do
        local y=453+i*35
        F.glyph(p,35,78,y,23)
        t(p,"随机属性",146,y,112,18,u.brown)
        t(p,lv==0 and "默认解锁" or lv.."级解锁",331,y,145,18)
    end
    u.head(p,"铭印效果",232,677,372)
    local effect=data.skills[def.skill].description
    local body=u.scroll(p,232,762,364,110,150)
    local height=u.paragraph(body,effect,182,16,357,18)
    body:SetStyle{height=math.max(110,height)*1.5}
    if state==1 then
        u.reward(p,row.reward[1],row.reward[2],139,862,62)
        u.btn(p,"claim","领取奖励",292,862,182,true,function()
            u.commit({op="claimMark",id=id},function() s.preview=nil end)
        end)
    else t(p,state and "已领取" or "尚未获得",232,865,300,20,u.brown) end
end
local function book(u)
    local s,r=u.s,u.r
    local box=u.modal("铭印图鉴",631,994,function() s.popup,s.bookOffset=nil,nil;u.refresh() end)
    local rows,initial={},nil
    local groups={[0]="优秀","稀有","史诗","传说","神话"}
    for q=4,0,-1 do
        local ids={}
        for id,v in pairs(data.book) do
            local state=(r.markBook or {})[tostring(id)]
            if cfg.marks[id].quality==q and (v.job==0 or v.job==u.st.actor.profession or state) then
                ids[#ids+1]=id
                if state==1 and not initial then initial=#rows*114 end
            end
        end
        table.sort(ids,function(a,b)
            local x,y=cfg.marks[a],cfg.marks[b]
            if x.slot~=y.slot then return x.slot<y.slot end
            return a<b
        end)
        for i=1,#ids,5 do
            rows[#rows+1]={ids=ids,start=i}
        end
    end
    local sc
    local function bind(cell,row)
        if cell.box then cell.box:Destroy() end
        local p=D.put(cell,UI.Panel{pointerEvents="box-none"},290,57,580,114)
        cell.box=p
        for i=0,4 do
            local id=row.ids[row.start+i]
            if not id then break end
            local state=(r.markBook or {})[tostring(id)]
            local x=60+i*115
            local tile=u.art(p,state and "bb_bg_01" or "js_bg_02",x,57,103,103)
            if state then tile:SetStyle{imageTint={255,230,161,255}} end
            local icon=u.icon(p,id,x,57,76)
            if not state then icon:SetStyle{opacity=.44} end
            if state==1 then u.dot(p,x+38,21) end
            u.tap(p,"mark_book_"..id,x,57,104,104,function()
                s.bookOffset=select(2,sc:GetScroll());s.preview=id;u.refresh()
            end)
        end
    end
    local grid=UI.VirtualList{id="rift_mark_catalog",width=870,height=1200,itemHeight=171,data=rows,
        createItem=function()return UI.Panel{width=870,height=171,pointerEvents="box-none"}end,
        bindItem=bind,showScrollbar=false,poolBuffer=1}
    u.art(box,"jb_bg_01",315,555,596,816):SetStyle{imageTint={210,231,246,255}}
    D.put(box,grid,315,555,580,800)
    sc=grid.scrollView_
    u.opt.setupScroll(sc)
    sc:SetScrollDirect(0,s.bookOffset or (initial or 0)*1.5)
    local title=D.put(box,UI.Panel{pointerEvents="none"},315,118,550,42)
    local last
    local function refresh()
        local row=rows[math.min(#rows,1+math.max(0,math.floor(select(2,sc:GetScroll())/171)))]
        local q=cfg.marks[row.ids[1]].quality
        if last==q then return end
        last=q
        if title.word then title.word:Destroy() end
        title.word=D.word(title,groups[q].."铭印",275,21,490,34,26,u.white,"#214A76")
    end
    u.art(title,"df_ys_16",275,21,246,40)
    refresh()
    title.Update=refresh
end
local function resonance(u,e)
    local p=u.modal(u.elements[e].."系共鸣",560,690,u.go("element"))
    local count=u.counts[e] or 0
    u.image(p,"element_"..e,190,114,42)
    u.text(p,"已装配 "..count.." 个",313,114,221,21,u.jade)
    local body=u.scroll(p,280,397,472,490,550)
    local y=27
    for _,row in ipairs(cfg.resonance) do
        if row.element==e then
            u.head(body,row.threshold.." 个元素  ·  "..(count>=row.threshold and "已激活" or "未激活"),236,y,460)
            y=u.paragraph(body,data.skills[row.skill].description,236,y+53,438,19)+40
        end
    end
    body:SetStyle{height=math.max(490,y)*1.5}
end
local function sum(m)
    local score=0
    for _,v in ipairs(m.entries) do score=score+v.score end
    return score
end
local function compare(u,m)
    local s,r,c,t,btn=u.s,u.r,u.c,u.text,u.btn
    local def=cfg.marks[m.id]
    local worn=(r.markSlots or {})[tostring(def.slot)] or 0
    local old=M.find(r,worn)
    local dual=old and old.uid~=m.uid
    local close=u.go("uid")
    local mask=D.put(c.root,UI.Panel{id="rift_mark_compare",backgroundColor={8,21,42,191},onClick=close},
        c.width/2,c.height/2,c.width,c.height)
    local h=math.min(1036,u.H-148)
    local function side(item,x,other)
        local yes=item.uid==worn
        local p=skin.card(mask,x,c.centerY,306,h,nil,"jb_bg_01")
        local function send(op,after)
            local req={op=op,uid=item.uid,previous=item.level,worn=worn,lock=item.locked or 0}
            if op=="upgradeMark" then req.target=M.upgradePlan(item,r.quickMark==1) end
            u.commit(req,after)
        end
        u.badge(p,item,153,22,106)
        t(p,yes and "已装配" or "待装配",56,57,77,17,yes and u.jade or u.brown)
        F.glyph(p,35,255,38,24)
        t(p,item.locked and "已锁定" or "未锁定",255,65,74,16,u.brown)
        u.tap(p,"mark_lock_"..item.uid,255,51,78,69,function() send("lockMark") end)
        t(p,name(u,item.id),153,104,258,23,yes and u.jade or "#993F24")
        u.art(p,"js_bg_02",153,153,258,46):SetStyle{imageTint={61,104,158,255}}
        t(p,"评分  "..sum(item),121,152,175,22,u.white)
        t(p,other and string.format("%+d",sum(item)-sum(other)) or yes and "当前" or "",235,152,77,17,"#A1E6B9")
        u.head(p,"秘境灵韵  "..M.level(item).attrs[1][2],153,207,254)
        local body=u.scroll(p,153,229+(h-418)/2,260,h-418,780)
        u.head(body,"铭印元素",130,24,252)
        for i,e in ipairs(item.elements) do
            local cx=130+(i-(#item.elements+1)/2)*48
            u.image(body,"element_"..e,cx,75,42)
            u.tap(body,"mark_elem_"..item.uid.."_"..i,cx,75,45,47,u.go("element",e))
        end
        local target,amount=M.upgradePlan(item,r.quickMark==1)
        local nextElement=M.upgradePlan(item,true)
        local row=cfg.markLevels[M.level(item).id+nextElement-item.level]
        if nextElement>item.level and #row.elements>0 then t(body,nextElement.."级激活下个元素",130,116,246,17,u.brown) end
        u.head(body,"随机属性",130,156,252)
        local y=199
        for _,v in ipairs(item.entries) do
            for _,a in ipairs(cfg.entries[v.id].values) do
                local title,value=u.attr(M.entry(v,a))
                t(body,title,80,y,148,17,u.brown,"left");t(body,"+"..value,204,y,96,17,u.jade,"right")
                y=y+28
            end
            u.progress(body,130,y-10,240,6,v.ratio/10000)
            y=y+15
        end
        u.head(body,"铭印效果",130,y+9,252)
        local effect=data.skills[cfg.marks[item.id].skill].description
        y=u.paragraph(body,effect,130,y+53,243,17)+20
        u.head(body,yes and "当前共鸣" or other and "替换后共鸣" or "装配后共鸣",130,y,252)
        y=y+44
        local delta={}
        local function shift(mark,d)
            if mark then for _,e in ipairs(mark.elements) do delta[e]=(delta[e] or 0)+d end end
        end
        if not yes then shift(other,-1);shift(item,1) else shift(item,0);shift(dual and m or nil,0) end
        for e=0,4 do
            if delta[e] then
                local n=u.counts[e] or 0
                local after=n+delta[e]
                local diff=after//4-n//4
                u.image(body,"element_"..e,24,y,31)
                t(body,yes and n.." 个" or n.." -> "..after,90,y,83,17)
                t(body,diff>0 and "激活 "..diff.." 档" or diff<0 and "失去 "..(-diff).." 档" or
                    after<4 and "未激活" or "已激活 "..(after//4).." 档",194,y,111,17,diff<0 and "#AF3D23" or u.jade)
                y=y+39
            end
        end
        body:SetStyle{height=math.max(h-418,y)*1.5}
        if amount>0 then
            local id=M.level(item).cost[1]
            u.reward(p,id,"",79,h-150,53)
            require("hero_item_access_ui").hit(p,id,79,h-150,59,58,amount)
            local amountText,color=require("hero_detail_ui").amount(amount,u.balance(id))
            t(p,amountText,181,h-157,137,17,color)
            t(p,"目标 "..target.." 级",181,h-134,137,16,u.brown)
            btn(p,"quick_"..item.uid,"快捷强化",153,h-99,145,r.quickMark==1,function()
                u.commit{op="quickMark",previous=r.quickMark or 0}
            end,35)
            btn(p,"up_"..item.uid,"强化",yes and 218 or 153,h-47,yes and 118 or 78,yes,function()
                if u.balance(id)<amount then return require("hero_item_access_ui").show(id,amount) end
                send("upgradeMark")
            end)
        else t(p,"强化已满级",153,h-126,256,21,u.brown) end
        if not yes then
            btn(p,"split_"..item.uid,"分解",66,h-47,78,false,function()
                if item.locked then u.notify("请先解除锁定");return end
                s.confirm={{uid=item.uid,previous=item.level}};u.refresh()
            end)
        end
        btn(p,"wear_"..item.uid,yes and "卸下" or other and "替换" or "装配",yes and 88 or 240,h-47,yes and 118 or 78,not yes,function()
            send("wearMark",function()s.uid=nil end)
        end)
    end
    if dual then side(old,c.width/2-170) end
    side(m,c.width/2+(dual and 170 or 0),dual and old or nil)
    t(mask,"点击空白处关闭",c.width/2,c.centerY+h/2+42,350,21,u.white)
end
function P.show(u)
    local s=u.s
    -- 保留父层选择与滚动位置，仅绘制最上层，避免双标题和双关闭键。
    if s.element then resonance(u,s.element)
    elseif s.preview then preview(u,s.preview)
    elseif s.popup=="book" then book(u)
    elseif s.uid then
        local m=M.find(u.r,s.uid)
        if m then compare(u,m) end
    end
end
return P
