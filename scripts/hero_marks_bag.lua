local UI=require("urhox-libs/UI")
local F=require("hero_fullscreen")
local D=require("hero_dialog")
local M=require("hero_rift_marks")
local cfg=require("hero_rift_config")
local data=require("hero_marks_config")
local B={}
local order={1,0,2,4,3}
local qualities={[0]="优秀","稀有","史诗","传说","神话"}
local function contains(m,e)
    for _,v in ipairs(m.elements) do if v==e then return true end end
    return false
end
local function score(m)
    local n=0
    for _,v in ipairs(m.entries) do n=n+v.score end
    return n
end
local function sorted(r,s,filter)
    local list={}
    for _,m in ipairs(r.marks or {}) do
        local def=cfg.marks[m.id]
        local ok=not M.equipped(r,m)
        if s.pick then
            ok=M.eligible(r,m) and (s.pick=="first" or m.uid~=s.first)
        end
        if ok and (not filter.slot or def.slot==filter.slot)
            and (not filter.element or contains(m,filter.element))
            and (not filter.lock or (m.locked or 0)==filter.lock) then
            list[#list+1]=m
        end
    end
    table.sort(list,function(a,b)
        local x,y=cfg.marks[a.id],cfg.marks[b.id]
        if a.level~=b.level then return a.level>b.level end
        if x.quality~=y.quality then return x.quality>y.quality end
        if x.slot~=y.slot then return x.slot<y.slot end
        if a.id~=b.id then return a.id<b.id end
        if score(a)~=score(b) then return score(a)>score(b) end
        return a.uid<b.uid
    end)
    return list
end
function B.main(u)
    local s,p,r,t,go=u.s,u.p,u.r,u.text,u.go
    u.tool(p,562,"图鉴",38)
    for _,state in pairs(r.markBook or {}) do if state==1 then u.dot(p,583,24);break end end
    u.tap(p,"mark_book",562,48,90,92,go("popup","book"))
    u.chart(285)
    local n=0
    for slot=0,4 do
        local x=slot==0 and 360 or slot%2==1 and 177 or 543
        local y=slot==0 and 281 or slot<=2 and 170 or 403
        local w=slot==0 and 128 or 98
        local level=cfg.capacity[1].unlock[slot+1]
        local locked=r.cleared<level
        local m=M.find(r,(r.markSlots or {})[tostring(slot)])
        if m then
            n=n+1;u.badge(p,m,x,y,w)
            if not M.full(m) then
                local cost=M.level(m).cost
                if u.balance(cost[1])>=cost[2] then u.dot(p,x+w/2-4,y-w/2+4) end
            end
        else
            local frame=u.art(p,"qc_bg_02",x,y,w,w)
            frame.atlasSliceScale=.8
            frame:SetStyle{imageTint=locked and {125,158,191,255} or {175,216,255,255}}
            if locked then
                F.glyph(p,35,x,y-12,42)
                D.word(p,"蚀梦"..level.."层",x,y+24,w-6,26,20,u.white,"#224362")
                D.rect(p,x,y+37,w-18,1.5,"#DBF7FF")
            else D.symbol(p,"slotPlus",x,y,49) end
        end
        local cy=y+w/2+18
        u.art(p,"df_ys_16",x,cy,138,35)
        D.word(p,u.positions[slot],x,cy,85,30,22,slot==0 and "#FFEB97" or u.white,"#204369")
        u.tap(p,"mark_slot_"..slot,x,y+13,w+10,w+40,function()
            if locked then
                u.season()
                u.notify("通关器灵秘境蚀梦模式第"..level.."层解锁"..u.positions[slot].."铭印位")
                return
            end
            if m then s.uid=m.uid else s.filter={slot=slot};s.offset=nil end
            s.batch=nil;u.refresh()
        end)
    end
    local energy,attrs,_,elements=M.effects(r)
    u.counts=elements
    u.art(p,"jb_bg_01",360,541,468,48)
    t(p,"已装配",188,540,80,19,u.brown);t(p,n.."/5",248,540,55,21,u.jade)
    t(p,"秘境灵韵",329,540,90,18,u.brown);t(p,energy,414,540,73,21,u.jade)
    t(p,"详细属性  >",521,540,118,18,u.jade)
    u.tap(p,"mark_stats",360,541,454,46,go("popup","stats"))
    D.rect(p,360,590,588,1,"#81A9C9")
    u.head(p,"元素共鸣",360,590,142)
    for i,e in ipairs(order) do
        local x,n=104+(i-1)*128,elements[e] or 0
        u.image(p,"element_"..e,x-20,636,42)
        t(p,n,x+18,636,55,23,n>=4 and u.jade or u.ink)
        for k=1,3 do
            local a=x+(k-2)*32
            u.art(p,n>=4*k and "jb_btn_02" or "jb_btn_01",a,669,30,22).atlasSliceScale=.64
            D.word(p,tostring(4*k),a,669,27,21,18,n>=4*k and "#87471B" or u.white,n<4*k and "#345F86" or nil)
        end
        u.tap(p,"mark_element_"..e,x,645,112,72,go("element",e))
    end
    if s.popup=="stats" then u.summary("铭印详细属性",attrs,energy)
    elseif s.popup=="help" then
        u.help({{"装配铭印","通关器灵秘境的蚀梦模式，依次解锁五个部位。点击未解锁的部位可直接前往。装配后获得秘境灵韵、随机属性和铭印技能。"},
            {"元素共鸣","同系元素累计达到 4、8、12 个时，依次激活对应加成。"},
            {"铭印背包","已装配的铭印也占用容量。分解前请先卸下并解除锁定，确认后无法恢复。"}})
    end
end
local function filterPanel(u,apply,filter)
    local s,t,btn=u.s,u.text,u.btn
    local function clear() s.popup,s.draft=nil,nil end
    if s.popup=="category" then
        local p=u.modal("铭印分类",488,275,u.go("popup"))
        btn(p,"season","天启   "..#(u.r.marks or {}).."/"..M.limit(u.r),244,134,370,true,u.go("popup"))
        t(p,"已装配铭印也占用背包容量",244,202,370,18,u.brown)
        return
    end
    local full=s.popup=="filter"
    local p=u.modal(full and "筛选铭印" or "选择部位",550,full and 680 or 312,function() clear();u.refresh() end)
    if not s.draft then s.draft={slot=filter.slot,element=filter.element,lock=filter.lock} end
    local d=s.draft
    u.head(p,"部位",275,121,456)
    for i=-1,4 do
        btn(p,"part_"..i,u.positions[i] or "全部",120+(i+1)%3*155,174+(i+1)//3*54,146,
            (d.slot or -1)==i,function()
                d.slot=i>=0 and i or nil
                if full then u.refresh() else apply(d) end
            end)
    end
    if not full then return end
    u.head(p,"元素",275,286,456)
    for i,e in ipairs(order) do
        local x=93+(i-1)*91
        if d.element==e then u.art(p,"bb_bg_01",x,370,78,92):SetStyle{imageTint={255,230,161,255}} end
        u.image(p,"element_"..e,x,353,42)
        t(p,u.elements[e],x,396,66,18,d.element==e and u.jade or u.brown)
        u.tap(p,"mark_filter_element_"..e,x,370,78,92,function()
            if d.element==e then d.element=nil else d.element=e end
            u.refresh()
        end)
    end
    u.head(p,"锁定状态",275,467,456)
    for i,label in ipairs({"全部","未锁定","已锁定"}) do
        btn(p,"lock_filter_"..i,label,120+(i-1)*155,530,146,(d.lock or -1)==i-2,function()
            d.lock=i>=2 and i-2 or nil;u.refresh()
        end)
    end
    btn(p,"reset","重置",152,620,193,false,function() s.draft={};u.refresh() end)
    btn(p,"apply","确定",398,620,193,true,function() apply(d) end)
end
local function expand(u)
    local r,t=u.r,u.text
    local tier=r.markBagTier or 1
    local row=data.capacity[tier+1]
    local p=u.modal("扩充铭印背包",550,440,u.go("popup"))
    u.head(p,"天启",275,112,430)
    u.art(p,"bb_bg_01",275,184,430,72)
    t(p,M.limit(r),151,183,132,31)
    t(p,"->",275,183,80,31,u.brown)
    t(p,row.capacity,400,183,132,31,u.jade)
    u.reward(p,row.item,row.cost,180,281,69)
    require("hero_item_access_ui").hit(p,row.item,180,281,77,77,row.cost)
    t(p,u.balance(row.item).." / "..row.cost,342,281,215,23,u.jade)
    u.btn(p,"expand_ok","确认扩容",275,371,195,true,function()
        if u.balance(row.item)<row.cost then return require("hero_item_access_ui").show(row.item,row.cost) end
        u.commit({op="expandMark",previous=tier},function() u.s.popup=nil end)
    end)
end
local function confirm(u)
    local s=u.s
    local total=M.recycle(u.r,s.confirm)
    local p=u.modal("分解确认",540,410,u.go("confirm"))
    u.text(p,"分解 "..#s.confirm.." 件铭印后无法恢复",270,123,445,22)
    u.head(p,"分解获得",270,175,412)
    local sand,stones=M.materials(total)
    u.reward(p,data.rule[1].material,total,113,246,78)
    u.image(p,"swap_sand",270,231,40,46)
    u.image(p,"fusion_stone",431,231,49,40)
    u.text(p,"砂 ×"..sand,270,276,169,17)
    u.text(p,"石 ×"..stones,431,276,158,17)
    u.btn(p,"recycle_ok","确认分解",270,342,195,true,function()
        u.commit({op="batchMark",selected=s.confirm,total=total},function()
            s.batch,s.confirm,s.uid=nil,nil,nil
        end)
    end)
end
local function grid(u,p,list,y,h,offset,selectItem)
    local s=u.s
    local rows={}
    for i=1,#list,5 do rows[#rows+1]=i end
    local function bind(cell,start)
        if cell.row then cell.row:Destroy() end
        local row=D.put(cell,UI.Panel{pointerEvents="box-none"},310,52,620,104)
        cell.row=row
        for i=0,4 do
            local m=list[start+i]
            if not m then break end
            local x=62+124*i
            u.badge(row,m,x,52,90)
            if m.unread and not s.batch and not s.pick then u.dot(row,x+40,13) end
            if s.batch and s.batch[m.uid] then
                D.selection(row,x,52,90)
                F.glyph(row,45,x-28,81,32)
            end
            u.tap(row,"mark_"..m.uid,x,52,105,102,function() selectItem(m) end)
        end
    end
    local listUI=UI.VirtualList{id="rift_marks",width=930,height=h*1.5,itemHeight=156,data=rows,
        createItem=function() return UI.Panel{width=930,height=156,pointerEvents="box-none"} end,
        bindItem=bind,showScrollbar=false,poolBuffer=1}
    D.put(p,listUI,360,y+h/2,620,h)
    local sc=listUI.scrollView_
    u.opt.setupScroll(sc)
    if s[offset] then sc:SetScrollDirect(0,math.min(s[offset],math.max(0,#rows*104-h)*1.5)) end
    u.remember=function() s[offset]=select(2,sc:GetScroll()) end
end
function B.draw(u)
    local s,r,p,btn,t=u.s,u.r,u.p,u.btn,u.text
    local pick=s.pick
    local key,offset=pick and "pickFilter" or "filter",pick and "pickOffset" or "offset"
    local filter=s[key]
    local function apply(d)
        s[key],s[offset],s.popup,s.draft=d,nil,nil,nil
        u.refresh()
    end
    local list=sorted(r,s,filter)
    local top=pick and math.min(529,u.H-599) or 697
    local bottom=u.H-113
    if pick then
        D.put(p,UI.Panel{onClick=u.go("pick"),backgroundColor={8,26,51,115}},360,top/2,720,top)
    end
    u.art(p,"qc_bg_02",360,(top+bottom)/2,pick and 710 or 672,bottom-top)
    local y=top+46
    local function remember() if u.remember then u.remember() end end
    local function selectItem(m)
        remember()
        if pick then
            if pick=="first" then s.second=nil end
            s[pick],s.pick,s.affix=m.uid,nil,nil
        elseif s.batch then
            if m.locked then u.notify("请先解除锁定");return end
            s.batch[m.uid]=not s.batch[m.uid] or nil
        else
            s.uid=m.uid
            if m.unread and not r.active then
                u.commit{op="readMark",uid=m.uid,previous=m.level}
                return
            end
        end
        u.refresh()
    end
    if s.batch then
        local selected={}
        for _,m in ipairs(list) do
            if s.batch[m.uid] then selected[#selected+1]={uid=m.uid,previous=m.level} end
        end
        local total=#selected>0 and M.recycle(r,selected) or 0
        btn(p,"batch_exit","取消",98,y,104,false,u.go("batch"))
        t(p,"已选 "..#selected.." 件",234,y,142,20)
        u.reward(p,data.rule[1].material,total,369,y,52)
        btn(p,"batch_submit","确认分解",581,y,158,true,function()
            if #selected==0 then u.notify("请先选择铭印");return end
            remember();s.confirm=selected;u.refresh()
        end)
        for i=0,3 do
            local q=qualities[i]
            local all,any=true,false
            for _,m in ipairs(list) do
                if cfg.marks[m.id].quality==i and not m.locked then any=true;all=all and s.batch[m.uid] end
            end
            btn(p,"batch_"..i,q,136+i*149,bottom-35,135,all and any,function()
                for _,m in ipairs(list) do
                    local quality=cfg.marks[m.id].quality
                    if all and any then
                        if quality==i then s.batch[m.uid]=nil end
                    elseif quality<=i and not m.locked then s.batch[m.uid]=true end
                end
                remember();u.refresh()
            end,40)
        end
    else
        if not pick then btn(p,"batch","分解",100,y,105,true,function() remember();s.batch={};u.refresh() end) end
        local function pop(which) return function() remember();s.popup=which;u.refresh() end end
        btn(p,"category","天启 "..#(r.marks or {}).."/"..M.limit(r).."  ",pick and 176 or 271,y,pick and 225 or 201,false,pop("category"))
        if data.capacity[(r.markBagTier or 1)+1] then
            local x=pick and 338 or 415
            u.tap(p,"mark_expand",x,y,48,47,pop("expand"),D.symbol(p,"plus",x,y,44))
        end
        local fx=pick and 465 or 478
        require("hero_scroll_skin").actionFace(p,fx,y,46,46,not next(filter))
        u.image(p,"filter",fx,y,28)
        u.tap(p,"mark_filter",fx,y,54,54,pop("filter"))
        btn(p,"parts",(u.positions[filter.slot] or "全部").."  ",593,y,146,false,pop("parts"))
        for _,x in ipairs({pick and 266 or 353,643}) do
            require("hero_realm_skin").ornament(p,x,y,16,10,function(path) path({0,1,16,1,8,10},0x245481) end)
        end
    end
    if pick then u.head(p,pick=="first" and (s.fusion and "请选择满级神话主铭印" or "请选择满级神话铭印")
            or (s.fusion and "请选择将被消耗的满级神话副铭印" or "请选择另一枚满级神话铭印"),360,top+111,590) end
    local start=top+(pick and 142 or 90)
    local function abyss() remember();u.abyss() end
    local h=bottom-start-(s.batch and 68 or 53)
    if pick then u.art(p,"jb_bg_01",360,start+h/2,668,h+12) end
    if #list>0 then
        grid(u,p,list,start,h,offset,selectItem)
    else
        local cy=start+h/2
        if h>235 then F.glyph(p,38,360,cy-73,72) end
        local filtered=next(filter)
        t(p,filtered and "没有符合条件的铭印" or pick and "须为满级神话铭印，请先卸下并解锁" or "暂无未装配的铭印",360,cy,584,21)
        if not s.batch then btn(p,filtered and "clear" or "abyss",filtered and "重置筛选" or "立即前往归墟深渊",360,cy+58,238,true,
            filtered and function() apply({}) end or abyss) end
    end
    if not s.batch and (#list>0 or next(filter)) then
        local count=#(r.marks or {})
        t(p,count>=M.limit(r) and "背包已满，请分解或扩容" or "共 "..#list.." 件可选",211,bottom-26,310,17,u.brown)
        t(p,"前往归墟深渊  >",558,bottom-26,196,18,u.jade)
        u.tap(p,"mark_abyss",558,bottom-27,202,49,abyss)
    end
    if s.confirm then confirm(u)
    elseif s.popup=="filter" or s.popup=="parts" or s.popup=="category" then filterPanel(u,apply,filter)
    elseif s.popup=="expand" then expand(u)
    elseif s.popup=="book" or s.uid or s.element then require("hero_marks_detail").show(u) end
end
return B
