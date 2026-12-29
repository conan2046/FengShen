-- 擂台次级窗。复用主窗的字号、热区和按压反馈，资料层不会替换底下的列表。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local Skin=require("hero_realm_skin")
local Parts=require("hero_rift_skin")
local Art=require("hero_art")
local Skill=require("hero_skill")
local titles=require("hero_realm_config").titles
local put,rect=D.put,D.rect
local ink,cream=D.ink,D.white
local gold,brown,green,red={255,215,131,255},{132,72,36,255},{29,121,97,255},{167,59,34,255}
local paper,rim,base={255,245,226,255},{200,152,100,255},{240,219,185,255}

return function(ui)
local text,tap,glyph=ui.text,ui.tap,ui.glyph
local M={}
-- 主窗文字以文本框中心定位。列表列头给的是左边线。
local function left(p,s,x,y,w,n,color,stroke)
    return text(p,s,x+w/2,y,w,n,color,stroke,"left")
end
local function landscape(p,x,y,w,h)
    local clip=put(p,UI.Panel{overflow="hidden",borderRadius=19,pointerEvents="none"},x,y,w,h)
    put(clip,UI.Panel{backgroundImage=require("data").assets.bg,backgroundFit="cover",
        pointerEvents="none"},w/2,h/2,w,h)
    rect(p,x,y,w,h,{0,0,0,0},ink,20)
end
local function tab(p,id,x,y,w,label,selected,fn,lock)
    local b=Parts.face(p,x,y,w,48)
    Skin.ornament(b,w/2,24,w,48,function(path)
        path({0,0,w,0,w,36,w-11,47,11,47,0,36},selected and 0xa44029 or lock and 0x86674f or 0x965d32,0x4c2715,2)
        path({4,4,w-4,4,w-4,35,w-12,42,12,42,4,35},
            selected and 0xf8b749 or lock and 0xbda582 or 0xbe8652,selected and 0xffe592 or 0xdeb57c,1.4)
    end)
    local caption=text(b,label,w/2,22,w-18,21,(selected or lock) and ink or cream,not selected and not lock)
    if lock then require("hero_fullscreen").lockedCaption(b,caption,w/2,23,21) end
    if not selected then tap(p,id,x,y,w,48,fn,b) end
end
local function scroll(c,p,id,x,y,w,h,length)
    local sc=put(p,UI.ScrollView{id="arena_"..id,scrollY=true,showScrollbar=false},x,y,w,h)
    c.opt.setupScroll(sc)
    local node=UI.Panel{width=w*1.5,height=math.max(h,length)*1.5,flexShrink=0,pointerEvents="box-none"}
    sc:AddChild(node)
    return node
end
local colors={{0xf5af3f,0xfff09d,0x743714,0xaa3020},{0x83c5da,0xebfcff,0x284e69,0x356882},
    {0xe49d66,0xffe3b1,0x69311c,0x98461e}}
local function medal(p,x,y,i,size)
    local mid,light,deep,baseColor=table.unpack(colors[i])
    local b=Parts.face(p,x,y,size,size)
    local o=Skin.ornament(b,50,50,100,100,function(path)
        for _,s in ipairs({-1,1}) do
            path({50+s,60,50+s*17,57,50+s*25,82,50+s*12,79,50+s*6,89},baseColor,deep,2)
            path({50+s*15,40,50+s*48,31,50+s*42,45,50+s*37,48,50+s*39,50,
                50+s*33,58,50+s*29,59,50+s*28,64,50+s*13,68},mid,deep,2)
            path({50+s*19,44,50+s*43,35,50+s*39,42,50+s*23,48},light)
        end
        path({50,18,75,29,72,60,64,69,50,76,36,69,28,60,25,29},mid,deep,2.5)
        path({50,24,70,33,67,59,61,65,50,70,39,65,33,59,30,33},light,deep,1.5)
    end)
    o:SetStyle{width=size*1.5,height=size*1.5}
    text(b,i,size/2,size*.46,size*.37,size*.3)
end

local function gear(c,p,loadout)
    local function slot(name,label,a,b,w,h)
        local x,y=65+(a+w/2)*.62,492+(b+h/2)*.62
        w,h=w*.62,h*.62
        local item=loadout.gear[name]
        local wing=name=="wing"
        local cell=Parts.face(p,x,y,w,h)
        if wing and loadout.wing then
            local v=loadout.wing
            local id=v.wear>0 and v.wear or require("hero_wing").rules.defaultSet
            local s=require("hero_wing").sets[id]
            cell:SetStyle(Art.frame(name,s.quality))
            cell.RenderSlicedImage=c.opt.renderSlices
            put(cell,require("hero_icon")("wings",id,138),w/2,h/2,92,92)
            tap(p,"gear_wing",x,y,w,h,function()
                c.opt.notify(s.nameCN.."　"..v.stage.."阶"..v.level.."级")
            end,cell)
            return
        end
        cell:SetStyle(Art.frame(name,item and item.quality or wing and 1 or 0))
        cell.RenderSlicedImage=c.opt.renderSlices
        local size=wing and 92 or math.min(w,h)-7
        put(cell,UI.Panel{backgroundImage=Art.icon(name,item and item.configId),backgroundFit="contain",
            opacity=item and 1 or .55,pointerEvents="none"},w/2,h/2-(wing and 0 or 3),size,size)
        if item then
            local badge,update=require("ui_item_level_badge").Equipment(nil,w*1.5)
            cell:AddChild(badge)
            update(item)
            tap(p,"gear_"..name,x,y,w,h,function()
                local desc=require("hero_reward_view").describe(item.configId)
                c.opt.notify(desc.name.."　"..item.level.."级")
            end,cell)
        end
    end
    for _,v in ipairs(require("hero_home").slots) do slot(table.unpack(v)) end
    slot("wing","羽翼",640,164,310,186)
end
local function skills(c,p,loadout)
    local host
    local function show(passive)
        if host then host:Destroy() end
        host=put(p,UI.Panel{pointerEvents="box-none"},360,640,720,1280)
        rect(host,360,799,592,151,{235,208,162,255},rim,12)
        rect(host,passive and 507 or 213,745,295,40,{152,80,40,255},brown,6)
        for i,x in ipairs({214,506}) do
            local on=(i==2)==passive
            text(host,i==1 and "主动神通" or "被动神通",x,744,260,21,on and cream or brown,on)
            if not on then tap(host,"skill_tab"..i,x,744,288,48,function()show(i==2)end) end
        end
        local palette={0xffcb7b,0x91d3cf,0xb5cfe2,0xffb580,0xafdfdc,0xfad384,0x91cbe4,
            0xcab6e4,0xffcf82,0xfdc584,0xa4d9cc,0xefb2ac,0xa8d19c,0xf6be72,0xa5b6e7}
        local list=passive and loadout.passive or loadout.active
        for i,id in ipairs(list) do
            local x=passive and 153+(i-1)*138 or 140+(i-1)*110
            local b=Parts.face(host,x,819,80,80)
            local s=Skill.byId[id]
            local n=passive and 0x99cfc1 or s and palette[s.icon] or 0xd6c1a4
            local radius=passive and 60 or 18
            rect(b,40,40,80,80,cream,ink,radius)
            rect(b,40,40,69,69,id<0 and {212,192,164,255} or {n>>16,n>>8&255,n&255,255},nil,radius)
            if s then glyph(b,s.icon-1,40,40,63)
            elseif id<0 then glyph(b,34,40,40,41)
            else text(b,"未装配",40,40,65,17,brown) end
            tap(host,"spell"..i,x,819,80,80,function()
                if s then c.opt.notify(s.name.."　"..s.level.."级解锁")
                else c.opt.notify(id<0 and "该神通位尚未解锁" or "未装配神通") end
            end,b)
        end
    end
    show(false)
end
local function baseProfile(c,p,d)
    local v=d.loadout
    landscape(p,360,316,592,318)
    rect(p,360,190,586,63,{39,85,99,192},nil,12)
    ui.portrait(p,107,190,27,d)
    left(p,ui.nameOf(d),145,188,126,23,cream,true)
    text(p,v.level.."级",301,189,56,18,cream,true)
    ui.title(p,titles[d.title],395,190)
    glyph(p,12,486,191,32)
    text(p,ui.amount(d.power),565,188,123,24,gold,true)
    ui.face(p,d,327,314,220)
    rect(p,155,253,159,33,green,cream,22)
    text(p,d.self and "当前阵容" or "防守阵容",155,252,153,19,cream)
    rect(p,360,445,590,59,{64,37,30,242},nil,12)
    local stats=d.battle.panel.values
    local exact={}
    for i,t in ipairs({"攻击","防御","生命"}) do
        local x=109+166*(i-1)
        local value=stats[3+i] or stats[tostring(3+i)] or 0
        text(p,t,x,445,57,20,gold)
        text(p,value<100000 and math.floor(value) or ui.amount(value),x+75,445,97,23,cream)
        exact[i]=t.." "..math.floor(value)
    end
    rect(p,617,446,41,41,gold,brown,32)
    glyph(p,36,617,445,27)
    tap(p,"attributes",617,446,51,51,function()c.opt.notify(table.concat(exact,"　"))end)
    gear(c,p,v)
    skills(c,p,v)
end
local categories={"基础","仙侍","器灵","坐骑","铭印"}
local keys={[2]="pets",[3]="spirits",[4]="mount",[5]="marks"}
local counts={0,3,12,5,5}
local function slotLabel(index,i)
    if index==2 then return require("hero_pet_roster").names[i] end
    if index==4 then return i==1 and "出战坐骑" or "骑装 "..(i-1) end
    if index==5 then return i==1 and "核心" or "铭印 "..(i-1) end
    return "第"..i.."位"
end
local function slotText(v)
    local info={}
    if v.level then info[#info+1]=v.level.."级" end
    if v.star then info[#info+1]=v.star.."星" end
    if v.enhance and v.enhance>0 then info[#info+1]="强化+"..v.enhance end
    if v.forge then info[#info+1]="铸造+"..v.forge end
    return table.concat(info,"  ")
end
local function equipmentProfile(c,p,d,index)
    local skin=require("hero_scroll_skin")
    local a=d.loadout.slots and d.loadout.slots[keys[index]]
    local size=counts[index]
    local n=0
    for i=1,size do if a and a[tostring(i)] then n=n+1 end end
    rect(p,360,310,558,202,"#27456D",nil,14)
    text(p,ui.nameOf(d).."  ·  守擂阵容",360,273,513,31,gold,true)
    local status=not a and "该快照未记录"..categories[index].."资料" or
        n==0 and (d.self and "当前" or "对手").."未"..(index==2 and "上阵" or "装配")..categories[index] or
        categories[index].."   "..n.." / "..size
    text(p,status,360,348,514,25,cream)
    for i=1,size do
        local v=a and a[tostring(i)]
        local grid=size==12
        local x=grid and 155+(i-1)%4*136 or 360
        local y=grid and 505+((i-1)//4)*146 or 650+(i-(size+1)/2)*87
        skin.art(p,"js_bg_02",x,y,grid and 118 or 558,grid and 128 or 78)
        local label=slotLabel(index,i)
        text(p,label,grid and x or 161,grid and y+39 or y,110,19,ink)
        if v then
            local name=require("hero_reward_view").describe(v.id).name
            local info=slotText(v)
            D.icon(p,v.id,grid and x or 257,grid and y-24 or y,grid and 58 or 64)
            text(p,name,grid and x or 449,grid and y+14 or y-14,grid and 112 or 298,grid and 17 or 21,ink)
            if not grid then text(p,info,449,y+15,298,18,green) end
            tap(p,"detail_"..index.."_"..i,x,y,grid and 118 or 558,grid and 128 or 78,
                function()c.opt.notify(name.."  "..info)end)
        else
            text(p,a and "空位" or "未同步",grid and x or 397,grid and y-11 or y,112,22,"#536B85")
        end
    end
end
function M.profile(c,p,d)
    local host
    local function selectPage(index)
        if host then host:Destroy() end
        host=put(p,UI.Panel{id="arena_page_"..index,pointerEvents="box-none"},360,640,720,1280)
        if index==1 then baseProfile(c,host,d) else equipmentProfile(c,host,d,index) end
        for i,label in ipairs(categories) do
            local x=124+(i-1)*118
            require("hero_scroll_skin").tab(host,x,930,label,index==i,false,113,56)
            if index~=i then tap(host,"category"..i,x,930,113,60,function()selectPage(i)end) end
        end
        text(host,d.self and "自动使用当前配装守擂" or "仅可查看对手的守擂配装",360,1034,520,21,ink)
    end
    selectPage(1)
end
local function timeText(log)
    if not log.seconds then return log.day or "时间未同步" end
    local s=log.seconds
    return ("%s %02d:%02d:%02d"):format(log.day:sub(6),s//3600,s//60%60,s%60)
end
function M.logs(c,p)
    ui.tickets(p,c.v,157,305,"log_")
    rect(p,360,661,596,642,base,rim,18)
    local data=c.api.logs()
    if #data==0 then text(p,"暂无战报",360,660,400,25,brown);return end
    local body=scroll(c,p,"reports",360,661,580,630,#data*126)
    for i,v in ipairs(data) do
        local y=63+(i-1)*126
        local row=v.opponent
        rect(body,290,y,578,118,paper,rim,13)
        ui.portrait(body,69,y,40,row)
        rect(body,32,y-33,38,38,v.defending and {48,109,121,255} or red,ink,30)
        text(body,v.defending and "守" or "攻",32,y-34,33,21,cream,true)
        left(body,ui.nameOf(row),127,y-32,202,23,ink)
        left(body,row.level and row.level.."级" or "—",127,y,54,18,brown)
        glyph(body,12,191,y,25)
        left(body,ui.amount(row.power),210,y,119,18,ink)
        left(body,timeText(v),127,y+32,205,18,brown)
        tap(body,"log_profile"..i,170,y,329,113,function()ui.action("profile",row)end)
        rect(body,341,y,2,78,{232,203,160,255})
        local color=v.won and green or red
        text(body,v.won and "胜利" or "失败",411,y-31,83,23,color)
        text(body,string.format("%+d",v.delta),508,y-32,104,25,color)
        if v.action=="复仇" then
            local b=ui.buttonFace(body,460,y+22,163,52,"red")
            text(b,"复仇",50,24,70,22,"#9C5920")
            D.icon(b,require("hero_arena_config").rule.ticket,103,24,31)
            text(b,1,127,24,30,21,"#9C5920")
            tap(body,"revenge"..i,460,y+22,163,52,function()ui.submit("revenge",v.uid,v.id)end,b)
        elseif v.action then text(body,v.action,460,y+21,169,21,v.action=="已复仇" and green or brown)
        elseif not v.defending and (v.skipped or (v.count or 1)>1) then
            text(body,((v.count or 1)>1 and "三倍" or "")..(v.skipped and "扫荡" or "挑战"),460,y+21,169,21,brown)
        else
            for _,x in ipairs({428,488}) do rect(body,x,y+19,30,2,rim) end
            Skin.ornament(body,458,y+19,16,16,function(path)
                path({8,1,15,8,8,15,1,8},0xf5dfbf,0xbc8b54,2)
            end)
        end
    end
end

function M.ranking(c,p)
    local Board=require("hero_rank_ui")
    local initial,total=c.api.ranking(0,10)
    landscape(p,360,356,590,298)
    local clip=put(p,UI.Panel{overflow="hidden",borderRadius=20,pointerEvents="box-none"},360,356,590,298)
    for i,x in ipairs({295,101,489}) do
        local row=initial[i]
        local y=i==1 and 171 or 199
        local size=i==1 and 177 or 148
        if row then ui.face(clip,row,x-(i==1 and 16 or 0),y-(i==1 and 87 or 73),size) end
        local bg=({{168,57,42,255},{39,106,117,255},{136,67,24,255}})[i]
        local edge=({gold,{194,241,237,255},{255,198,140,255}})[i]
        rect(clip,x,y+66,190,144,bg,ink,13)
        rect(clip,x,y+65,180,132,{0,0,0,0},edge,9)
        rect(clip,x,y-4,192,7,edge,ink)
        medal(clip,x-60,y+12,i,61)
        text(clip,ui.nameOf(row),x+22,y+16,119,22,cream,true)
        if row then
            ui.title(clip,row.title,x,y+49)
            text(clip,row.score,x,y+80,150,24,edge,true)
            tap(clip,"leader"..i,x,149,188,294,function()ui.action("profile",row)end)
        end
    end
    rect(p,360,779,590,520,Board.header,Board.line,16)
    for i,x in ipairs({126,330,566}) do text(p,({"名次","玩家","积分"})[i],x,545,116,21,Board.ink) end
    text(p,"我的排名",143,1080,113,22,Board.ink)
    text(p,c.v.rank>0 and c.v.rank or "未上榜",245,1080,95,26,red)
    text(p,"我的积分",467,1080,105,22,Board.ink)
    text(p,c.v.score,578,1080,114,28,red)
    if total<=3 then text(p,"暂无更多排名",360,796,390,22,Board.muted);return end
    -- 分页按真实名次对齐，前三名只在台上出现。虚拟行仅保留视口及缓冲区。
    local chunks={[0]=initial}
    local data={}
    for i=4,total do data[i-3]=i end
    local function bind(cell,rank)
        local start=(rank-1)//10*10
        if not chunks[start] then chunks[start]=c.api.ranking(start,10) end
        local row=chunks[start][rank-start]
        if cell.body then cell.body:Destroy() end
        local b=put(cell,UI.Panel{pointerEvents="box-none"},288,54.5,576,109)
        cell.body=b
        if not row then return end
        rect(b,288,54,572,102,Board.rowColor(rank),Board.line,11)
        Skin.ornament(b,55,54,52,52,function(path)
            path({26,1,51,26,26,51,1,26},0xf7e0b8,0xb58043,2)
        end)
        text(b,rank,55,54,45,24)
        ui.portrait(b,152,54,36,row)
        left(b,ui.nameOf(row),209,54,210,23,Board.ink)
        text(b,row.score,493,54,130,26,red)
        tap(b,"row"..rank,288,54,572,102,function()ui.action("profile",row)end)
    end
    local list=UI.VirtualList{id="arena_board",data=data,width=864,height=693,itemHeight=163.5,
        createItem=function()return UI.Panel{width=864,height=163.5,pointerEvents="box-none"}end,
        bindItem=bind,showScrollbar=false,poolBuffer=1}
    put(p,list,360,800,576,462)
    c.opt.setupScroll(list.scrollView_)
end

function M.rewards(c,p,weekly)
    local list,rank=c.api.rewards(weekly)
    local length=0
    for _,row in ipairs(list) do
        row.h=120+80*((#row.grants-1)//5)
        length=length+row.h
    end
    rect(p,360,611,592,829,base,rim,15)
    local body=scroll(c,p,"prizes",360,610,580,816,length)
    local y=0
    local fills={{255,240,196,255},{239,249,246,255},{255,235,216,255}}
    for i,row in ipairs(list) do
        local mid=y+row.h/2
        rect(body,290,mid,576,row.h-5,fills[i] or paper,rim,12)
        if i<=3 then medal(body,70,mid,i,96)
        else text(body,row.first.."-"..row.last,70,mid,127,22) end
        rect(body,139,mid,2,row.h-38,{184,134,70,95})
        for j,item in ipairs(row.grants) do
            D.reward(c.opt.root,body,item,193+(j-1)%5*83,y+60+(j-1)//5*80,75,nil,"arena_prize"..i.."_"..j)
        end
        y=y+row.h
    end
    text(p,weekly and "上周排名" or "昨日排名",133,1061,104,21,brown)
    text(p,rank>0 and rank or "未上榜",233,1061,94,24,red)
    text(p,"距结算",425,1061,87,21,brown)
    local label=text(p,(c.api.clock(weekly)),560,1061,168,24,green)
    local timer=Parts.face(p,0,0,1,1)
    local page,elapsed=c.root,0
    function timer:Update(dt)
        elapsed=elapsed+dt
        if elapsed<1 or page~=c.root then return end
        elapsed=elapsed%1
        local t,date=c.api.clock(weekly)
        if date~=c.v.day then ui.navigate(false) else label:SetText(t) end
    end
    -- 页签伸出纸面下沿，挂在整屏遮罩层以保留完整热区。
    local tabs=put(c.root,UI.Panel{pointerEvents="box-none"},c.opt.sw/3,c.opt.sh/3,720,1280)
    tab(tabs,"weekly",414,1122,149,"每周奖励",weekly,function()ui.navigate("weekly")end)
    tab(tabs,"daily",568,1122,149,"每日奖励",not weekly,function()ui.navigate("daily")end)
end
return M
end
