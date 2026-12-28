-- 专精与重构。主副件仅记录实例号，筛选或关闭不会改变物品。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local M=require("hero_rift_marks")
local data=require("hero_marks_config")
local A=require("hero_attributes")
local P={}
local function percent(n) return string.format("%g%%",n/100) end
function P.mastery(u)
    local s,r,p,t,go=u.s,u.r,u.p,u.text,u.go
    local steps=r.masterySteps or 0
    local slot,level=steps%5,steps//5
    local row=data.mastery[slot+1]
    local balance=u.balance(row.item)
    local target,cost=M.masteryPlan(r,balance)
    local available=M.masteryOpen(u.st)
    local extra=u.H-1280
    local function gate(fn)
        return function()
            if available then fn() else u.notify("请先完成主线任务开启铭印专精") end
        end
    end
    u.tool(p,555,"总加成",13)
    u.tap(p,"mark_summary",555,48,90,92,go("popup","summary"))
    local h=583+math.min(0,extra)
    u.image(p,"tree",360,380+extra/2,474,h)
    local box=D.put(p,UI.Panel{pointerEvents="box-none"},360,929+extra,672,497)
    u.art(box,"qc_bg_02",336,248,672,497)
    u.head(box,"铭印专精技能",336,32,610)
    for i=1,5 do
        local x=96+(i-1)*120
        local cur,nxt=M.buff(r,i),M.buff(r,i,true)
        local can=nxt and level>=nxt.limit
        local f=require("hero_art").frame("helmet",i+1)
        f.pointerEvents="none"
        D.put(box,UI.Panel(f),x,106,82,82)
        F.glyph(box,({1,13,15,14,11})[i],x,106,66)
        if not cur and not can then F.glyph(box,35,x+32,136,30) end
        if can and available then u.dot(box,x+36,71) end
        local name=cur and cur.level.."级" or nxt.limit.."级可激活"
        t(box,can and (cur and "可升级" or "可激活") or name,x,169,114,16,can and u.jade or u.brown)
        u.tap(box,"mark_skill_"..i,x,121,112,128,go("popup",i))
    end
    u.art(box,"js_bg_02",336,247,611,101)
    D.rect(box,336,245,582,1,"#92B9D6")
    t(box,u.positions[slot],98,220,96,20,u.brown)
    t(box,"当前 "..level.." 级",268,220,180,20)
    t(box,"下一级 "..(level+1).." 级",512,220,200,20,u.jade)
    t(box,A.definition(row.stat).nameCN,98,270,112,21)
    t(box,percent(level*row.scale),268,270,180,22)
    t(box,percent((level+1)*row.scale),512,270,180,22,u.jade)
    for _,y in ipairs({220,270}) do t(box,"->",386,y,52,26,u.brown) end
    t(box,"熟练度",89,332,108,21,u.brown)
    u.meter(box,384,332,480,balance,cost)
    require("hero_item_access_ui").hit(box,row.item,384,332,480,42,cost)
    u.btn(box,"mastery_up",target>steps+1 and "升级 "..(target-steps).." 次" or "升级",336,400,206,true,gate(function()
        if balance<cost then return require("hero_item_access_ui").show(row.item,cost) end
        u.commit{op="upgradeMastery",previous=steps,target=target}
    end))
    u.btn(box,"mastery_quick","一键升级",539,400,140,r.quickMastery==1,gate(function()
        u.commit{op="quickMastery",previous=r.quickMastery or 0}
    end))
    t(box,"升级传说、神话铭印或重构铭印可提升熟练度",336,461,610,20,u.brown)
    if s.popup=="summary" then u.summary("专精总加成",M.masteryAttrs(r))
    elseif s.popup=="help" then
        u.help({{"铭印专精","升级传说和神话铭印，每消耗 1 甘露获得 "..data.rule[1].gain.." 熟练度。",
            "依次提升核心、控制、强化、精通和掌控。五个部位全部提升后，专精等级提高一级。",
            "达到技能要求后点选技能激活。专精加成在更换铭印后保留。"}})
    elseif type(s.popup)=="number" then
        local i=s.popup
        local cur,nxt=M.buff(r,i),M.buff(r,i,true)
        local b=nxt or cur
        local panel=u.modal(b.nameCN:gsub("刻印","铭印"),536,446,go("popup"))
        u.head(panel,"当前专精 "..level.." 级",268,116,436)
        t(panel,nxt and ("专精 "..b.limit.." 级可"..(cur and "升级" or "激活")) or "技能已满级",268,171,430,21)
        for k,a in ipairs(b.attrs) do
            t(panel,A.definition(a[1]).nameCN,164,193+k*55,228,20,u.brown)
            t(panel,percent(cur and cur.attrs[k][2] or 0)..(nxt and " -> "..percent(a[2]) or ""),370,193+k*55,196,20,u.jade)
        end
        if nxt then u.btn(panel,"learn",cur and "升级" or "激活",268,380,190,level>=b.limit,gate(function()
            u.commit({op="learnMastery",group=i,id=b.id},function() s.popup=nil end)
        end)) end
    end
end

function P.layout(h)
    local tight,extra=math.max(0,1280-h)/200,math.max(0,h-1280)
    local function round(x) return math.floor(x+.5) end
    local top=367-round(tight*16)+round(extra*.1)
    local action=h-269+round(tight*78)
    local cost=action-74+round(tight*14)
    local note=cost-51+round(tight*6)
    local bottom=note-33+round(tight*8)-round(extra*.1)
    return top,bottom,action,cost,note,h-158+round(tight*35)
end
local function rank(u)
    local p=u.modal("融合等级",610,972,u.go("popup"))
    local t=u.text
    t(p,"消耗铭印融合石可提升融合等级",305,119,476,22,u.brown)
    t(p,"1 级",91,169,92,23)
    u.meter(p,359,169,402,0,data.fusion[1].need)
    u.head(p,"融合等级                    效果加成",305,239,536)
    for i,row in ipairs(data.fusion) do
        local y=317+(i-1)*96
        if i==1 then u.art(p,"bb_bg_01",305,y,534,90)
        else D.rect(p,305,y-48,530,1,"#9FC4E3") end
        t(p,"等级 "..i,117,y,136,21,i==1 and u.jade or u.brown)
        for j,v in ipairs({row.normal,row.mythic}) do
            t(p,(j==1 and "普通" or "神话").."词条成功率",310,y-54+36*j,201,20)
            t(p,"+"..percent(v),490,y-54+36*j,112,21,j==1 and u.jade or "#A54A23")
        end
    end
    t(p,"融合基础成功率受融合等级影响",305,907,485,19,u.brown)
end
local function help(u)
    u.help({{"铭印置换","两枚强化满级的神话铭印可以互换全部随机属性。铭印品质、元素共鸣和铭印技能保持不变。每次置换获得专精经验。"},
        {"铭印融合","选择当季强化满级的神话主铭印，保留其元素共鸣、强化等级和铭印技能。",
        "选择将被消耗的满级神话副铭印及其中一条随机属性。成功时该属性随机替换主铭印的一条属性。普通词条比神话词条更容易融合成功。",
        "融合消耗融合石，核心部位消耗更多。消耗融合石可提高融合等级，提升成功率。",
        "副铭印消耗后不返还强化甘露。每次融合获得铭印专精经验。"}})
end
function P.rebuild(u)
    local s,r,p,t,go=u.s,u.r,u.p,u.text,u.go
    local top,bottom,action,cost,note,sub=P.layout(u.H)
    local mid=(top+bottom)/2-7
    local fusion=s.fusion
    local first,second=M.find(r,s.first),M.find(r,s.second)
    local function choose(which)
        s.pick=which
        s.pickOffset=nil
        s.pickFilter={}
        u.refresh()
    end
    local function chip(key,x)
        u.art(p,"bb_bg_01",x,132,174,48)
        u.image(p,key,x-60,132,43,43)
        t(p,"—",x,132,77,20)
        D.symbol(p,"plus",x+61,132,25)
        u.tap(p,"mark_"..key,x,132,174,54,function() u.notify("暂未开放获取途径") end)
    end
    chip(fusion and "fusion_stone" or "swap_sand",120)
    if fusion then
        chip("swap_sand",311)
        u.image(p,"sun_seat",87,237,84,86)
        t(p,"1级",87,237,60,18,u.brown)
        u.progress(p,87,285,83,9,0)
        D.word(p,"融合等级",87,309,112,32,23,u.white,"#204369")
        u.tap(p,"mark_rank",87,259,111,140,go("popup","rank"))
    end
    u.image(p,"altar",360,mid+7,371,bottom-top,{186,155,208,155})
    u.image(p,"sun_seat",360,top-72,214,219)
    if first then u.badge(p,first,360,top-72,94)
    else D.symbol(p,"slotPlus",360,top-72,64) end
    u.tap(p,"mark_pick",360,top-72,192,185,function() choose("first") end)
    if not first then
        if bottom-top>=462 then
            for _,y in ipairs({mid-60,mid+60}) do D.rect(p,360,y,136,2,"#CAA26F") end
        end
        t(p,fusion and "请放入满级" or "请放入需要",360,mid-20,180,22,u.brown)
        t(p,fusion and "神话主铭印" or "置换属性的铭印",360,mid+18,182,23)
    else
        t(p,data.book[first.id].nameCN,360,mid-31,194,20,u.brown)
        u.btn(p,"second",second and data.book[second.id].nameCN or fusion and "选择副铭印" or "选择另一枚",360,mid+14,190,false,function() choose("second") end,40)
        if fusion and second then
            u.btn(p,"affix",s.affix and u.entry(second.entries[s.affix]) or "选择转移词条",360,cost,288,false,go("popup","affix"))
        end
    end
    if not fusion then
        D.word(p,"置换后，两枚铭印的随机属性将互换",360,note,540,36,26,u.white,"#214369")
        u.image(p,"swap_sand",270,cost,33,38)
        D.word(p,"—  /  —",375,cost,187,37,27,u.white,"#214369")
    end
    u.btn(p,"execute",fusion and "融合" or "置换",360,action,222,not first or not second,function()
        if not first then choose("first")
        elseif not second then choose("second")
        elseif fusion and not s.affix then go("popup","affix")()
        else u.notify("暂未开放重构结算") end
    end)
    for i,name in ipairs({"铭印置换","铭印融合"}) do
        local x=245+(i-1)*230
        local active=(i==2)==(fusion==true)
        require("hero_scroll_skin").tab(p,x,sub,name,active,false,226,57)
        u.tap(p,"mark_mode_"..i,x,sub,226,59,function()
            if active then return end
            s.fusion,s.first,s.second,s.affix=i==2,nil,nil,nil
            u.refresh()
        end)
    end
    if s.popup=="help" then help(u)
    elseif s.popup=="rank" then rank(u)
    elseif s.popup=="affix" and second then
        local box=u.modal("选择转移词条",520,160+#second.entries*66,go("popup"))
        for i,v in ipairs(second.entries) do
            u.btn(box,"affix_"..i,u.entry(v),260,117+i*66-45,408,i==s.affix,function()
                s.affix,s.popup=i,nil;u.refresh()
            end)
        end
    end
end
return P
