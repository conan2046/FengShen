-- 专精与重构。主副件仅记录实例号，筛选或关闭不会改变物品。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local M=require("hero_rift_marks")
local data=require("hero_marks_config")
local recipe=data.rebuild[1]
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
    local level,xp,need=M.rank(u.r)
    t(p,level.." 级",91,169,92,23)
    if need>0 then u.meter(p,359,169,402,xp,need)
    else t(p,"已满级",359,169,402,22,u.jade) end
    u.head(p,"融合等级                    效果加成",305,239,536)
    for i,row in ipairs(data.fusion) do
        local y=317+(i-1)*96
        if i==level then u.art(p,"bb_bg_01",305,y,534,90) end
        if i>1 then D.rect(p,305,y-48,530,1,"#9FC4E3") end
        t(p,"等级 "..i,117,y,136,21,i==level and u.jade or u.brown)
        for j,v in ipairs({row.normal,row.mythic}) do
            t(p,(j==1 and "普通" or "神话").."词条成功率",310,y-54+36*j,201,20)
            t(p,"+"..percent(v),490,y-54+36*j,112,21,j==1 and u.jade or "#A54A23")
        end
    end
    t(p,"基础成功率　普通 "..percent(recipe.normalBase).."　神话 "..percent(recipe.mythicBase),305,907,520,19,u.brown)
end
local function help(u)
    u.help({{"铭印置换","两枚强化满级的神话铭印可以互换全部随机属性。铭印品质、元素共鸣和铭印技能保持不变。每次置换获得专精经验。"},
        {"铭印融合","选择当季强化满级的神话主铭印，保留其元素共鸣、强化等级和铭印技能。",
        "选择将被消耗的满级神话副铭印及其中一条随机属性。成功时该属性随机替换主铭印的一条属性。普通词条比神话词条更容易融合成功。",
        "融合消耗融合石，核心部位消耗更多。消耗融合石可提高融合等级，提升成功率。",
        "无论成败均消耗副铭印，不返还强化甘露。失败时主铭印不变。若已有同一词条，成功时只替换该条。每次融合获得专精经验。"},
        {"重构材料","分解铭印每返还 1 甘露，另得 "..recipe.sandPerDew.." 置换砂和 "..recipe.stonesPerDew.." 融合石。锁定或装配中的铭印须先解锁并卸下。"}})
end
function P.rebuild(u)
    local s,r,p,t,go=u.s,u.r,u.p,u.text,u.go
    local top,bottom,action,cost,note,sub=P.layout(u.H)
    local mid=(top+bottom)/2-7
    local fusion=s.fusion
    local first,second=M.find(r,s.first),M.find(r,s.second)
    local entry=second and second.entries[s.affix]
    local stones,chance,high=M.quote(r,first,entry)
    local balance=fusion and (r.fusionStones or 0) or (r.markSand or 0)
    local price=fusion and stones or recipe.swapCost
    local currency=fusion and "融合石" or "置换砂"
    local level,xp,need=M.rank(r)
    local function choose(which)
        s.pick=which
        s.pickOffset=nil
        s.pickFilter={}
        u.refresh()
    end
    local function chip(key,x)
        u.art(p,"bb_bg_01",x,132,174,48)
        u.image(p,key,x-60,132,43,43)
        local n=key=="fusion_stone" and (r.fusionStones or 0) or (r.markSand or 0)
        t(p,n>=1000000 and (n//10000).."万" or n,x,132,89,18)
        D.symbol(p,"plus",x+61,132,25)
        u.tap(p,"mark_"..key,x,132,174,54,go("popup","source"))
    end
    chip(fusion and "fusion_stone" or "swap_sand",120)
    if fusion then
        chip("swap_sand",311)
        u.image(p,"sun_seat",87,237,84,86)
        t(p,level.."级",87,237,60,18,u.brown)
        u.progress(p,87,285,83,9,need>0 and xp/need or 1)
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
            u.btn(p,"affix",entry and u.entry(entry) or "选择转移词条",360,cost,375,false,go("popup","affix"))
        end
    end
    if not fusion then
        D.word(p,"置换后，两枚铭印的随机属性将互换",360,note,540,36,26,u.white,"#214369")
        u.image(p,"swap_sand",270,cost,33,38)
        D.word(p,balance.." / "..price,400,cost,220,37,25,u.white,"#214369")
    elseif first then
        local odds=entry and ((high and "神话" or "普通").."词条　成功率 "..percent(chance).."　") or ""
        D.word(p,odds.."融合石 "..balance.." / "..price,360,note,644,42,23,u.white,"#214369")
    end
    u.btn(p,"execute",fusion and "融合" or "置换",360,action,222,balance>=price,function()
        if not first then choose("first")
        elseif not second then choose("second")
        elseif fusion and not entry then go("popup","affix")()
        elseif balance<price then go("popup","source")()
        else go("popup","confirm")() end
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
    elseif s.popup=="source" then
        local box=u.modal("重构材料",560,453,go("popup"))
        for i,v in ipairs({{"swap_sand","置换砂",r.markSand or 0,recipe.sandPerDew},
                {"fusion_stone","融合石",r.fusionStones or 0,recipe.stonesPerDew}}) do
            local y=139+(i-1)*94
            u.image(box,v[1],94,y,59,59)
            t(box,v[2].."　持有 "..v[3],326,y-18,353,21)
            t(box,"每分解出 1 甘露，另得 "..v[4].." 个",326,y+19,377,18,u.jade)
        end
        t(box,"先卸下并解锁，再选择要分解的铭印",280,310,506,19)
        u.btn(box,"source_go","前往分解",280,384,233,true,function()
            s.page,s.popup,s.first,s.second,s.affix,s.batch="bag",nil,nil,nil,nil,{}
            s.filter,s.offset={},nil
            u.refresh()
        end,60)
    elseif s.popup=="confirm" and first and second then
        local box=u.modal(fusion and "确认融合" or "确认置换",612,648,go("popup"))
        for i,m in ipairs({first,second}) do
            local x=161+(i-1)*290
            u.badge(box,m,x,136,85)
            t(box,data.book[m.id].nameCN,x,203,272,19)
            for j,v in ipairs(m.entries) do
                t(box,u.entry(v),x,216+j*34,276,16,fusion and i==2 and j==s.affix and u.jade or u.brown)
            end
        end
        t(box,currency.."  "..balance.." / "..price..(fusion and "　成功率 "..percent(chance) or ""),306,427,552,21)
        t(box,fusion and "无论成败都消耗右侧副铭印，不返甘露" or "只交换上方随机属性，等级、共鸣和技能不变",306,475,570,19,"#A23D25")
        if fusion then
            local same=false
            for _,v in ipairs(first.entries) do if v.id==entry.id then same=true end end
            t(box,same and "成功替换同一词条，失败主件不变" or "成功随机覆盖一条，失败主件不变",306,516,554,18)
        end
        u.btn(box,"cancel_rebuild","取消",172,580,189,false,go("popup"),58)
        u.btn(box,"confirm_rebuild","确认"..(fusion and "融合" or "置换"),440,580,202,true,function()
            u.commit({op=fusion and "fuseMark" or "swapMark",previous=u.st.sequence.gear,
                first=first.uid,second=second.uid,affix=s.affix},function(result)
                s.first,s.second,s.affix,s.popup,s.result=nil,nil,nil,"result",result
            end)
        end,58)
    elseif s.popup=="result" then
        local out=s.result
        local box=u.modal(out.swapped and "置换完成" or out.fused and "融合成功" or "融合失败",565,410,go("popup"))
        if out.fused then
            t(box,"替换前　"..u.entry(out.replaced),282,130,505,19)
            t(box,"替换后　"..u.entry(out.transferred),282,178,505,19,u.jade)
        else
            t(box,out.swapped and "两枚铭印的随机属性已互换" or "主铭印保持不变，副铭印已消耗",282,153,510,20)
        end
        t(box,"专精熟练度 +"..out.mastery..(out.swapped and "" or "　融合等级 "..level),282,246,508,20,u.jade)
        u.btn(box,"result_ok","确定",282,338,203,true,go("popup"),57)
    elseif s.popup=="affix" and second then
        local box=u.modal("选择转移词条",520,160+#second.entries*66,go("popup"))
        for i,v in ipairs(second.entries) do
            local _,rate,rare=M.quote(r,first,v)
            u.btn(box,"affix_"..i,(rare and "神话 " or "普通 ")..u.entry(v).."  "..percent(rate),260,117+i*66-45,461,i==s.affix,function()
                s.affix,s.popup=i,nil;u.refresh()
            end)
        end
    end
end
return P
