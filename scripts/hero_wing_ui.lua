-- 羽翼弹窗。UI 坐标统一为 720 宽，单展示位只在切换造型时重载。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local W=require("hero_wing")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local Skin=require("hero_realm_skin")
local Parts=require("hero_pet_detail").parts
local dot=require("hero_auto_fx").diamond
local put,rect,text,button=D.put,D.rect,F.text,Parts.button
local M={}
local current
local ink,brown,green,orange="#4A2713","#815739","#247037","#BA4616"
local palette={
    [3]={"#305681","#56ABF1"},[4]={"#653379","#B760EC"},
    [5]={"#834111","#F8A920"},[6]={"#791F23","#FA5341"},
}
local function fmt(n)
    local s=tostring(n):reverse():gsub("(%d%d%d)","%1,"):reverse()
    return (s:gsub("^,",""))
end
local function rate(n) return ("+%g%%"):format(n/100) end
local function hot(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="wing_"..id,onClick=fn},x,y,w,h)
end
function M.active() return current~=nil end
function M.close()
    if not current then return end
    local c=current
    current=nil
    c.play(0)
    c.mask:Destroy()
end

local function popup(c,title,lines,yes)
    if current~=c or c.popup then return end
    local function dismiss()
        if not c.popup then return end
        c.popup:Destroy()
        c.popup=nil
    end
    local m=put(c.mask,UI.Panel{backgroundColor={23,11,7,125},onClick=dismiss,zIndex=15},360,640,720,1280)
    c.popup=m
    local h=151+#lines*39
    local p=D.card(m,360,640,548,h,c.opt,"wing_popup")
    text(p,title,274,45,490,43,28,ink)
    for i,line in ipairs(lines) do text(p,line[1],274,70+(i-.5)*39,516,39,line[3] or 21,line[2] or ink) end
    if yes then
        F.plate(p,166,h-55,186,60,"#FBE9C9","#956A3C")
        text(p,"取消",166,h-55,176,54,25,brown)
        hot(p,"cancel",166,h-55,186,64,dismiss)
    end
    button(p,"wing_confirm",yes and "确认进阶" or "确定",yes and 382 or 274,h-55,186,function()
        if c.popup~=m then return end
        dismiss()
        if yes then yes() end
    end)
end
local function totals(c)
    local v=c.v
    local r=v.row
    popup(c,"羽翼总加成",{
        {"已激活 "..v.count.." / "..#W.sets.." 套"},
        {"常驻属性",brown,23},
        {"攻击 +"..fmt(r.atk).."　防御 +"..fmt(r.def),green},
        {"生命 +"..fmt(r.hp),green},
        {"仅擂台生效",brown,23},
        {"本体增伤 "..rate(r.arenaUp).."　减伤 "..rate(r.arenaDown)},
        {"外观增伤 "..rate(v.skinUp).."　减伤 "..rate(v.skinDown)},
        {"合计增伤 "..rate(v.up).."　减伤 "..rate(v.down),orange},
        {"换装或卸下均保留已激活加成",brown,18},
    })
end
local render
local function change(c,op)
    if current~=c or c.popup or c.busy then return end
    c.busy=true
    local ok,result=require("hero_gear_battle").change{action="wing",op=op,level=c.v.id,setId=c.chosen}
    c.busy=false
    if not ok then
        if op=="read" then render(c) end
        c.opt.notify(result)
        return
    end
    if result.duplicate then return end
    c.v=W.view(GD.main.heroResources)
    if result.upgraded then c.opt.changed("wing") else c.opt.refreshAuto() end
    render(c)
    if op=="train" or op=="advance" then
        local ratio=result.upgraded and 1 or c.v.bless/c.v.row.cost
        require("hero_rift_fx").progressFlash(c.content,164.5,335,407*ratio)
    end
    if op=="read" then return end
    local msg
    if result.unlocked then msg="进阶成功，激活"..table.concat(result.unlocked,"、")
    elseif op=="train" then msg=result.upgraded and "培养成功，提升 1 级" or "祝福值 +"..result.spent
    else msg=(op=="wear" and "已佩戴" or "已卸下")..W.sets[c.chosen].nameCN end
    c.opt.notify(msg,"success")
end

local function effect(p,title,up,down,y)
    text(p,title,156,y,210,36,19,ink)
    text(p,"增伤 "..rate(up),324,y,160,36,19,orange)
    text(p,"减伤 "..rate(down),474,y,160,36,19,orange)
end
local function train(c,p)
    local v=c.v
    local r,nextRow=v.row,W.level(v.id+1)
    effect(p,"仅擂台生效",r.arenaUp,r.arenaDown,30)
    F.plate(p,317.5,162,553,204,"#F0E5D6","#CBA98A")
    rect(p,317.5,86,543,42,"#E0CDB8",nil,9)
    for i,title in ipairs({"常驻属性","当前",not nextRow and "已满级" or v.advance and "进阶后" or "下一级"}) do
        text(p,title,({126,275,486})[i],86,148,39,21,ink)
    end
    for i,key in ipairs({"atk","def","hp"}) do
        local y=83+i*48
        if i>1 then rect(p,317.5,y-24,543,1,"#DBC7B3") end
        text(p,({"攻击","防御","生命"})[i],126,y,128,41,22,brown)
        text(p,fmt(r[key]),275,y,168,41,22,ink)
        Skin.ornament(p,369,y,20,20,function(path)path({1,1,18,10,1,19,6,10},0x936d4d)end)
        text(p,nextRow and fmt(nextRow[key]) or "已满",486,y,181,41,22,green)
    end
    text(p,r.stage.." 阶　"..r.level.." 级",317.5,292,262,43,25,"#91491D")
    for _,x in ipairs({190,445}) do put(p,UI.Panel{backgroundColor="#C2853A",rotate=45,pointerEvents="none"},x,292,9,9) end
    text(p,"祝福值",96,335,100,37,21,ink)
    rect(p,368,335,411,25,"#816145","#86512B",8)
    local width=nextRow and 407*v.bless/r.cost or 407
    if width>0 then rect(p,164.5+width/2,335,width,21,"#F2AC2E",nil,5) end
    put(p,D.label(nextRow and (fmt(v.bless).." / "..fmt(r.cost)) or "已圆满",17,"#FFF7E6","#653416"),368,335,340,30)
    if not nextRow then text(p,"羽翼已达最高阶",317.5,414,430,61,24,brown);return end
    local material=v.advance and "凤息" or "天羽"
    local balance=fmt(v.have)
    local bw=math.max(50,#balance*13)
    local x=317.5-(174+bw)/2
    D.icon(p,r.material,x+21,379,42)
    text(p,material,x+71,379,54,36,20,ink)
    text(p,balance,x+101+bw/2,379,bw,36,20,v.ready and green or "#B2331B")
    text(p,"/ "..fmt(v.need),x+143+bw,379,82,36,20,ink)
    hot(p,"material",317.5,379,340,51,function()
        c.opt.notify(v.advance and "凤息可从封神擂台每周排名奖励获得" or "天羽可从主线任务、封神擂台和每周赏赐获得")
    end)
    button(p,"wing_train",v.advance and "羽翼进阶" or "培养",317.5,441,186,function()
        if c.v~=v then return end
        if not v.advance then
            if v.have==0 then c.opt.notify("天羽不足，可从每周赏赐获得");return end
            change(c,"train")
        elseif not v.ready then c.opt.notify("凤息不足，可从封神擂台每周排名奖励获得")
        else
            local names={}
            for _,s in ipairs(W.sets) do if s.stage==nextRow.stage then names[#names+1]=s.nameCN end end
            popup(c,"羽翼进阶",{
                {"消耗凤息 × "..fmt(v.need)},
                {r.stage.." 阶进阶至 "..nextRow.stage.." 阶"},
                {"激活 "..table.concat(names,"、"),green},
                {"本体擂台增伤 "..rate(nextRow.arenaUp-r.arenaUp).."　减伤 "..rate(nextRow.arenaDown-r.arenaDown),orange,19},
            },function()if c.v==v then change(c,"advance") end end)
        end
    end)
    if v.ready then dot(p,406,415,"wing_train_dot") end
end

local function inspect(c,id)
    c.chosen=id
    if c.v.unread & (1<<(id-1))~=0 then change(c,"read") else render(c) end
end
local function wardrobe(c,p)
    local v=c.v
    local s=W.sets[c.chosen]
    effect(p,"持有加成（仅擂台）",s.arenaUp,s.arenaDown,24)
    F.plate(p,317.5,230,553,364,"#EDDFCE","#C9AB90")
    local list=put(p,UI.ScrollView{id="wing_list",scrollY=true,showScrollbar=false},317.5,230,549,360)
    c.opt.setupScroll(list)
    local body=UI.Panel{width=549*1.5,height=(math.ceil(#W.sets/5)*118+6)*1.5,flexShrink=0,pointerEvents="box-none"}
    list:AddChild(body)
    c.list=list
    for i,o in ipairs(W.sets) do
        local x,y=58.5+108*((i-1)%5),50+118*((i-1)//5)
        local q=palette[o.quality]
        if c.chosen==i then F.plate(body,x,y,94,94,"#FFF8C4","#F8B132"):SetStyle{borderWidth=5} end
        F.plate(body,x,y,85,85,q[1],q[2]):SetStyle{borderWidth=4.5}
        put(body,require("hero_icon")("wings",i,118.5),x,y,79,79)
        if i>v.count then
            rect(body,x,y,79,79,{0,0,0,148},nil,8)
            F.glyph(body,35,x+26,y+25,24)
        elseif v.wear==i then
            rect(body,x-15,y-29,49,20,"#226740",nil,5)
            text(body,"已佩戴",x-15,y-29,48,22,14,"#FFF5D6")
        end
        text(body,o.nameCN,x,y+56,102,26,18,ink)
        if v.unread & (1<<(i-1))~=0 then dot(body,x+38,y-38,"wing_new_"..i) end
        hot(body,"set_"..i,x,y+12,105,111,function()
            if current~=c or c.list~=list then return end
            if i>v.count then
                c.opt.notify(o.nameCN.."需羽翼达到 "..o.stage.." 阶解锁")
            elseif c.chosen~=i or v.unread & (1<<(i-1))~=0 then
                inspect(c,i)
            end
        end)
    end
    list:SetScrollDirect(0,c.offset or 0)
    local worn=c.chosen==v.wear
    button(p,"wing_wear",worn and "卸下" or "佩戴",317.5,480,186,function()
        if c.v==v and c.chosen==s.id then change(c,worn and "remove" or "wear") end
    end)
end

render=function(c)
    if c.list then c.offset=select(2,c.list:GetScroll());c.list=nil end
    c.content:ClearChildren()
    c.tabs:ClearChildren()
    local id=c.skins and c.chosen or (c.v.wear>0 and c.v.wear or W.rules.defaultSet)
    c.play(id)
    c.name:SetText(W.sets[id].nameCN)
    if c.skins then wardrobe(c,c.content) else train(c,c.content) end
    for i,title in ipairs({"外观","养成"}) do
        local x=317.5+(i==1 and -83.5 or 83.5)
        local skins=i==1
        F.tab(c.tabs,x,34,title,c.skins==skins)
        if (skins and c.v.unread~=0) or (not skins and c.v.ready) then
            dot(c.tabs,x+69,9,skins and "wing_new_dot" or "wing_upgrade_dot")
        end
        hot(c.tabs,skins and "skins" or "growth",x,34,152,68,function()
            if current==c and c.skins~=skins then
                c.skins=skins
                if skins then inspect(c,c.chosen) else render(c) end
            end
        end)
    end
end

function M.open(opt)
    local st=GD.main.heroResources
    local v=W.view(st)
    if not v then opt.notify((W.hint(st)));return end
    M.close()
    local c={opt=opt,v=v,chosen=v.wear>0 and v.wear or W.rules.defaultSet,skins=false}
    current=c
    c.offset=math.max(0,(c.chosen-1)//5-2)*118*1.5
    local mask=UI.Panel{id="wing_mask",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        zIndex=420,backgroundColor={3,3,7,193},onClick=M.close}
    c.mask=mask
    opt.root:AddChild(mask)
    local p=D.card(mask,360,644,635,906,opt,"wing_window")
    Skin.heading(p,"羽翼","wing_close",M.close,opt.bindPressFeedback)
    local stage=put(p,UI.Panel{borderRadius=16,overflow="hidden"},317.5,220,563,300)
    Parts.im(stage,"image/fengshen_ui/mist_terrace.png",281.5,147,563,563)
    local host,play=require("hero_wing_visual").createBySet(600,347)
    c.play=play
    put(stage,host,281.5,128,400,347/1.5)
    c.name=put(stage,D.label("",26,"#522914","#FFF4DC","wing_name"),281.5,274,220,42)
    for _,x in ipairs({183,380}) do
        D.rect(stage,x,274,49,1,"#A97431")
        put(stage,UI.Panel{backgroundColor="#A97431",rotate=45,pointerEvents="none"},x,274,6,6)
    end
    F.action(stage,522,36,"总加成",39)
    hot(stage,"total",522,49,76,90,function()totals(c) end)
    c.content=put(p,UI.Panel{pointerEvents="box-none"},317.5,632,635,524)
    -- 页签在纸面外，挂到整屏遮罩，确保命中测试不被纸面边界截断。
    c.tabs=put(mask,UI.Panel{pointerEvents="box-none"},360,1144,635,68)
    render(c)
end
return M
