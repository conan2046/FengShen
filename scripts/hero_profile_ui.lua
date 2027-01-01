-- 个人信息和个性化设置共用遮罩，选择仅预览，实际佩戴走装备存档事务。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Audio=require("audio")
local P=require("hero_profile")
local Art=require("hero_profile_art")
local D=require("hero_dialog")
local Blue=require("hero_scroll_skin")
local F=require("hero_fullscreen")
local Battle=require("hero_gear_battle")
local dot=require("hero_auto_fx").diamond
local button=require("hero_pet_detail").parts.button
local put,text=D.put,F.text
local ink,muted,green="#213F61","#396489","#147259"
local names={personal="个人",mask="面具",frame="头像框",title="称号"}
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
    if c.mailEditor then require("hero_mail_compose").close(c) end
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
local function leave()
    if not current then return end
    local back=current.opt.sourceBack
    M.close()
    if back then back() end
end
local function window(c,title,v)
    unmount(c)
    c.list=nil
    c.root:ClearChildren()
    local p=Blue.floatingCard(c.root,360,640,636,924,"profile_window",title,"profile_close",leave,c.opt.bindPressFeedback)
    local count=#P.kinds+1
    for i=1,count do
        local key=i==1 and "personal" or P.kinds[i-1]
        local selected=key==(c.kind or "personal")
        local x=F.tabX(i,count,670)
        F.bottomTab(c.root,x,1134,names[key],selected)
        if v[key] and v[key].unread~=0 then dot(c.root,x+65,1112,"profile_tab_new_"..key) end
        hot(c.root,"tab_"..key,x,1134,152,62,function()
            if current~=c or selected then return end
            if key=="personal" then info(c) else wardrobe(c,key) end
        end)
    end
    return p
end

local function volume(p,c,kind,label,y)
    local initial=Audio.Volume(kind)
    text(p,label,93,y,90,52,25,ink)
    local value=text(p,tostring(initial),549,y,80,44,23,muted)
    put(p,UI.Slider{id="profile_"..kind,min=0,max=100,step=1,value=initial,trackHeight=18,
        thumbSize=42,trackBgColor={48,92,133,255},trackFillColor={235,154,43,255},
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
    local host=put(p,UI.Panel{pointerEvents="box-none"},463,453,240,62)
    local function draw()
        host:ClearChildren()
        for i,s in ipairs({"关","开"}) do
            local show=i==2
            local selected=show==(GD.main.showDamage~=false)
            local x=i==1 and 65 or 175
            Blue.actionFace(host,x,31,104,49,not selected)
            Blue.actionLabel(host,s,x,31,90,44,23,not selected)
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
local function identity(p,opt)
    local fields=put(p,UI.Panel{id="profile_identity",pointerEvents="box-none"},318,125,636,250)
    local previousId,previousName
    local function refresh(open)
        local uid,nick=opt.readIdentity(open)
        if uid==previousId and nick==previousName then return end
        previousId,previousName=uid,nick
        fields:ClearChildren()
        D.word(fields,nick,408,76,320,50,32,ink)
        D.word(fields,uid and ("ID  "..tostring(uid)) or "本地角色",uid and 373 or 408,218,264,36,23,muted)
        if uid then
            Blue.actionFace(fields,550,218,76,38,true)
            Blue.actionLabel(fields,"复制",550,217,72,36,19,true)
            hot(fields,"copy",550,218,80,46,opt.copyId)
        end
    end
    refresh(true)
    function fields:Update() refresh(false) end
end
info=function(c)
    c.kind=nil
    local v=P.view(GD.main.heroResources.gear)
    local p=window(c,"个人信息",v)
    local actor=GD.main.heroResources.actor
    Art.avatar(p,136,117,142,v.mask.wear,v.frame.wear)
    if v.title.wear>0 then Art.title(p,136,196,174,v.title.wear) end
    hot(p,"customize",136,139,194,202,function() wardrobe(c,"mask") end)
    identity(p,c.opt)
    text(p,actor.level.."级",408,123,292,38,22,muted)
    local power=D.powerBadge(p,408,162,254,"战力 ","profile_power")
    power:SetPower(require("hero_power").calculate(Battle.panel()))
    text(p,"个人设置",318,265,185,37,24,ink)
    for _,x in ipairs({146,490}) do D.rect(p,x,265,187,1,"#8EBADA") end
    Blue.art(p,"js_bg_02",318,391,574,200)
    volume(p,c,"music","音乐",327)
    volume(p,c,"sfx","音效",387)
    D.rect(p,318,418,507,1,"#8EBADA")
    text(p,"伤害数字",120,453,137,44,25,ink)
    damage(p,c)
    local settings=put(p,UI.Panel{pointerEvents="box-none"},318,654,574,304)
    c.release=c.opt.mountSettings(settings,c)
    D.rect(p,318,815,556,1,"#8EBADA")
    text(p,"外观总加成   "..v.count.."/"..v.total,318,842,500,42,24,ink)
    effects(p,318,882,v,green)
end

local function commit(c,op,k,id,price)
    if current~=c or c.busy then return false end
    c.busy=true
    local ok,r=Battle.change{action="profile",op=op,kind=k,id=id,price=price}
    c.busy=false
    if not ok then c.opt.notify(r);return false end
    if op=="exchange" then c.opt.titleChanged() end
    if c.opt.syncPortrait then c.opt.syncPortrait() end
    return true
end
local function condition(row)
    if row.price then
        local balance=tonumber(GD.main.heroResources.items[tostring(require("hero_coupon_config").id)]) or 0
        return ("广告券  %d / %d　兑换后永久生效"):format(balance,row.price)
    end
    return "通关封神路 "..require("hero_campaign").label(row.cleared).." 获得"
end
local function grid(c,p,v,k,chosen,offset)
    local cols=k=="title" and 2 or k=="frame" and 4 or 5
    local w,h=560/cols,k=="frame" and 136 or k=="title" and 108 or 113
    local rows=P.config[k]
    Blue.art(p,"js_bg_02",318,585,566,422)
    local list=put(p,UI.ScrollView{id="profile_list",scrollY=true,showScrollbar=false},318,585,560,410)
    c.opt.setupScroll(list)
    local first=k=="mask" and 1 or 0
    local body=UI.Panel{width=840,height=math.ceil((#rows+1-first)/cols)*h*1.5,flexShrink=0,pointerEvents="box-none"}
    list:AddChild(body)
    for id=first,#rows do
        local row=rows[id]
        local index=id-first
        local x,y=(index%cols+.5)*w,(index//cols+.5)*h
        local owned=id==0 or P.owned(GD.main.heroResources.gear,row)
        local selected=id==chosen
        local cw,ch=w-8,h-8
        Blue.art(body,"jb_bg_01",x,y,cw,ch)
        if k=="title" then
            if id==0 then text(body,defaults[k],x,y,212,40,23,ink)
            else Art.title(body,x,y,216,id) end
        elseif k=="mask" then
            Art.mask(body,x,y,90,id)
        else
            Art.avatar(body,x,y,116,v.mask.wear,id)
        end
        if not owned then
            D.rect(body,x,y,cw-4,ch-4,{25,49,76,94},nil,10)
            F.glyph(body,35,x+cw/2-19,y+ch/2-19,27)
        elseif id==v[k].wear then
            -- 按格宽限制两侧装饰，底部与选中框保留 3 像素间距。
            local badgeW=math.min(144,cw-4)
            local badgeH=badgeW*33/144
            put(body,UI.Panel{backgroundImage="atlas:common:image__cb_ys_01",
                backgroundFit="contain",pointerEvents="none"},x,y+ch/2-3-badgeH/2,badgeW,badgeH)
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

wardrobe=function(c,k,chosen,offset,confirm)
    c.kind=k
    local v=P.view(GD.main.heroResources.gear)
    chosen=chosen or v[k].wear
    local row=P.config[k][chosen]
    local owned=not row or P.owned(GD.main.heroResources.gear,row)
    local using=chosen==v[k].wear
    local p=window(c,"个性化设置",v)
    local function preview(kind) return kind==k and chosen or v[kind].wear end
    Art.avatar(p,318,114,148,preview("mask"),preview("frame"))
    local title=preview("title")
    if title>0 then Art.title(p,318,203,167,title) end
    text(p,row and row.nameCN or defaults[k],318,title>0 and 258 or 221,535,42,26,ink)
    text(p,not row and "默认外观" or owned and "已获得 · 永久生效" or condition(row),318,
        title>0 and 296 or 266,538,39,21,owned and green or muted)
    if row then effects(p,318,339,row,owned and green or muted)
    else text(p,"更换外观不影响已获得的属性",318,328,531,40,21,muted) end
    grid(c,p,v,k,chosen,offset)
    local list=c.list
    text(p,"已获得  "..v[k].count.."/"..#P.config[k],318,823,426,34,20,muted)
    local remove=k=="mask" and chosen>0 and using
    local exchange=k=="title" and not owned
    local disabled=not owned and not exchange or using and not remove
    local label=remove and "卸下面具" or k=="mask" and chosen==0 and "未佩戴"
        or using and "使用中" or owned and "使用" or "未获得"
    if exchange then
        label=confirm and "确认兑换" or row.price.." 券兑换"
        if confirm then
            button(p,"profile_cancel","取消",210,872,185,function()
                if current==c and c.list==list then wardrobe(c,k,chosen,select(2,list:GetScroll())) end
            end)
        end
    end
    button(p,"profile_use",label,exchange and confirm and 426 or 318,872,190,function()
        if current~=c or c.list~=list or disabled then return end
        local scroll=select(2,list:GetScroll())
        if exchange then
            local balance=tonumber(GD.main.heroResources.items[tostring(require("hero_coupon_config").id)]) or 0
            if balance<row.price then return require("hero_item_access_ui").coupon(row.price) end
            if not confirm then wardrobe(c,k,chosen,scroll,true);return end
            if c.busy then return end
            c.busy=true
            local req={action="profile",op="exchange",kind=k,id=chosen,price=row.price,day=Battle.day(),now=Battle.now()}
            require("hero_coupon_online").pay("gear",req,function(ok,result)
                c.busy=false
                if current~=c then return end
                if not ok then c.opt.notify(result);return end
                c.opt.titleChanged()
                if c.opt.syncPortrait then c.opt.syncPortrait() end
                c.opt.notify("已永久获得「"..row.nameCN.."」")
                wardrobe(c,k,chosen,scroll)
            end)
            return
        end
        local id=remove and 0 or chosen
        if commit(c,"wear",k,id) then wardrobe(c,k,id,scroll) end
    end,disabled)
end

function M.open(opt,tab)
    if current then return end
    local root=UI.Panel{id="profile_overlay",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        zIndex=170,backgroundColor={3,3,7,184},onClick=leave}
    opt.root:AddChild(root)
    current={mask=root,root=F.centerPage(root),opt=opt}
    if tab=="title" then wardrobe(current,"title") else info(current) end
end
return M
