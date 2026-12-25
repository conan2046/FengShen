-- 复用秘境弹窗、按压和赐福选择。弹窗只改草稿，点击开始才保存。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local A=require("hero_rift_auto")
local rule=require("hero_rift_config").season[1]
local Skin=require("hero_rift_skin")
local grades={"稀有以下","传奇","套装","远古传奇","远古套装","太古传奇","太古套装","先祖","先祖套装"}
local markGrades={"普通","精良","稀有","传奇","神话"}
local green,brown,edge="#237044","#88441F","#C79961"
local function word(p,s,x,y,w,n,color)
    return D.word(p,s,x,y,w,46,n or 30,color or D.ink)
end
return function(c,ui,selected,count,gifts)
    if ui.remaining()==0 then
        local p=ui.modal("自动挑战",376)
        word(p,"完整观看一次广告，即可开启",323,106,560,32)
        word(p,rule.autoHours.."小时自动挑战",323,164,548,43,green)
        word(p,"激活后可设置挑战层数、路线和钥匙用量",323,221,580,26,brown)
        ui.action(p,"rift_auto_cancel","取消",210,303,true,ui.dismiss)
        ui.action(p,"rift_auto_watch","观看广告",431,303,false,ui.activate)
        return
    end
    local v=c.v
    local draft=A.settings(c.st,v,selected,count,c.gifts)
    local menu
    local function draw()
        local h=v.normal and 992 or 1092
        local p=ui.modal("自动托管",h)
        local function line(y) D.rect(p,323,y,542,1,"#D4B088") end
        local function info(id,x,y,title,s)
            local icon=D.symbol(p,"info",x,y,27)
            ui.tap(p,"auto_info_"..id,x,y,49,52,function()
                local box=ui.modal(title,310,draw)
                word(box,s[1],323,115,575,27)
                word(box,s[2],323,158,575,27)
                ui.action(box,"rift_auto_info_ok","知道了",323,239,false,draw)
            end,icon)
        end
        local function check(id,label,x,y)
            local enabled=draft[id]==1
            D.rect(p,x,y,30,30,"#61422D",edge,5)
            if enabled then Skin.glyph(p,45,x,y-2,38) end
            D.word(p,label,x+142,y,224,46,30,D.ink,nil,"left")
            ui.tap(p,"auto_"..id,x+92,y,232,53,function()
                draft[id]=enabled and 0 or 1
                draw()
            end)
        end
        local function dropdown(k,label,y)
            word(p,label,116,y,140)
            D.rect(p,345,y,282,52,"#644330","#A57040",7)
            word(p,k=="level" and (draft.level==1 and "当前关卡" or "最新关卡")
                or (draft.road==1 and "高星传送门" or "低星传送门"),327,y,215,28,D.white)
            require("hero_realm_skin").ornament(p,454,y,29,18,function(path)
                path({2,3,27,3,14,16},0xFFD196,0xCD9555,1)
            end)
            ui.tap(p,"auto_"..k,345,y,282,57,function()menu=k;draw()end)
        end
        dropdown("level","关卡选择",98)
        dropdown("road","路线选择",170)
        word(p,(A.floor(v,draft) or selected).name,548,98,109,23,brown)
        info("route",523,170,"路线选择",{"优先进入诅咒宝箱房，同星优先走左门。","当前关卡固定挑战，最新关卡随通关进度推进。"})
        line(222)
        local function adjust(d)
            local target
            for i=1,v.tiers do if rule.costs[i]==draft.unit then target=i+d end end
            if not target or target<1 or target>v.tiers then ui.notify("已到当前可选倍率边界");return end
            local unit=rule.costs[target]
            if unit>v.amount then ui.notify("钥匙不足");return end
            draft.unit,draft.budget=unit,unit
            A.trim(c.st,v,draft)
            draw()
        end
        local max=v.amount//draft.unit
        word(p,"挑战倍率",116,266,140)
        D.rect(p,395,266,228,47,"#684833",edge,6)
        word(p,draft.unit.." 倍掉落",395,266,210,28,D.white)
        word(p,"使用钥匙",116,347,140)
        D.icon(p,v.ticket,317,329,30)
        local budget=word(p,"999999/999999",415,329,164,25,brown)
        local slider
        local amounts={}
        local function set(n)
            n=math.max(1,math.min(max,math.floor(n+.5)))
            draft.budget=n*draft.unit
            A.trim(c.st,v,draft)
            budget:SetText(draft.budget.." / "..v.amount)
            for key,num in pairs(amounts) do num:SetText(tostring(draft.gifts[key] or 0)) end
        end
        for i,d in ipairs({-1,1}) do
            local x=i==1 and 231 or 561
            for j,y in ipairs({266,347}) do
                local face=Skin.face(p,x,y,52,52)
                Skin.part(face,i==1 and "jade" or "cinnabar",26,26,48,49)
                if i==1 then word(face,"−",26,25,40,36,D.white) else D.symbol(face,"plus",26,26,27) end
                ui.tap(p,"auto_"..(j==1 and "multi" or "budget")..i,x,y,66,62,function()
                    if j==1 then adjust(d);return end
                    set(draft.budget//draft.unit+d)
                    if slider then slider:SetValue(draft.budget//draft.unit) end
                end,face)
            end
        end
        if max>1 then
            slider=D.put(p,UI.Slider{id="rift_auto_slider",value=draft.budget//draft.unit,min=1,max=max,step=1,
                trackHeight=15,thumbSize=36,trackBgColor="#A87649",trackFillColor="#D99731",thumbColor="#FFCE6A",
                onChange=function(_,n)set(n)end},395,367,240,39)
        else D.rect(p,395,367,228,10,edge) end
        line(405)
        check("useGifts",v.normal and "秘境赐福" or "赛季赐福",72,447)
        for i,g in ipairs(gifts) do
            local x=323+(i-(#gifts+1)/2)*114
            local f=A.floor(v,draft)
            local locked=not f or f.level<g.level
            D.rect(p,x,521,92,92,"#EACDA6",edge,7)
            local art=D.icon(p,g.id,x,517,66)
            art:SetStyle{opacity=.53}
            if locked then
                Skin.glyph(p,35,x,510,32)
                word(p,g.level.."层",x,546,85,20,brown)
            else
                D.symbol(p,"plus",x,516,27)
                amounts[tostring(g.id)]=D.word(p,"0",x+5,549,67,31,21,D.white,"#502E15","right")
            end
            ui.tap(p,"auto_gift"..i,x,521,98,96,function()
                if not f then ui.notify("当前无可挑战楼层");return end
                ui.gifts(c,gifts,f,draft.budget,draft,draw)
            end)
        end
        set(draft.budget//draft.unit)
        D.rect(p,323,586+(h-735)/2,568,h-735,"#F3E2C9",nil,9)
        local function filters(marks,y)
            local key=marks and "markGrades" or "qualities"
            local levels=marks and rule.autoMarkLevels or rule.autoPowerLevels
            local labels=marks and markGrades or grades
            check(marks and "recycleMarks" or "decompose",marks and "铭印自动分解" or "器灵自动分解",72,y)
            info(key,310,y,"自动分解",{"只分解本局新掉落中勾选的品质，保留原背包。","选中高档会同时勾选已解锁的低档，可单独取消。"})
            local cols=marks and 5 or 3
            local pitch=marks and 106 or 172
            for i=1,A.tiers(v,marks) do
                local x=323+((i-1)%cols-(cols-1)/2)*pitch
                local cy=y+53+((i-1)//cols)*51
                local bit=1<<(i-1)
                local chosen=draft[key]&bit~=0
                local open=A.unlocked(v,marks,i)
                local w=pitch-9
                D.rect(p,x,cy,w,43,not open and "#D4C4B0" or chosen and "#D5E9BB" or "#FFF4DB",
                    not open and "#B19779" or chosen and green or edge,14)
                local sx=x-w/2+21
                if open then
                    D.rect(p,sx,cy,20,20,"#735036",nil,6)
                    if chosen then Skin.glyph(p,45,sx,cy,26) end
                else Skin.glyph(p,35,sx,cy,21) end
                word(p,labels[i],x+13,cy,w-35,marks and 22 or 25,
                    not open and "#795F46" or chosen and green or brown)
                ui.tap(p,"auto_"..(marks and "mark" or "quality")..(i-1),x,cy,w,49,function()
                    if not open then ui.notify("秘境达到第 "..levels[i].." 层解锁");return end
                    draft[key]=chosen and (draft[key] & ~bit) or (draft[key] | (2*bit-1))
                    draw()
                end)
            end
        end
        filters(false,620)
        if not v.normal then filters(true,828) end
        local clock=word(p,"",323,h-115,500,22,green)
        ui.countdown(clock,function(n)
            clock:SetText(n==0 and "自动挑战已到期" or string.format("激活剩余  %02d:%02d:%02d",n//3600,n//60%60,n%60))
        end)
        ui.action(p,"rift_auto_start","开始挑战",323,h-61,false,function()
            if ui.remaining()==0 then ui.dismiss();ui.notify("自动挑战已到期");return end
            ui.start(draft)
        end)
        if menu then
            local mask=D.put(p,UI.Panel{onClick=function()menu=nil;draw()end},323,h/2,646,h)
            local labels=menu=="level" and {"当前关卡","最新关卡"} or {"高星传送门","低星传送门"}
            for i,label in ipairs(labels) do
                local y=(menu=="level" and 100 or 172)+i*54
                D.rect(mask,345,y,282,55,draft[menu]==i and "#87603F" or "#523822",edge,4)
                word(mask,label,345,y,251,28,D.white)
                ui.tap(mask,"auto_"..menu..i,345,y,282,53,function()
                    draft[menu]=i
                    menu=nil
                    A.trim(c.st,v,draft)
                    draw()
                end)
            end
        end
    end
    draw()
end
