-- 主城 · 玲珑塔。显示的篇章与可挑战楼层分开，所有修改走资源事务。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local T=require("hero_tower")
local C=T.cfg
local S=require("hero_skill")
local D=require("hero_dialog")
local Skin=require("hero_rift_skin")
local Realm=require("hero_realm_skin")
local Blue=require("hero_scroll_skin")
local Combat=require("hero_rift_combat_ui")
local Reward=require("hero_reward_ui")
local M={}
local c,draw,start,openSlots,prizes,talents
local put=D.put
local green={38,108,73,255}
local Signs=require("hero_tower_signs")
local Clock=require("hero_gear_battle")
local Rank=require("hero_best_rank")("fs_tower_v4","fs_tower_v4_best","登塔荣誉榜",function(v)return v.p.cleared end)
local blue,gold="#244D79","#99501D"
local pick,finish,advance,ranking,confirmExit
local pendingAd
local rules={
    {"连击破盾","每次命中削去一层盾，破盾后伤害提高","回天剑舞能连续命中，普通飞剑也能破盾"},
    {"回春","守将会定时回血，施加创伤可阻止回复","断脉斩和截脉式都能施加创伤"},
    {"蓄力重击","震地诀可打断蓄力，也可以用护盾抵挡","重击或打断后，抓住破绽全力进攻"},
    {"铁壁","铁壁期间直伤降低，用创伤持续进攻","可选透骨无视铁壁"},
    {"雷罚","雷罚按生命上限造成伤害，注意护盾","选避雷可抵挡前两次雷罚的一半伤害"},
    {"封灵","封灵期间灵韵恢复减半","选清心解除封灵，或以聚元补充灵韵"}
}
local function text(p,s,x,y,w,n,col,stroke)
    return D.word(p,s,x,y,w,n*1.6,n*1.25,col or D.ink,stroke)
end
local function light(p,s,x,y,w,n,col)
    return text(p,s,x,y,w,n,col or D.white,"#342126")
end
local function bind(p,id,x,y,w,h,fn,face)
    local owner,root,mask=c,c.root,c.mask
    local b=put(p,UI.Panel{id="tower_"..id,onClick=function()
        if c==owner and c.root==root and c.mask==mask and not c.busy and not c.fighting
            and not Reward.isOpen(c.opt.root) then fn() end
    end},x,y,w,h)
    return Skin.press(c.opt,b,face)
end
local function plate(p,id,title,x,y,w,h,style,fn)
    local face=Skin.face(p,x,y,w,h)
    if id:match("^chapter") then
        Blue.tab(face,w/2,h/2,title,style=="red",style=="locked",w,h)
    else
        local caption=text(face,title,w/2,h/2,w-16,h*.4)
        Blue.paint(face,style=="normal",style=="locked",caption)
    end
    if fn then bind(p,id,x,y,w,h+8,fn,face) end
end
local function dot(p,x,y)
    put(p,UI.Panel{backgroundImage=GD.cfg.assets.ui_red_dot,backgroundFit="contain",pointerEvents="none"},x,y,23,23)
end
local function dismiss()
    if c and c.mask then c.mask:Destroy();c.mask=nil end
end
local function modal(title,h,onCancel)
    dismiss()
    local cancel=onCancel or dismiss
    c.mask=put(c.root,UI.Panel{id="tower_mask",backgroundColor={10,9,15,165},onClick=cancel},
        c.width/2,c.height/2,c.width,c.height)
    local p=Blue.floatingCard(c.mask,c.width/2,c.centerY,646,h,nil,title,"tower_cancel",cancel,c.opt.bindPressFeedback)
    return p
end
function M.active() return c~=nil end
function M.close()
    if not c or c.busy or c.retrying then return end
    if c.v.p.run then confirmExit(true);return end
    local old=c
    c=nil
    old.root:Destroy()
    if old.opt.onClose then old.opt.onClose() end
    old.game.RefreshHeroHome()
end

local function emblem(p,icon,x,y,size,q)
    Skin.glyph(p,q or 42,x,y,size)
    Skin.glyph(p,icon,x,y,size*.8)
end
local function art(p,img,x,y,n)
    put(p,UI.Panel{backgroundImage=img,backgroundFit="contain",pointerEvents="none"},x,y,n,n)
end
local function box(p,x,y,w,h,color,border)
    put(p,UI.Panel{backgroundColor=color,borderRadius=16,borderWidth=border and 3 or 0,
        borderColor=border,pointerEvents="none"},x,y,w,h)
end
local function lines(p,s,x,y,w,n,col)
    local list,word,width={}, "",0
    local function push(token,u)
        if width>0 and (width+u)*n>w then
            list[#list+1]=word
            word,width="",0
        end
        word,width=word..token,width+u
    end
    local number=""
    for _,code in utf8.codes(s) do
        local ch=utf8.char(code)
        if ch:match("[%d%%%.]") then number=number..ch
        else
            if #number>0 then push(number,#number*.58);number="" end
            if ch=="。" or ch=="，" or ch=="、" then
                word=word..ch
                if ch=="。" and width*n>w*.32 then
                    list[#list+1]=word
                    word,width="",0
                else width=width+1 end
            elseif ch~=" " or width>0 then push(ch,code<128 and .58 or 1) end
        end
    end
    if #number>0 then push(number,#number*.58) end
    if #word>0 then list[#list+1]=word end
    local gap=math.min(n*1.42,82/math.max(1,#list-1))
    for i,line in ipairs(list) do text(p,line,x,y+(i-(#list+1)/2)*gap,w,n,col or blue) end
end
local function sheet(title,h)
    dismiss()
    c.mask=put(c.root,UI.Panel{id="tower_mask",backgroundColor={8,22,45,185},onClick=function()end},
        c.width/2,c.height/2,c.width,c.height)
    return Blue.titledCard(c.mask,c.width/2,c.centerY,662,h,nil,title,"tower_cancel",dismiss,70,c.opt.bindPressFeedback)
end
local function fail(reason)
    draw()
    c.opt.notify((tostring(reason):gsub("^.-:%d+: ","")),"warning")
end
local function commit(req,reopen)
    c.busy=true
    local ok,receipt=Clock.change(req)
    if not ok or receipt.duplicate then
        if req.op=="fight" or req.op=="exit" then
            c.busy=false
            c.retrying=true
            local page=modal("进度未保存",300,function()end)
            text(page,"请重试保存，成功后再继续",323,95,550,24)
            plate(page,"retrySave","重试保存",323,202,210,68,"red",function()commit(req,reopen)end)
            return
        end
        fail(ok and "请求已处理" or receipt);return
    end
    c.retrying=nil
    draw()
    c.game.RefreshTasks()
    c.game.RefreshHeroHome()
    if req.op=="claim" then Reward.enqueue(c.opt.root,true,receipt,false,"登塔奖励") end
    if reopen then reopen() end
end
local function help()
    local h=C.openingHpPct
    require("hero_help_ui").show(c.opt,646,function(height)return modal("玲珑塔说明",height)end,{
        {"逐层登塔","三篇各 350 层，前篇通过 100 层开启下一篇。","每层限时 60 秒，战败从该层重新挑战。",
            ("开局前四场守将生命依次为 %d%%、%d%%、%d%%、%d%%。"):format(h[1],h[2],h[3],h[4]),
            "每日免费一次，另可看两次视频各加一次。","次数三篇共用，零点刷新，续局不扣次数。"},
        {"每日难度",("三篇合计每天前 %d 层按基础难度挑战。"):format(C.dailyBase),
            ("之后每层守将攻击和生命再提高 %d%%，逐层相乘，最多叠加 %d 次。"):format(C.dailyStepPct,C.dailyMaxStacks),
            "重开或换篇保留当日增幅，零点清除。每天通关层数不限。"},
        {"灵签与天赋","前五场各选一次，之后每五场再选一次，最多十次。","灵签持续至战败、离塔或本篇通顶。",
            "主线每过五章得一点，已点天赋永久保留。","主修影响联动补全，辅修提高本系出现机会。","主修第 3 节可设心愿，前三选至少出现一次。"},
        {"塔内养成","沿用境界、限级装备、神通、符文和参战灵宠。","每层首通自动发奖，每十层可领登塔礼。"}
    },{floating=true,footer=65})
end
prizes=function()
    local v=c.v
    local ch=v.ch.id
    local p=modal("登塔礼",705)
    local keys=T.available(v.p,ch)
    local n=v.p.floors[ch]
    local first=math.min(31,math.max(1,n//10-1))
    text(p,v.ch.name.."篇  ·  已通关 "..n.." 层",323,66,565,26,blue)
    for i=first,first+4 do
        local y=143+90*(i-first)
        local a=C.awards[(ch-1)*35+i]
        Blue.art(p,"js_bg_02",323,y,588,85)
        text(p,"第 "..a.floor.." 层",121,y,158,23,blue)
        for j,row in ipairs(T.rows(a.bonus)) do D.reward(c.opt.root,p,row,218+81*(j-1),y,65) end
        local state=v.p.claimed[tostring(a.id)] and "已领取" or n>=a.floor and "可领取" or "未达成"
        text(p,state,492,y,146,22,state=="可领取" and green or blue)
    end
    text(p,"每 50 层加奖已计入当档  ·  本篇可领 "..#keys.." 档",323,575,605,21,blue)
    plate(p,"claim","领取本篇奖励",323,637,256,64,#keys>0 and "red" or "locked",#keys>0 and function()commit(T.request(v,"claim"))end)
end
local function set(op,i,id,after)
    local req=T.request(c.v,op)
    req.index,req.id=i,id
    commit(req,after)
end
local function wishes()
    local a=c.v.p
    if Signs.rank(a,a.main)<3 then c.opt.notify("先点亮主修第 3 节");return end
    local p=modal("心愿签",682,function()talents(a.main)end)
    for j=1,4 do
        local id=a.main*4-4+j
        local card,y=C.cards[id],137+116*(j-1)
        Blue.art(p,"js_bg_02",323,y,599,110)
        emblem(p,card.icon,86,y,76,card.node==5 and 44 or 42)
        text(p,card.name,293,y-28,308,24,gold)
        lines(p,card.desc,295,y+16,308,18)
        plate(p,"wish"..j,a.wish==id and "取消" or "许愿",533,y,116,55,"normal",function()
            local target=id
            if a.wish==id then target=nil end
            set("wish",nil,target,talents)
        end)
    end
    text(p,"前两选提高心愿签权重，没拿到则第三选必出",323,600,590,21,green)
end
talents=function(index,node)
    local v=c.v
    local a=v.p
    local i=index or a.main
    local rank=a.points[tostring(i)] or 0
    local k=node or math.min(6,rank+1)
    local p=sheet("玲珑塔天赋",1136)
    text(p,"选择流派",103,106,169,25,blue)
    text(p,"可用天赋点  "..v.free,516,106,222,23,gold)
    for j,s in ipairs(C.schools) do
        local x,y=91+(j-1)%5*120,185+(j-1)//5*128
        local main,aux=j==a.main,j==a.aux
        if i==j then box(p,x,y+15,110,123,"#FFF4CE","#EBA93A") end
        emblem(p,s.icon,x,y,80,main and 44 or aux and 43 or 42)
        if main or aux then
            box(p,x+20,y-27,62,30,main and "#A9541E" or "#3F79AF")
            text(p,main and "主修" or "辅修",x+20,y-27,64,18,D.white)
        end
        text(p,s.name,x,y+54,104,22,i==j and gold or blue)
        bind(p,"school"..j,x,y+14,112,121,function()talents(j)end)
    end
    local school=C.schools[i]
    local primary,secondary=i==a.main,i==a.aux
    text(p,school.name.."  ·  "..(primary and "主修" or secondary and "辅修" or "未启用"),331,436,430,28,blue)
    local paid=0
    for j=1,rank do paid=paid+C.costs[j] end
    text(p,"已投入 "..paid.." 点    "..(primary and "联动补全概率 "..C.linkRates[rank+1].."%" or
        secondary and "未补全时辅修概率 "..C.auxRates[rank+1].."%" or "设为主修或辅修后生效"),331,486,580,22,blue)
    box(p,331,574,490,7,"#92B9D6")
    if rank>1 then box(p,86+49*(rank-1),574,(rank-1)*98,6,"#E7AD45") end
    local title,desc,icon
    for j=1,6 do
        local card=C.cards[(i-1)*4+({1,2,4,3,4,1})[j]]
        local label=j==6 and school.title or j==5 and "稀有强化" or card.name
        local glyph=j==6 and school.icon or card.icon
        local x=86+(j-1)*98
        if k==j then
            title,icon=label,glyph
            desc=j==6 and school.desc or j==3 and "解锁"..card.name.."。"..card.desc or card.desc..card.plus
            box(p,x,574,90,90,"#FFF4CE","#EB9829")
        end
        emblem(p,glyph,x,574,78,j<=rank and 44 or j==3 and 43 or 42)
        if j<=rank then Skin.glyph(p,45,x+26,598,28) end
        text(p,label,x,639,94,20,k==j and gold or blue)
        bind(p,"node"..j,x,587,95,134,function()talents(i,j)end)
    end
    Blue.art(p,"jb_bg_01",331,760,595,176)
    emblem(p,icon,92,756,84,44)
    text(p,title.."  ·  "..(k==6 and "绝技" or k==3 and "稀有签" or "灵签强化"),380,710,432,24,blue)
    lines(p,desc,379,782,444,20)
    Blue.art(p,"bb_bg_01",331,910,590,91)
    local wish=a.wish and C.cards[a.wish]
    emblem(p,wish and wish.icon or C.schools[a.main].icon,89,910,62)
    text(p,"心愿签   "..(wish and wish.name or Signs.rank(a,a.main)>=3 and "未选择" or "主修第 3 节解锁"),256,910,282,20,blue)
    plate(p,"wish","更换心愿",530,910,155,55,"normal",wishes)
    local function assign(role) set(role,i,nil,function()talents(i)end) end
    if primary or secondary then
        plate(p,"swap",primary and "设为辅修" or "设为主修",182,1018,232,66,"normal",function()assign(primary and "aux" or "main")end)
    else
        plate(p,"main","主修",115,1018,117,62,"normal",function()assign("main")end)
        plate(p,"aux","辅修",249,1018,117,62,"normal",function()assign("aux")end)
    end
    local enabled=k==rank+1 and v.free>=C.costs[k]
    local label=k<=rank and "已点亮" or k>rank+1 and "请先点亮前置" or "点亮  ·  "..C.costs[k].." 点"
    plate(p,"upgrade",label,475,1018,239,70,enabled and "red" or "locked",enabled and function()
        set("upgrade",i,nil,function()talents(i)end)
    end)
    text(p,"主线每通关 5 章获得 1 点天赋点  ·  永久保留",331,1089,596,20,blue)
end
openSlots=function(draft)
    local p=modal("出战神通",858)
    local v=c.v
    if not draft then
        draft={}
        for k,id in pairs(v.slots) do draft[k]=id end
    end
    local rule=rules[v.f.phases[1]]
    text(p,rule[1].." · "..rule[2],323,79,540,23,green)
    text(p,rule[3],323,115,544,21)
    for i,group in ipairs(S.cfg.groups) do
        local y=191+(i-1)*119
        local key=tostring(i)
        Blue.art(p,"js_bg_02",323,y,600,111)
        text(p,group.name,91,y,85,23)
        local j=0
        for _,s in ipairs(S.cfg.active) do
            if s.slot==i then
                local x=203+153*j
                j=j+1
                local on=draft[key]==s.id
                local open=s.level<=c.st.actor.level
                Skin.glyph(p,40+group.quality,x,y-14,72)
                Skin.glyph(p,s.icon,x,y-14,57,not open and {105,105,105,255} or nil)
                -- 与神通页共用图集第 45 帧，角标不拦截技能点击。
                if on then Skin.glyph(p,45,x+31,y-45,28) end
                text(p,s.name..(open and "" or " "..s.level.."级"),x,y+38,148,19,on and green or D.ink)
                bind(p,"skill"..s.id,x,y,140,110,function()
                    if not open then c.opt.notify("玩家达到 "..s.level.." 级解锁");return end
                    if on and i~=1 then draft[key]=nil else draft[key]=s.id end
                    openSlots(draft)
                end)
            end
        end
    end
    text(p,"点选神通再保存，关闭取消。跟随主线会清除塔内方案。",323,743,552,20)
    plate(p,"follow","跟随主线",210,799,189,60,"normal",function()commit(T.request(v,"follow")) end)
    plate(p,"save","保存方案",437,799,189,60,"red",function()
        local req=T.request(v,"slots")
        req.slots=draft
        commit(req)
    end)
end

local rankIcon="atlas:common:image__fengshen_ui__nav_rank_normal"
local function rankPage(rows,page)
    local v=c.v
    local p=sheet("登塔荣誉榜",1078)
    art(p,rankIcon,109,132,79)
    text(p,"三篇最高通关层数之和",353,113,396,25,blue)
    text(p,"历史总榜  ·  同分并列  ·  仅展示荣誉",368,153,460,20,blue)
    box(p,331,221,584,54,"#BCDFF2")
    for i,k in ipairs({"名次","玩家","总层数"}) do text(p,k,({106,306,534})[i],221,162,22,blue) end
    local my,place
    local last=math.max(1,math.ceil(#(rows or {})/8))
    for i,row in ipairs(rows or {}) do
        if i==1 or rows[i-1].layer~=row.layer then place=i end
        if row.self then my=place end
        local j=i-(page-1)*8
        if j>=1 and j<=8 then
            local y=294+(j-1)*69
            box(p,331,y,584,63,({"#FFE3A4","#D7E5F6","#F6D2B6"})[place] or (j%2==0 and "#F4FAFD" or "#DFEDF7"))
            local medal=({"diyi","dier","disan"})[place]
            if medal then art(p,"atlas:common:image__ui_common_"..medal,106,y,53)
            else text(p,tostring(place),106,y,110,24,blue) end
            local name=row.name or (row.self and "我" or "道友")
            local top=row.layer==#C.floors
            local offset=utf8.offset(name,top and 8 or 11)
            if offset then name=name:sub(1,offset-1).."…" end
            text(p,name,top and 265 or 306,y,270,23,place==1 and gold or blue)
            if top then text(p,"登顶",422,y,73,19,gold) end
            text(p,tostring(row.layer),534,y,155,25,blue)
        end
    end
    if not rows or #rows==0 then
        text(p,rows and "暂无登塔记录" or "等待同步  ·  仅显示本人记录",331,488,545,24,blue)
    elseif last>1 then
        if page>1 then plate(p,"prev","上一页",165,857,137,54,"normal",function()rankPage(rows,page-1)end) end
        text(p,page.." / "..last,331,857,143,21,blue)
        if page<last then plate(p,"next","下一页",497,857,137,54,"normal",function()rankPage(rows,page+1)end) end
    end
    box(p,331,939,584,72,"#3279B4")
    text(p,my and "我的排名  "..my or rows and "未进入前 50 条" or "我的记录",235,939,346,24,D.white)
    text(p,v.p.cleared.." 层",519,939,170,25,D.white)
    local function detail()
        local a={}
        for i,ch in ipairs(C.chapters) do a[i]=ch.name..((i==1 or v.p.floors[i-1]>=ch.unlock) and " "..v.p.floors[i].." 层" or "未开启") end
        return table.concat(a,"    ")
    end
    text(p,detail(),331,1017,604,21,blue)
    bind(p,"self",331,939,584,72,function()c.opt.notify(detail())end)
end
ranking=function()
    rankPage(nil,1)
    local owner,mask=c,c.mask
    Rank.list(c.v,function(rows)
        if c==owner and c.mask==mask and rows then rankPage(rows,1) end
    end)
end
local function matches(held,id)
    local list={}
    for _,l in ipairs(C.links) do
        if id==l.left and held[l.right] or id==l.right and held[l.left] then list[#list+1]=l end
    end
    return list
end
pick=function(selected,which)
    local v=c.v
    local a=v.p
    local run=a.run
    local held=Signs.held(run.hand)
    dismiss()
    c.mask=put(c.root,UI.Panel{id="tower_mask",backgroundColor={6,24,49,193},onClick=function()end},
        c.width/2,c.height/2,c.width,c.height)
    local p=put(c.mask,UI.Panel{},c.width/2,c.centerY,720,1280)
    Realm.titlePlate(p,"灵签三选一",360,93,328,38)
    light(p,v.ch.name.."篇  ·  第 "..v.f.floor.." 层     第 "..(#run.hand+1).." / 10 次",360,171,614,25)
    selected=selected or (#matches(held,run.offer[3])>0 and 3 or 1)
    for i,id in ipairs(run.offer) do
        local card=C.cards[id]
        local y=308+(i-1)*197
        local on=i==selected
        local links=matches(held,id)
        local tag=id>=47 and "通用补位" or id>40 and "应对 · "..Signs.names[id-40]
            or #links>0 and "联动补全" or (card.school==a.main and "主修" or card.school==a.aux and "辅修" or "奇遇").." · "..C.schools[card.school].name
        if on then box(p,360,y,653,190,"#FFDF78","#B67724") end
        box(p,360,y,636,175,"#F1F9FF")
        Blue.art(p,"bb_bg_01",360,y,642,179)
        if on then box(p,360,y,625,162,"#FFF4D5","#E8AD42") end
        emblem(p,card.icon,126,y,117,card.node==5 and 44 or #links>0 and 43 or 42)
        text(p,card.name,321,y-49,228,29,on and gold or blue)
        box(p,550,y-48,159,37,#links>0 and "#0C7A69" or i==2 and "#3377B1" or "#9B591F")
        text(p,tag,550,y-48,155,20,D.white)
        lines(p,card.desc..(Signs.plus(a,id) and card.plus or ""),421,y+23,428,20)
        if on then Skin.glyph(p,45,647,y+61,43) end
        bind(p,"card"..i,360,y,644,184,function()pick(i)end)
    end
    local id=run.offer[selected]
    local links=matches(held,id)
    local l=links[which or 1]
    Blue.art(p,"jb_bg_01",360,922,634,195)
    if l then
        emblem(p,C.cards[l.left].icon,122,875,76)
        D.symbol(p,"slotPlus",178,875,25)
        emblem(p,C.cards[l.right].icon,232,875,76,43)
        text(p,l.name,444,861,310,26,green)
        text(p,#links>1 and "同时激活两组  ·  点击切换" or "选择后立即激活",450,898,328,20,blue)
        lines(p,l.desc,360,961,566,18)
        if #links>1 then bind(p,"link",360,922,634,195,function()pick(selected,which==2 and 1 or 2)end) end
    else
        text(p,"本次已选  "..#run.hand.." / 10",360,876,514,25,blue)
        if #run.hand==0 then
            text(p,"第一张灵签将在本层战斗开始时生效",360,951,568,22,green)
        else
            for j,k in ipairs(run.hand) do emblem(p,C.cards[k].icon,360+(j-(#run.hand+1)/2)*61,955,56) end
        end
    end
    plate(p,"pick","选择"..C.cards[id].name,360,1096,304,80,"red",function()set("pick",selected,id,advance)end)
    light(p,"本次挑战结束后，所有灵签效果消失",360,1181,570,21)
    light(p,"离塔",640,1096,120,23)
    bind(p,"leave",640,1096,119,75,function()confirmExit(false,selected)end)
end
finish=function(reason)
    local v=c.v
    Rank.upload(v)
    local p=modal(reason,427)
    local n=v.p.floors[v.ch.id]
    text(p,v.ch.name.."篇  ·  已通关 "..n.." 层",323,85,580,28,blue)
    text(p,n==C.last and "本篇已登顶" or "下次从第 "..(n+1).." 层重新选签",323,147,585,24,green)
    text(p,"首通奖励已入账，本次灵签已清空",323,207,579,22,blue)
    if n<C.last then text(p,rules[v.f.phases[1]][2],323,256,567,21,blue) end
    plate(p,"return","返回塔前",323,345,242,70,"red",dismiss)
end
confirmExit=function(close,selected,target)
    local r=c.v.p.run
    local function back()
        dismiss()
        if selected then pick(selected) end
    end
    local p=modal("确认离塔",340,back)
    text(p,"已通关层数保留，清空本次 "..#r.hand.." 项灵签",323,90,601,23,blue)
    text(p,"已用次数不退还",323,150,540,22,gold)
    plate(p,"stay","继续挑战",207,252,190,64,"normal",back)
    plate(p,"exit","确认离塔",440,252,190,64,"red",function()
        commit(T.request(c.v,"exit"),function()
            Rank.upload(c.v)
            if close then M.close() elseif target then c.selected=target;draw() end
        end)
    end)
end
advance=function()
    if not c.v.p.run then finish("本篇登顶");return end
    if c.v.p.run.offer then pick();return end
    local owner,v=c,c.v
    local f=v.f
    local run=v.p.run
    local _,pairsOn=Signs.held(run.hand)
    local count=0
    for i=1,#C.links do if pairsOn[i] then count=count+1 end end
    Combat.runWaves(c,T.request(v,"fight"),{
        playerLabel="本次第 "..(f.floor-run.start+1).." 场  ·  灵签 "..#run.hand.."  ·  联动 "..count,
        prefix="tower",title="玲珑塔 · 第 "..f.floor.." 层",label=v.ch.name.."篇",
        guard=f.name..(v.guardPct>100 and " +"..(v.guardPct-100).."%" or ""),objective=f.name,actor={skills={active=v.slots}},
        quitHint="保留首通，退出将清空本次 "..#v.p.run.hand.." 项灵签",
        modal=modal,dismiss=dismiss,fail=fail,
        abandon=function()commit(T.request(v,"exit"),function()finish("已离塔")end)end,
        commit=function(req)commit(req,advance)end,
        defeat=function(r)commit(T.request(v,"exit"),function()finish(r.reason=="超时" and "挑战超时" or "挑战失败")end)end,
        valid=function()return c==owner and c.v==v end,
        fight=function(play)return T.fight(owner.st,GD.main.pets,play)end,
    })
end
local function video()
    local owner,v,main=c,c.v,GD.main
    local function redeem()
        commit(pendingAd.req,function()pendingAd=nil;draw();c.opt.notify("挑战次数 +1")end)
    end
    if pendingAd and pendingAd.main==main and pendingAd.req.rev==v.p.rev and pendingAd.day==Clock.day() then redeem();return end
    c.busy=true
    c.game.gameShowAd(function(ok,why)
        if c~=owner or main~=GD.main then return end
        c.busy=false
        if not ok then c.opt.notify(why or "视频未完成");return end
        local day=Clock.day()
        pendingAd={main=main,req=T.video(v,day),day=day}
        redeem()
    end,"tower")
end
start=function()
    local v=c.v
    if v.p.run then advance();return end
    local free,extra,left=T.quota(v.p,Clock.day())
    if free+extra>0 then commit(T.request(v,"begin"),advance)
    elseif left>0 then video() end
end
draw=function()
    if c.root then c.root:Destroy() end
    c.mask,c.fighting,c.busy=nil,false,false
    c.st=require("hero_resource_save").read(GD.main)
    c.v=T.view(c.st,c.selected)
    local v,w,h=c.v,c.width,c.height
    local f=v.f
    local root=put(c.opt.root,UI.Panel{id="tower_page",zIndex=580,coversScreen=true,onClick=function()end,
        backgroundColor={31,101,109,255},overflow="hidden"},w/2,h/2,w,h)
    c.root=root
    local p=put(root,UI.Panel{pointerEvents="box-none"},w/2,h/2,720,h)
    local artW=math.max(w,h*9/16)
    put(p,UI.Panel{backgroundImage=T.art,backgroundFit="fill",pointerEvents="none"},360,h/2,artW,artW*16/9)
    local safe=Combat.safeTop(c)
    local y=math.max(57,safe+36)
    Realm.titlePlate(p,"玲珑塔",360,y)
    local info=Skin.face(p,654,y,54,56)
    D.symbol(info,"help",27,28,48)
    bind(p,"help",654,y,75,75,help,info)
    for i,ch in ipairs(C.chapters) do
        local x=360+(i-2)*213
        local locked=i>1 and v.p.floors[i-1]<ch.unlock
        plate(p,"chapter"..i,ch.name.."篇",x,y+79,193,65,i==v.ch.id and "red" or locked and "locked" or "normal",function()
            if v.p.run and i~=v.ch.id then confirmExit(false,nil,i);return end
            c.selected=i;draw()
        end)
    end
    c.selected=v.ch.id
    local a=v.p
    local n=a.floors[v.ch.id]
    Blue.art(p,"jb_bg_01",125,y+213,188,146)
    text(p,n==C.last and "已首通" or "首通奖励",125,y+173,168,22,blue)
    for j,row in ipairs(T.rows(f.drops)) do
        D.reward(c.opt.root,p,row,85+80*(j-1),y+234,68,nil,"tower_reward"..j)
    end
    Blue.art(p,"jb_bg_01",595,y+189,188,100)
    text(p,"本篇已通关",595,y+170,164,21,blue)
    text(p,n.." / "..C.last.." 层",595,y+209,172,25,gold)
    local function shortcut(id,label,img,offset,fn)
        art(p,img,644,y+offset,75)
        light(p,label,644,y+offset+47,127,22)
        bind(p,id,644,y+offset+16,119,119,fn)
    end
    shortcut("rank","荣誉榜",rankIcon,313,ranking)
    shortcut("prizes","登塔礼","atlas:hero_rewards_extra:item_152",437,prizes)
    if #T.available(a,v.ch.id)>0 then dot(p,676,y+413) end
    local bottom=h-c.bottom
    local feet=bottom-470
    local function model(tier,spine,x,size)
        local m=c.game.CreateCombatPreview(tier,1,1,1,spine)
        put(p,m,x,feet-size/2,size,size)
    end
    model("player",nil,156,229)
    model("boss",f.spine,555,269)
    light(p,"金吒",159,feet+17,227,23)
    light(p,f.name,553,feet+17,244,23)
    local base=bottom-406
    Blue.art(p,"qc_bg_02",360,base+(h-base)/2,720,h-base)
    local boost=v.playable and v.guardPct>100 and "  ·  攻击、生命 +"..(v.guardPct-100).."%" or ""
    text(p,v.ch.name.."篇  ·  第 "..f.floor.." 层"..boost,360,base+44,604,29,blue)
    local tip=rules[f.phases[1]][2]
    if f.phases[2]>0 then
        local function phase(i)
            local k=f.phases[i]
            return k and k>0 and Signs.names[k] or ""
        end
        if f.chapter==3 then
            tip=phase(1)..(phase(3)~="" and "＋"..phase(3) or "").."  →  半血转为"..phase(2)..(phase(4)~="" and "＋"..phase(4) or "")
        else tip=phase(1)..(f.chapter==2 and " → " or "＋")..phase(2)..(phase(3)~="" and " → "..phase(3) or "") end
    end
    if not v.playable then tip=n==C.last and "本篇已通关，可在登塔礼查看奖励" or "前篇通关第 "..v.ch.unlock.." 层后开启" end
    text(p,tip,360,base+94,647,22,blue)
    Blue.art(p,"js_bg_02",360,base+171,650,91)
    local wish=a.wish and C.cards[a.wish]
    for i,s in ipairs({C.schools[a.main],C.schools[a.aux],wish or {icon=1,name="未选择"}}) do
        local x=95+(i-1)*211
        emblem(p,s.icon,x,base+171,67,45-i)
        text(p,({"主修","辅修","心愿"})[i],x+94,base+153,118,18,blue)
        text(p,s.name,x+94,base+184,118,24,i==3 and gold or blue)
    end
    local free,extra,left=T.quota(a,Clock.day())
    local hasAd=free+extra==0 and left>0
    local retry=pendingAd and pendingAd.main==GD.main and pendingAd.req.rev==a.rev and pendingAd.day==Clock.day()
    local title=a.run and "继续挑战" or not v.playable and (n==C.last and "本篇登顶" or "尚未开启")
        or free+extra>0 and "挑战第 "..f.floor.." 层" or hasAd and (retry and "补领挑战次数" or "看视频加 1 次") or "今日已用完"
    local can=a.run or v.playable and free+extra+left>0
    plate(p,"points","天赋",119,base+270,154,65,a.run and "locked" or "normal",not a.run and function()talents()end)
    if not a.run then
        for j=1,#C.schools do
            local cost=C.costs[(a.points[tostring(j)] or 0)+1]
            if cost and cost<=v.free then dot(p,182,base+245);break end
        end
    end
    plate(p,"start",title,360,base+270,282,80,can and "red" or "locked",can and start)
    plate(p,"slots","神通",601,base+270,154,65,a.run and "locked" or "normal",not a.run and function()openSlots()end)
    require("hero_fullscreen").back(p,c.opt,"tower_back",M.close,bottom-50)
    text(p,"今日已过 "..v.today.." 层  ·  免费 "..free.." / 1"..(extra>0 and "  ·  额外 "..extra.." 次" or ""),360,bottom-68,525,22,green)
    text(p,a.run and "本次已选 "..#a.run.hand.." 项灵签，续局不扣次数" or "看视频可额外挑战 "..left.." 次",360,bottom-30,530,20,blue)
    local elapsed=0
    local today=Clock.day()
    function root:Update(dt)
        elapsed=elapsed+dt
        if elapsed>=1 and c and c.root==root and not c.busy and not c.fighting and not c.mask then
            elapsed=0
            if safe~=Combat.safeTop(c) or today~=Clock.day() then draw() end
        end
    end
end
function M.open(opt,game)
    if c then return end
    if not T.unlocked(GD.main.heroResources) then opt.notify(T.hint());return end
    Skin.prefetch()
    local w,h=opt.sw/1.5,opt.sh/1.5
    local bottom=(opt.bottomInset or 0)/1.5
    c={game=game,opt=opt,width=w,height=h,bottom=bottom,centerY=(h-bottom+(opt.topInset or 0)/1.5)/2}
    draw()
end
return M
