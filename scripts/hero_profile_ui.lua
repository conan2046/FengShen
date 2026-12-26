-- 个人信息和个性化设置共用遮罩，选择仅预览，实际佩戴走装备存档事务。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Audio=require("audio")
local P=require("hero_profile")
local Art=require("hero_profile_art")
local D=require("hero_dialog")
local Skin=require("hero_realm_skin")
local F=require("hero_fullscreen")
local Battle=require("hero_gear_battle")
local dot=require("hero_auto_fx").diamond
local button=require("hero_pet_detail").parts.button
local put,text,plate=D.put,F.text,F.plate
local ink,brown,jade,green="#4B2916","#875934","#216C60","#267342"
local names={mask="面具",frame="头像框",title="称号"}
local defaults={mask="金吒原貌",frame="默认头像框",title="不显示称号"}
local M={}
local current
local info,wardrobe

local function hot(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="profile_"..id,onClick=fn},x,y,w,h)
end
local function pct(n) return ("+%g%%"):format(n/100) end
local function effects(p,x,y,v,col)
    text(p,"最终伤害 "..pct(v.hurt),x-125,y,235,38,22,col)
    text(p,"最终减伤 "..pct(v.hurtDef),x+125,y,235,38,22,col)
end
local function unmount(c)
    if c.release then c.release();c.release=nil end
end
function M.active() return current~=nil end
function M.close()
    if not current then return end
    local c=current
    current=nil
    unmount(c)
    c.mask:Destroy()
    for _,k in ipairs({"music","sfx"}) do Audio.PreviewVolume(k,Audio.Volume(k)) end
end
local function back()
    if current and current.kind then info(current) else M.close() end
end
local function window(c,title,height)
    unmount(c)
    c.root:ClearChildren()
    local p=D.card(c.root,360,640,636,height,c.opt,"profile_window")
    Skin.heading(p,title,"profile_close",back,c.opt.bindPressFeedback)
    return p
end

local function volume(p,c,kind,label,y)
    local initial=Audio.Volume(kind)
    text(p,label,93,y,90,52,25,ink)
    local value=text(p,tostring(initial),549,y,80,44,23,brown)
    put(p,UI.Slider{id="profile_"..kind,min=0,max=100,step=1,value=initial,trackHeight=18,
        thumbSize=42,trackBgColor={134,94,60,255},trackFillColor={235,154,43,255},
        thumbColor={255,201,87,255},onChange=function(_,n)
            value:SetText(tostring(math.floor(n+.5)))
            Audio.PreviewVolume(kind,n)
        end,onChangeEnd=function(self,n)
            if current~=c or c.kind or n==Audio.Volume(kind) then return end
            if not Audio.SetVolume(kind,n) then
                self:SetValue(Audio.Volume(kind))
                c.opt.notify("音量保存失败，已恢复")
            end
        end},330,y,356,58)
end
local function damage(p,c)
    local host=put(p,UI.Panel{pointerEvents="box-none"},463,501,240,62)
    local function draw()
        host:ClearChildren()
        for i,s in ipairs({"关","开"}) do
            local show=i==2
            local selected=show==(GD.main.showDamage~=false)
            local x=i==1 and 65 or 175
            plate(host,x,31,108,50,selected and jade or "#F2DDC0",selected and "#144D41" or "#B99164")
            text(host,s,x,31,90,44,23,selected and "#FFF5DA" or brown)
            hot(host,show and "damage_on" or "damage_off",x,31,108,54,function()
                if selected or current~=c then return end
                local old,stamp=GD.main.showDamage,GD.main.saveUpdatedAt
                GD.main.showDamage=show
                if not GD.SaveSettingsNow() then
                    GD.main.showDamage,GD.main.saveUpdatedAt=old,stamp
                    c.opt.notify("设置保存失败，已恢复")
                else draw() end
            end)
        end
    end
    draw()
end
info=function(c)
    c.kind=nil
    local p=window(c,"个人信息",1076)
    local v=P.view(GD.main.heroResources.gear)
    local actor=GD.main.heroResources.actor
    local nick=c.opt.root:FindById("home_nickname")
    local uid=require("cloudsave").GetUserId()
    Art.avatar(p,136,128,142,v.mask.wear,v.frame.wear)
    if v.title.wear>0 then Art.title(p,136,207,174,v.title.wear) end
    if v.red then dot(p,193,78,"info_new") end
    local buttons=require("hero_scroll_skin")
    buttons.actionFace(p,136,251,149,39,true)
    buttons.actionLabel(p,"个性化设置",136,250,137,37,21,true)
    hot(p,"customize",136,163,194,224,function() wardrobe(c,"mask") end)
    D.word(p,nick and nick.props.text or "新手封神助手",408,91,320,50,32,ink)
    text(p,actor.level.."级",408,138,292,38,22,brown)
    local power=D.powerBadge(p,408,177,254,"战力 ","profile_power")
    power:SetPower(require("hero_power").calculate(Battle.panel()))
    local known=uid and tostring(uid)~="0" and uid~=""
    D.word(p,known and ("ID  "..tostring(uid)) or "本地角色",known and 373 or 408,235,264,36,23,brown)
    if known then
        buttons.actionFace(p,550,235,76,38,true)
        buttons.actionLabel(p,"复制",550,234,72,36,19,true)
        hot(p,"copy",550,235,80,46,c.opt.copyId)
    end
    text(p,"个人设置",318,303,185,37,24,brown)
    for _,x in ipairs({146,490}) do D.rect(p,x,303,187,1,"#D6B88C") end
    plate(p,318,437,574,217,"#FAEACE","#D8B689")
    volume(p,c,"music","音乐",366)
    volume(p,c,"sfx","音效",428)
    D.rect(p,318,461,507,1,"#D6B88C")
    text(p,"伤害数字",120,501,137,44,25,ink)
    damage(p,c)
    local settings=put(p,UI.Panel{pointerEvents="box-none"},318,752,574,388)
    c.release=c.opt.mountSettings(settings)
    D.rect(p,318,958,556,1,"#D6B88C")
    text(p,"外观总加成   "..v.count.."/"..v.total,318,988,500,42,24,brown)
    effects(p,318,1029,v,green)
end

local function commit(c,op,k,id)
    if current~=c or c.busy then return false end
    c.busy=true
    local ok,r=Battle.change{action="profile",op=op,kind=k,id=id}
    c.busy=false
    if not ok then c.opt.notify(r);return false end
    if c.opt.syncPortrait then c.opt.syncPortrait() end
    return true
end
local function condition(row)
    local stage=require("hero_campaign").get(row.cleared)
    return ("通关封神路 %d-%d 获得"):format(stage.chapter-999,stage.sort)
end
local function grid(c,p,v,k,chosen,offset)
    local cols=k=="title" and 2 or k=="frame" and 4 or 5
    local w,h=560/cols,k=="frame" and 136 or k=="title" and 108 or 113
    local rows=P.config[k]
    plate(p,318,585,566,422,"#F0DFC4","#C9A474")
    local list=put(p,UI.ScrollView{id="profile_list",scrollY=true,showScrollbar=false},318,585,560,410)
    c.opt.setupScroll(list)
    local first=k=="mask" and 1 or 0
    local body=UI.Panel{width=840,height=math.ceil((#rows+1-first)/cols)*h*1.5,flexShrink=0,pointerEvents="box-none"}
    list:AddChild(body)
    for id=first,#rows do
        local row=rows[id]
        local index=id-first
        local x,y=(index%cols+.5)*w,(index//cols+.5)*h
        local owned=id==0 or row.cleared<=tonumber(GD.main.heroResources.gear.cleared)
        local selected=id==chosen
        local cw,ch=w-8,h-8
        plate(body,x,y,cw,ch,"#FFF6E2","#D7B88F"):SetStyle{borderWidth=2}
        if k=="title" then
            if id==0 then text(body,defaults[k],x,y,212,40,23,brown)
            else Art.title(body,x,y,216,id) end
        elseif k=="mask" then
            Art.mask(body,x,y,90,id)
        else
            Art.avatar(body,x,y,116,v.mask.wear,id)
        end
        if not owned then
            D.rect(body,x,y,cw-4,ch-4,{50,31,20,94},nil,10)
            F.glyph(body,35,x+cw/2-19,y+ch/2-19,27)
        elseif id==v[k].wear then
            D.rect(body,x,y+ch/2-14,78,26,jade,nil,6)
            text(body,"使用中",x,y+ch/2-14,76,25,17,"#FFF5DA")
        elseif id>0 and v[k].unread & (1<<(id-1))~=0 then
            dot(body,x+cw/2-9,y-ch/2+9,"profile_new_"..id)
        end
        if selected then D.selection(body,x,y,cw,ch) end
        hot(body,"item_"..id,x,y,cw,ch,function()
            if current~=c or c.kind~=k or c.list~=list then return end
            if owned and id>0 and v[k].unread & (1<<(id-1))~=0 and not commit(c,"read",k,id) then return end
            wardrobe(c,k,id,select(2,list:GetScroll()))
        end)
    end
    c.list=list
    local bottom=math.max(0,(math.ceil((#rows+1-first)/cols)*h-410)*1.5)
    local target=offset or ((chosen-first)//cols-1)*h*1.5
    list:SetScrollDirect(0,math.min(bottom,math.max(0,target)))
end

wardrobe=function(c,k,chosen,offset)
    c.kind=k
    local v=P.view(GD.main.heroResources.gear)
    chosen=chosen or v[k].wear
    local row=P.config[k][chosen]
    local owned=not row or row.cleared<=tonumber(GD.main.heroResources.gear.cleared)
    local using=chosen==v[k].wear
    local p=window(c,"个性化设置",924)
    local function preview(kind) return kind==k and chosen or v[kind].wear end
    Art.avatar(p,318,114,148,preview("mask"),preview("frame"))
    local title=preview("title")
    if title>0 then Art.title(p,318,203,167,title) end
    text(p,row and row.nameCN or defaults[k],318,title>0 and 258 or 221,535,42,26,ink)
    text(p,not row and "默认外观" or owned and "已获得 · 永久生效" or condition(row),318,
        title>0 and 296 or 266,538,39,21,owned and green or brown)
    if row then effects(p,318,339,row,owned and green or brown)
    else text(p,"更换外观不影响已获得的属性",318,328,531,40,21,brown) end
    grid(c,p,v,k,chosen,offset)
    local list=c.list
    text(p,"已获得  "..v[k].count.."/"..#P.config[k],318,823,426,34,20,brown)
    local remove=k=="mask" and chosen>0 and using
    local disabled=not owned or using and not remove
    local label=remove and "卸下面具" or k=="mask" and chosen==0 and "未佩戴"
        or using and "使用中" or owned and "使用" or "未获得"
    button(p,"profile_use",label,318,872,190,function()
        if current~=c or c.list~=list or disabled then return end
        local scroll=select(2,list:GetScroll())
        local id=remove and 0 or chosen
        if commit(c,"wear",k,id) then wardrobe(c,k,id,scroll) end
    end,disabled)
    for i,key in ipairs(P.kinds) do
        local x=F.tabX(i,#P.kinds,670)
        F.bottomTab(c.root,x,1134,names[key],key==k)
        if v[key].unread~=0 then dot(c.root,x+65,1112,"profile_tab_new_"..key) end
        hot(c.root,"tab_"..key,x,1134,152,62,function()
            if current==c and c.kind~=key then wardrobe(c,key) end
        end)
    end
end

function M.open(opt)
    if current then return end
    local root=UI.Panel{id="profile_overlay",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        zIndex=170,backgroundColor={3,3,7,184},onClick=back}
    opt.root:AddChild(root)
    current={mask=root,root=F.centerPage(root),opt=opt}
    info(current)
end
return M
