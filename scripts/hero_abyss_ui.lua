-- 章节浏览与可挑战层分开。胜利保存后重新定位，预览不推进进度。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local S=require("hero_rift_skin")
local H=require("hero_realm_skin")
local R=require("hero_resources")
local M={}
local Abyss=require("hero_abyss")
local cfg=Abyss.cfg
local keyId=cfg.keyId
local function chapterNumber(i)
    local n={"一","二","三","四","五","六","七","八","九"}
    return i<10 and n[i] or (i<20 and "" or n[i//10]).."十"..(n[i%10] or "")
end
local put,rect=D.put,D.rect
local gold,grey={255,215,134,255},{176,188,203,255}
function M.menu(st)
    local keys=R.balance(st,keyId)
    local cost=cfg.costs[math.min(Abyss.passed(st)+1,#cfg.costs)]
    return {label=R.item(keyId).nameCN.." "..keys,empty=keys<cost}
end

function M.create(p,opt,st,leave,text,actions)
    local height=p.props.height/1.5
    local extra=height-1280
    local listH=606+extra
    local actionY=height-176
    local keys=R.balance(st,keyId)
    local function tap(host,id,x,y,w,h,fn,face)
        local node=put(host,UI.Panel{id="abyss_"..id,onClick=fn},x,y,w,h)
        S.press(opt,node,face)
    end
    local function closed(title)
        return function() opt.notify(title.."暂未开放") end
    end
    local function info()
        opt.notify("逐层挑战，限时内击败首领即可通关。胜利后扣除密钥，战败、超时或退出不扣。")
    end
    require("ui_atlas_images").prefetch({"hero_camp"})
    local function sky(host,width,top)
        local h=width*1516/720
        return put(host,UI.Panel{backgroundImage="atlas:hero_camp:islands",backgroundFit="contain",pointerEvents="none"},
            width/2,top+h/2,width,h)
    end
    -- 中段复用秘境柱框，短屏裁掉多余部分，底部台阶单独贴边。
    local gate=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},360,(979+extra)/2,720,979+extra)
    S.gate(gate,math.max(0,extra))
    S.part(p,"steps",360,height-42.5,720,85)
    S.part(p,"gate",360,391)
    rect(p,360,133,720,266,{12,33,55,255})
    rect(p,360,43,720,86,{17,45,68,255})
    for _,x in ipairs({115,605}) do rect(p,x,43,157,2,{172,139,87,255}) end
    local title=S.face(p,360,70,350,54)
    H.ribbon(title,350)
    text(p,"归墟深渊",360,41,244,32)
    local help=D.symbol(p,"help",46,43,43)
    tap(p,"help",46,43,72,72,info,help)
    local passed,current=Abyss.passed(st),Abyss.current(st)
    local home=current or cfg.floors[#cfg.floors]
    local banner=put(p,UI.Panel{overflow="hidden"},360,174,720,166)
    sky(banner,720,-109)
    rect(banner,360,83,720,166,{13,29,47,105})
    S.part(p,"sill",360,273,720,29)
    S.part(p,"ticket",77,325,134,44)
    D.icon(p,keyId,35,325,38)
    text(p,tostring(keys),78,325,55,keys>=1000 and 17 or 24)
    local plus=S.part(p,"cinnabar",124,325,38,39)
    tap(p,"key",77,325,146,62,function() require("hero_item_access_ui").open(opt,keyId) end,plus)
    D.symbol(p,"plus",124,325,24)
    local function medallion(id,y,label,fn)
        local holder=S.face(p,659,y,92,98)
        if id=="rank" then
            require("hero_entry_icons").rank(holder,46,37,62)
        else
            S.part(holder,"cinnabar",46,37,64,66)
            put(holder,require("hero_icon")("rewards",121,78),46,37,52,52)
        end
        text(p,label,659,y+32,105,20,gold)
        tap(p,id,659,y,96,100,fn,holder)
    end
    local chapter
    local function rewards(only)
        local card=actions.modal(only and "奖励预览" or "章节奖励",566,nil,616,-28)
        local title=chapter.name..(only and " · 第 "..only.level.." 层" or "")
        text(card,"挑战"..title.."可获得以下奖励",308,74,520,22,D.ink,true)
        rect(card,308,313,536,416,{202,157,94,44},{165,104,48,105},8)
        local items=Abyss.preview(st,chapter.id,only and only.id)
        if #items==0 then
            text(card,"暂无奖励预览",308,313,450,22,D.ink,true)
            return
        end
        local rows={}
        for i=1,#items,5 do rows[#rows+1]=i end
        local View=require("hero_reward_view")
        local Reward=require("hero_reward_ui")
        local Access=require("hero_item_access_ui")
        local function bind(cell,start)
            if cell.row then cell.row:Destroy() end
            cell.row=put(cell,UI.Panel{pointerEvents="box-none"},258,50,516,100)
            for i=start,math.min(start+4,#items) do
                local id=items[i]
                local v=View.describe(id)
                local slot=put(cell.row,UI.Panel{id="abyss_drop_"..i,onClick=function(anchor)
                    Access.detail(opt.root,id,anchor)
                end},58+(i-start)*100,50,80,80)
                if not v.spirit then rect(slot,40,40,80,80,v.base,v.border,9) end
                local size=v.spirit and 80 or 64
                put(slot,Reward.itemIcon(v,size*1.5,80),40,40,size,size)
            end
        end
        local grid=UI.VirtualList{id="abyss_drops",data=rows,itemHeight=150,width=774,height=600,
            createItem=function()return UI.Panel{width=774,height=150,pointerEvents="box-none"}end,
            bindItem=bind,showScrollbar=false,poolBuffer=1}
        put(card,grid,308,313,516,400)
        opt.setupScroll(grid.scrollView_)
    end
    medallion("rewards",433,"章节奖励",function()rewards()end)
    medallion("rank",548,"排行榜",actions.rank)
    local function showChallenge(row)
        local card,mask=actions.modal(chapter.name.." · 第 "..row.level.." 层",652)
        local frame=put(card,UI.Panel{overflow="hidden",pointerEvents="none",borderRadius=9},323,233,578,334)
        sky(frame,578,-103)
        rect(frame,289,26,578,52,{21,22,33,206})
        text(frame,"限时 "..row.seconds.." 秒   ·   推荐能量 "..row.rank.." 级",289,26,540,22,gold)
        local tags={}
        for _,entry in ipairs(row.initPass) do
            for _,id in ipairs(entry[4]) do tags[#tags+1]=cfg.tags[id].name end
        end
        local many=#tags>3
        local h=many and 120 or 94
        rect(frame,289,334-h/2,578,h,{30,23,28,235})
        text(frame,"深渊词缀",#tags==2 and 97 or 71,334-h/2,135,22,gold)
        for i,tag in ipairs(tags) do
            local x=#tags==2 and 249+(i-1)*160 or 205+((i-1)%3)*139
            local y=many and 248+((i-1)//3)*51 or 287
            rect(frame,x,y,132,42,i%2==1 and {27,101,125,255} or {132,82,31,255},nil,5)
            text(frame,tag,x,y,129,21)
        end
        require("hero_detail_ui").cost(card,keyId,row.cost,keys,323,451,428,41)
        text(card,row.id==passed and "重战胜利扣密钥并计次，不重复发放首通奖励" or "战败、超时或退出不扣密钥",323,507,529,21,D.ink,true)
        S.press(opt,D.button(card,"abyss_start","开始挑战",323,574,false,function()
            actions.start(row.id,mask)
        end))
    end
    local content
    local function selectChapter(number,locate)
        if not cfg.chapters[number] then return end
        if content then content:Destroy() end
        content=put(p,UI.Panel{pointerEvents="box-none"},360,height/2,720,height)
        local host=content
        chapter=cfg.chapters[number]
        local count=#chapter.levels
        local completed=math.max(0,math.min(count,passed-chapter.levels[1]+1))
        text(host,"第"..chapterNumber(number).."章  ·  "..chapter.name,360,151,375,#chapter.name>3 and 27 or 32,gold)
        text(host,"章节进度   "..completed.." / "..count,360,202,310,22)
        for i,lab in ipairs({"上一章","下一章"}) do
            local x=i==1 and 99 or 621
            local to=number+(i==1 and -1 or 1)
            local enabled=cfg.chapters[to]~=nil
            local face=S.face(host,x,174,140,60)
            S.plate(face,enabled and "normal" or "locked",70,30,140,60)
            text(face,lab,70,30,130,22,enabled and D.white or grey)
            tap(host,i==1 and "prev" or "next",x,174,158,78,function()
                if enabled then selectChapter(to,to==home.chapter) end
            end,face)
        end
        text(host,"第 "..number.." / "..#cfg.chapters.." 章",604,323,187,22,gold)
        local list,sc=actions.scroll(host,319,371+listH/2,559,listH,111*count+14)
        sc.id="abyss_levels"
        for i,id in ipairs(chapter.levels) do
            local row=cfg.floors[id]
            local lock=Abyss.locked(row,passed,actions.age)
            local repeatable=id==passed and require("hero_duobao").open(st)
            local active=(current==row or repeatable) and not lock
            local col=active and gold or lock and grey or D.white
            local y=62+(i-1)*111
            local status=lock or (repeatable and "重战计次" or id<=passed and "已通关" or "可挑战")
            S.plate(list,active and "red" or lock and "locked" or "normal",280,y,active and 536 or 516,active and 103 or 95)
            text(list,"第 "..i.." 层",108,y,142,25,col)
            text(list,"推荐能量 "..row.rank.." 级",293,y-16,229,21,col)
            text(list,status,293,y+17,224,18,active and D.white or col)
            local icon=S.glyph(list,44,462,y,72)
            text(list,"预览",462,y,80,19)
            tap(list,"preview_"..id,462,y,101,90,function()rewards(row)end,icon)
            tap(list,"level_"..id,212,y,380,94,function()
                if active then showChallenge(row) else opt.notify(status) end
            end)
        end
        if locate then
            sc:SetScrollDirect(0,math.max(0,math.min(111*count+14-listH,(home.level-1)*111-222))*1.5)
        end
        local row=number==home.chapter and home or cfg.floors[chapter.levels[1]]
        local lock=Abyss.locked(row,passed,actions.age)
        local enabled=current==row and not lock
        local hint=not current and "归墟深渊已全部通关" or lock or
            (enabled and "限时 "..row.seconds.." 秒   ·   胜利后扣除密钥" or "本章已通关")
        rect(host,360,actionY-96,720,58,{13,30,50,250})
        text(host,hint,360,actionY-96,665,23,gold)
        S.plate(host,"normal",128,actionY,167,67)
        text(host,"当前层",128,actionY,145,23)
        tap(host,"locate",128,actionY,174,80,function()selectChapter(home.chapter,true)end)
        local button=S.face(host,400,actionY,302,99)
        S.plate(button,enabled and "gold" or "locked",151,49,302,99)
        local amount=require("hero_detail_ui").amount(row.cost,keys)
        D.icon(button,keyId,85,31,32)
        D.word(button,amount,174,31,135,34,21,keys>=row.cost and D.white or "#FFA28A","#48240C")
        text(button,"挑战深渊",151,68,245,27)
        tap(host,"challenge",400,actionY,302,99,function()
            if enabled then showChallenge(row) else opt.notify(hint) end
        end,button)
    end
    selectChapter(home.chapter,true)
    S.part(p,"sill",360,height-96,720,29)
    require("hero_fullscreen").back(p,opt,"abyss_back",leave,height-46)
    for i,lab in ipairs({"无尽深渊","归墟深渊","贪婪深渊"}) do
        local x=404+(i-1)*119
        local icon=S.glyph(p,({12,13,38})[i],x,height-51,49,i~=2 and {153,163,183,255} or nil)
        if i~=2 then tap(p,"tab_"..i,x,height-42,112,82,closed(lab),icon) end
        text(p,lab,x,height-15,112,19,i==2 and gold or grey)
    end
end
return M
