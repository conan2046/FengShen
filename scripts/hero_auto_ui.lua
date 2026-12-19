local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local tile=require("hero_icon")

local skin=require("hero_realm_skin")
local ink={74,39,19,255}
local white={255,247,210,255}
local function put(root,o,x,y,w,h)
    o:SetStyle{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,width=w*1.5,height=h*1.5}
    root:AddChild(o)
    return o
end
local function label(str,n,col,stroke)
    return UI.Label{text=str,fontSize=n,fontWeight="bold",lineHeight=1.1,fontColor=col or ink,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none",
        textStroke=stroke and {width=3,color=stroke}}
end
local function card(parent,x,y,w,h)
    local c=put(parent,UI.Panel{onClick=function()end},x,y,w,h)
    skin.paper(c,w,h)
    return c
end
local Theme=require("urhox-libs/UI/Core/Theme")
local font="realm-body"
local function word(p,s,x,y,w,h,size,color,stroke,align)
    local n=label(s,size,color,stroke)
    local weight="normal"
    local face=Theme.FontFace(font,weight)
    n:SetStyle{fontFamily=font,fontWeight=weight}
    if stroke then n:SetStyle{textStroke={width=size>27 and 2.8 or 1.8,color=stroke}} end
    while size>10 and UI.MeasureTextWidth(s,Theme.FontSize(size),face)>w*1.5-3 do size=size-.5 end
    n:SetStyle{fontSize=size,textAlign=align or "center",fontWeight=weight}
    return put(p,n,x,y,w,h)
end
local function rect(p,x,y,w,h,bg,border,r)
    return put(p,UI.Panel{backgroundColor=bg,borderColor=border,borderWidth=border and 2.5 or 0,
        borderRadius=r or 4,pointerEvents="none"},x,y,w,h)
end

local cfg=require("hero_auto_config")
local auto=require("hero_auto")
local battle=require("hero_gear_battle")
local ornament=skin.ornament
local diamond=require("hero_auto_fx").diamond
local M={}
local curtain
function M.active() return curtain~=nil end
function M.close()
    if curtain then curtain:Destroy();curtain=nil end
end

local function formatDelta(value)
    if value==0 then return "" end
    local sign=value>0 and "+" or "-"
    local n=math.abs(value)
    for _,unit in ipairs({{1000000000000,"兆"},{100000000,"亿"},{10000,"万"}}) do
        local d=unit[1]
        if n>=math.max(100000,d) then
            local frac=string.format("%02d",(n%d)*100//d):gsub("0+$","")
            return sign..(n//d)..(frac=="" and "" or "."..frac)..unit[2]
        end
    end
    return sign..n
end

local function logItem(row,x,cid,level)
    if not cid or cid==0 then return end
    local spec=require("hero_gear").item(cid)
    if not spec then return end
    local item=require("hero_gear_view").card{configId=cid,level=level,quality=spec.quality,slot=spec.slot,attrs={}}
    local frame=rect(row,x,100,82,82,nil,nil,0)
    frame:SetStyle(require("hero_art").frame("helmet",spec.quality))
    put(row,UI.Panel{backgroundImage=item.icon,backgroundFit="contain",pointerEvents="none"},x,100,70,70)
    if level then word(row,level.."级",x,127,74,23,17,{255,249,223,255},"#281611","right") end
    for i,text in ipairs({item.name,"【"..item.qualityName.."】"}) do
        local line=label(text,math.min(20,math.floor(130/utf8.len(text))),item.palette.fill,item.palette.outline)
        line:SetStyle{fontWeight="bold",textAlign="left",textStroke={width=2,color=item.palette.outline}}
        put(row,line,x+116,75+(i-1)*32,138,31)
    end
end

local function logRow(data,index)
    local row=UI.Panel{id="auto_history_"..index,width=807,height=247.5,flexShrink=0,pointerEvents="none"}
    rect(row,269,82.5,536,163,{255,244,219,40},{121,95,60,85},1)
    rect(row,140,101,250,102,{85,56,26,31},nil,0)
    word(row,"战力",46,22,56,33,24)
    local delta=tonumber(data.delta)*(tonumber(data.loss)==1 and -1 or 1)
    local rise=delta>=0
    local outline=rise and "#115B00" or "#8D0000"
    local value=label(formatDelta(delta),22,rise and {42,227,55,255} or {248,89,89,255},outline)
    value:SetStyle{textAlign="left",textStroke={width=2,color=outline}}
    put(row,value,192,22,224,34)
    if data.time then
        word(row,os.date("%m-%d %H:%M:%S",tonumber(data.time)),416,22,210,34,20,{108,79,49,255},nil,"right")
    end
    skin.ornament(row,269,101,33,31,function(path)
        path({4,0,31,15,4,31,14,15},0x8d7352)
        path({0,15,6,11,11,15,6,19},0x8d7352)
    end)
    logItem(row,65,tonumber(data.old),tonumber(data.oldLevel))
    logItem(row,332,tonumber(data.new),tonumber(data.level))
    return row
end

local function showHistory(p,opt,list)
    if p.history then return end
    p:SetVisible(false)
    p.heading:SetVisible(false)
    local host=assert(curtain)
    local history=card(host,360,638,610,956)
    p.history=history
    skin.ribbon(history,610)
    word(history,"装备日志",305,1,230,52,34,white,"#371228")
    local function back()
        if p.history~=history then return end
        p.history=nil
        history:Destroy()
        p:SetVisible(true)
        p.heading:SetVisible(true)
    end
    local button=put(history,UI.Panel{id="auto_history_close",onClick=back},579,29,48,48)
    word(button,"×",24,22,46,44,42,{136,84,42,255})
    rect(history,305,466,562,856,{82,55,27,36},nil,1)
    local scroll=put(history,UI.ScrollView{id="auto_history",scrollY=true,showScrollbar=false},305,466,562,852)
    if opt.setupScroll then opt.setupScroll(scroll) end
    local body=UI.Panel{width=843,alignItems="center",gap=7.5,paddingTop=12,flexShrink=0,pointerEvents="box-none"}
    for i=1,math.min(#list,cfg.logSize) do body:AddChild(logRow(list[i],i)) end
    scroll:AddChild(body)
    if #list==0 then word(history,"暂无穿戴记录",305,466,460,48,25,{108,79,49,255}) end
    word(history,"仅显示最近"..cfg.logSize.."条装备记录",305,916,490,46,24)
end

function M.open(opt)
    if curtain then return end
    local g=GD.main.heroResources.gear
    local a=auto.read(g)
    local enabled=a.enabled==1
    local used=tonumber(g.autoUsed) or 0
    local renew=false
    local close=M.close
    local function change(req)
        local ok,msg=battle.change(req)
        if not ok then opt.notify(msg);return false end
        g=GD.main.heroResources.gear
        opt.refreshAuto()
        return true
    end
    local function save(on)
        if not curtain then return end
        ---@type table<string,number>
        local settings={}
        for key,value in pairs(a) do settings[key]=value end
        settings.enabled=on and 1 or 0
        if change{action="autoSettings",settings=settings,renew=on and renew} then
            close()
            opt.notify(on and (enabled and "自动设置已保存" or "自动战斗已开启") or "自动战斗已关闭","success")
        end
    end
    local nvg=UI.GetNVGContext()
    if nvgFindFont(nvg,font)<0 then assert(nvgCreateFont(nvg,font,"Fonts/MiSans-Regular.ttf")>=0) end
    curtain=UI.Panel{id="auto_modal",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,zIndex=420,
        backgroundColor={3,3,7,212},onClick=close}
    opt.root:AddChild(curtain)
    local p=card(curtain,360,610,610,708)
    curtain.props.onClick=function() if not p.history then close() end end
    skin.ribbon(p,610)
    p.heading=word(curtain,"自动模式",360,257,230,52,34,white,"#371228")
    p.heading:SetStyle{zIndex=1}
    local closeBtn=put(p,UI.Panel{id="auto_close",onClick=close},579,29,48,48)
    word(closeBtn,"×",24,22,46,44,42,{136,84,42,255})
    rect(p,305,304,560,502,{89,53,23,42},nil,1)
    for _,y in ipairs({155,287,462}) do rect(p,309,y,518,1.5,{111,78,44,70},nil,0) end
    local function caption(s,x,y,w,size)
        return word(p,s,x+w/2,y,w,40,size or 26,ink,nil,"left")
    end
    -- 提示位固定在上方消耗行，不挡住勾选结果。连续点按只替换这一条。
    local banner=put(p,UI.Panel{id="auto_unlock_hint",visible=false,zIndex=100,
        backgroundColor={33,21,12,188},pointerEvents="none"},305,103,608,70)
    local hint=word(banner,"",304,34,578,50,25,white)
    local remaining=0
    function banner:Update(dt)
        if remaining<=0 then return end
        remaining=remaining-dt
        if remaining<=0 then self:SetVisible(false)
        elseif remaining<.25 then self:SetStyle{opacity=remaining*4} end
    end
    local function showHint(message)
        if not message then
            banner:SetVisible(false)
            remaining=0
            return false
        end
        hint:SetText(message)
        banner:SetStyle{opacity=1}
        banner:SetVisible(true)
        remaining=2
        return true
    end
    local function locked(key) return showHint(auto.lockReason(g,key)) end
    local popup,resetArrow
    local function hide()
        if popup then popup:Destroy();popup=nil end
        if resetArrow then resetArrow();resetArrow=nil end
    end
    local function pop(x,y,w,h,id)
        hide()
        popup=UI.Panel{position="absolute",width="100%",height="100%",zIndex=80,onClick=hide}
        p:AddChild(popup)
        return put(popup,UI.Panel{id=id,backgroundColor={61,42,22,252},borderWidth=3,borderRadius=3,
            borderColor={153,113,68,255},onClick=hide},x,y,w,h)
    end
    local function tip(key,y,lines)
        local height=#lines*24+24
        local pane=pop(400,y-18-height/2,400,height,"auto_tip_"..key)
        ornament(pane,337,height+3,26,17,function(path)
            path({0,3,13,15,26,3},0x3d2a16,0x997144,2)
        end)
        for i,line in ipairs(lines) do
            word(pane,line,199,21+(i-1)*24,370,25,20,white,nil,"left")
        end
    end
    local function info(key,y,lines)
        local hit=put(p,UI.Panel{id="auto_info_"..key,onClick=function()tip(key,y,lines)end},539,y,49,48)
        rect(hit,24,24,24,24,{230,213,187,255},{107,75,57,255},13)
        word(hit,"i",24,23,16,24,20,{88,55,37,255})
    end
    local stone=require("hero_resources").item(require("hero_resources_config").rules.energyItemId)
    local function costText() return stone.nameCN.."（"..a.cost.."倍经验和掉落）" end
    local desc=caption(costText(),286,103,289,24)
    local choices={cost={},count={}}
    for _,v in ipairs(cfg.costs) do
        table.insert(choices.cost,{v.cost,tonumber(g.world)<v.world and "世界等级"..v.world.."级解锁" or nil})
    end
    for i=1,cfg.count do choices.count[i]={i} end
    local function selectBox(id,x,y,w)
        ---@type number
        local value=a[id]
        if id=="count" and enabled and a.boss==1 then value=value-used end
        local node=put(p,UI.Panel{id="auto_"..id,backgroundColor={113,86,74,255},borderWidth=3,
            borderColor={74,44,35,255},borderRadius=2},x,y,w,48)
        local txt=word(node,tostring(value),w*.33,21,w*.54,39,27,{255,238,185,255})
        local arrow=ornament(node,w*.72,21,28,18,function(path)
            path({1,2,27,2,14,16},0xdeb698,0x4e3126,2)
        end)
        local dot=diamond(node,w-2,2,"auto_red_"..id)
        dot:SetVisible(id=="cost" and auto.unreadCost(g))
        node.props.onClick=function()
            if id=="count" and locked("boss") then return end
            local list=choices[id]
            local h=id=="cost" and 220 or #list*52
            local pane=pop(x,y+24+h/2,w,h,"auto_options")
            pane:SetStyle{backgroundColor={103,79,68,255}}
            arrow:SetStyle{rotate=180,transformOrigin="center"}
            resetArrow=function() arrow:SetStyle{rotate=0} end
            local scroll=put(pane,UI.ScrollView{id="auto_choices",scrollY=true,showScrollbar=false},w/2-2,h/2-2,w-4,h-4)
            if opt.setupScroll then opt.setupScroll(scroll) end
            local body=UI.Panel{width=(w-4)*1.5,flexShrink=0,pointerEvents="box-none"}
            local top=0
            local step=id=="cost" and 60 or 52
            for i,row in ipairs(list) do
                local chosen,lock=row[1],row[2]
                if a[id]==chosen then top=(i-1)*step end
                local function choose()
                    if lock then showHint(lock);return end
                    if id=="cost" and auto.unreadCost(g,chosen) then
                        if not change{action="autoRead",cost=chosen} then return end
                        dot:SetVisible(auto.unreadCost(g))
                    end
                    a[id]=chosen
                    if id=="count" then renew=true end
                    txt:SetText(tostring(chosen))
                    if id=="cost" then desc:SetText(costText()) end
                    banner:SetVisible(false)
                    hide()
                end
                local cell=UI.Panel{id="auto_"..id.."_"..chosen,onClick=choose,width="100%",height=step*1.5,flexShrink=0}
                body:AddChild(cell)
                rect(cell,(w-4)/2,step-1,w-13,1.3,{163,131,108,255},nil,0)
                word(cell,tostring(chosen),w*.33,step/2-1,w*.55,42,27,lock and {176,161,151,255} or {255,238,185,255})
                if id=="cost" and auto.unreadCost(g,chosen) then diamond(cell,w-15,12,"auto_cost_red_"..chosen) end
            end
            scroll:AddChild(body)
            if top>0 then
                function body:Update()
                    if scroll:GetLayout().h>0 then
                        scroll:SetScroll(0,math.min(top,#list*step-h+4)*1.5)
                        self.Update=nil
                    end
                end
            end
        end
    end
    caption("单次消耗",54,103,116)
    selectBox("cost",222,103,97)
    local ticks={}
    local function check(key,txt,x,y,w)
        local hit=put(p,UI.Panel{id="auto_"..key},x+w/2-18,y,w,44)
        local dim=key=="boss" and auto.lockReason(g,key)
        rect(hit,18,22,24,24,dim and {84,75,68,255} or {22,13,10,255},{106,67,43,255},1)
        local tick=ornament(hit,21,20,28,25,function(path)
            path({1,12,5,8,12,15,26,1,28,4,12,24},0x79bd32,0x253314,1.4)
        end)
        ticks[key]=tick
        tick:SetVisible(a[key]==1)
        local flag=auto.flags[key]
        local dot=flag and diamond(hit,29,11,key.."_red")
        if dot then dot:SetVisible(auto.unread(g,key)) end
        hit.props.onClick=function()
            if locked(key) then return end
            if dot and dot:IsVisible() and change{action="autoRead",option=key} then dot:SetVisible(false) end
            a[key]=1-a[key]
            if key=="low" and a.low==0 then a.equip=0 end
            if key=="equip" and a.equip==1 then a.low=1 end
            if key=="boss" and a.boss==0 then a.stop,a.skip=0,0 end
            if (key=="stop" or key=="skip") and a[key]==1 then a.boss=1 end
            for k,t in pairs(ticks) do t:SetVisible(a[k]==1) end
        end
        word(hit,txt,58+(w-59)/2,22,w-59,40,26,ink,nil,"left")
    end
    check("low","自动分解低战力装备",68,196,420)
    check("equip","自动替换高战力装备",120,247,400)
    check("boss","自动挑战首领",68,330,217)
    selectBox("count",326,330,105)
    caption("次",393,330,45)
    check("stop","挑战失败后停止“自动模式”",120,383,422)
    check("skip","快速跳过章节",120,426,388)
    check("task","自动完成任务",68,501,433)
    info("boss",329,{"挑战成功后自动进入下一关。","发起一次扣一次，跳过的关卡不扣次数。","挑战失败后，本关不再自动挑战首领。","勾选失败后停止时，同时关闭自动模式。","次数用完后，重新选择次数并保存可续用。"})
    info("skip",426,{"开启后"..cfg.seconds.."秒内击败当前首领，即可跳到","当前章节最后一关。若已在章节末关，","则跳到下一章节最后一关。跳过的关卡","逐关补发全部普通通关奖励。"})
    info("task",501,{"消耗混沌石、通关、角色升级、击败","怪物或分解装备的主线任务完成后，","按任务设置自动领取奖励。"})
    local log=put(p,UI.Panel{id="auto_log"},539,244,60,70)
    put(log,tile("rewards",3,68),30,26,45,45)
    word(log,"日志",30,55,60,24,18,white,"#5E371D")
    local unread=diamond(log,47,9,"log_red")
    unread:SetVisible(tonumber(g.autoUnread)==1)
    log.props.onClick=function()
        if tonumber(g.autoUnread)==1 and change{action="autoRead",log=true} then unread:SetVisible(false) end
        showHistory(p,opt,g.autoLog or {})
    end
    local function btn(parent,id,text,x,y,cancel,callback)
        local item=put(parent,UI.Panel{id=id,onClick=callback},x,y,177,66)
        if cancel then
            ornament(item,88.5,33,177,66,function(path,box)
                box(1,1,175,64,5,0xc99a48,0x4c3018,2.3,0xa77936)
                box(5,5,167,55,2,nil,0xedc672,1)
                for _,s in ipairs({10,167}) do
                    path({s,22,s,44},nil,0x805221,1.7)
                    path({s-3,14,s,10,s+3,14,s,18},0x815627)
                    path({s-3,52,s,48,s+3,52,s,56},0x815627)
                end
            end)
        else skin.confirm(item) end
        word(item,text,88.5,33,160,53,33,{255,237,210,255},cancel and "#5B3816" or "#45201A")
    end
    local function confirmStop()
        local mask=put(assert(curtain),UI.Panel{id="auto_stop_confirm",backgroundColor={0,0,0,166},zIndex=120,
            onClick=function()end},opt.sw/3,opt.sh/3,opt.sw/1.5,opt.sh/1.5)
        local cx,cy=opt.sw/3,opt.sh/3
        local modal=card(mask,cx,cy,522,290)
        skin.ribbon(modal,522)
        word(mask,"提示",cx,cy-145,200,48,32,white,"#371228")
        word(modal,"确定要关闭自动模式吗？",261,88,470,50,28)
        word(modal,"关闭后，自动换装、挑战和领奖将暂停。",261,142,482,44,23,{104,66,41,255})
        btn(modal,"auto_stop_back","取消",145,222,true,function()mask:Destroy()end)
        btn(modal,"auto_stop_ok","确定",377,222,false,function()mask:Destroy();save(false)end)
    end
    local function enable() save(true) end
    if enabled then
        btn(p,"auto_cancel","取消自动",190,611,true,confirmStop)
        btn(p,"auto_save","保存设置",438,611,false,enable)
    else btn(p,"auto_start","开始自动",305,611,false,enable) end
    word(p,"条件不足的装备将自动",284,670,247,36,22,ink,nil,"right")
    word(p,"分解",431,670,50,36,22,{144,40,29,255},nil,"left")
end

return M
