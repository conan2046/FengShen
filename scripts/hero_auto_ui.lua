local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local tile=require("hero_icon")

local skin=require("hero_realm_skin")
local dialog=require("hero_dialog")
local S=require("hero_scroll_skin")
local ink,white="#254A6A","#FFFFFF"
local put,label,word,rect,btn=dialog.put,dialog.label,dialog.word,dialog.rect,dialog.button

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
    S.art(row,"qc_bg_02",269,82.5,536,163)
    S.art(row,"jb_bg_01",140,101,250,102)
    word(row,"战力",46,22,56,33,24,ink)
    local delta=tonumber(data.delta)*(tonumber(data.loss)==1 and -1 or 1)
    local rise=delta>=0
    local outline=rise and "#115B00" or "#8D0000"
    local value=label(formatDelta(delta),22,rise and {42,227,55,255} or {248,89,89,255},outline)
    value:SetStyle{textAlign="left",textStroke={width=2,color=outline}}
    put(row,value,192,22,224,34)
    if data.time then
        word(row,os.date("%m-%d %H:%M:%S",tonumber(data.time)),416,22,210,34,20,"#46688C",nil,"right")
    end
    skin.ornament(row,269,101,33,31,function(path)
        path({4,0,31,15,4,31,14,15},0x528FC0)
        path({0,15,6,11,11,15,6,19},0x528FC0)
    end)
    logItem(row,65,tonumber(data.old),tonumber(data.oldLevel))
    logItem(row,332,tonumber(data.new),tonumber(data.level))
    return row
end

local function showHistory(p,opt,list)
    if p.history then return end
    p:SetVisible(false)
    local host=assert(curtain)
    local history=put(host,UI.Panel{onClick=function()end},360,638,610,956)
    p.history=history
    local function back()
        if p.history~=history then return end
        p.history=nil
        history:Destroy()
        p:SetVisible(true)
    end
    S.frame(history,"装备日志","auto_history_close",back,62)
    S.art(history,"jb_bg_01",305,484,562,824)
    local scroll=put(history,UI.ScrollView{id="auto_history",scrollY=true,showScrollbar=false},305,484,562,820)
    if opt.setupScroll then opt.setupScroll(scroll) end
    local body=UI.Panel{width=843,alignItems="center",gap=7.5,paddingTop=12,flexShrink=0,pointerEvents="box-none"}
    for i=1,math.min(#list,cfg.logSize) do body:AddChild(logRow(list[i],i)) end
    scroll:AddChild(body)
    if #list==0 then word(history,"暂无穿戴记录",305,466,460,48,25,"#54789B") end
    word(history,"仅显示最近"..cfg.logSize.."条装备记录",305,916,490,46,24,ink)
end

function M.open(opt)
    if curtain then return end
    local g=GD.main.heroResources.gear
    local a=auto.read(g)
    local enabled=a.enabled==1
    local renew=false
    local function close()
        M.close()
        if opt.sourceBack then opt.sourceBack() end
    end
    local function change(req)
        local ok,msg=battle.change(req)
        if not ok then opt.notify(msg);return false end
        g=GD.main.heroResources.gear
        opt.refreshAuto()
        return true
    end
    local function save(on)
        if not curtain then return end
        if on and require("hero_battle_key").teaching(GD.main.heroResources) then
            opt.notify("先手动攻击，完成消耗3个封神石的教学","info")
            return
        end
        ---@type table<string,number>
        local settings={}
        for key,value in pairs(a) do settings[key]=value end
        settings.enabled=on and 1 or 0
        if change{action="autoSettings",settings=settings,renew=on and renew} then
            close()
            opt.notify(on and (enabled and "自动设置已保存" or "自动战斗已开启") or "自动战斗已关闭","success")
        end
    end
    curtain=UI.Panel{id="auto_modal",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,zIndex=420,
        backgroundColor={3,3,7,212},onClick=close}
    opt.root:AddChild(curtain)
    local p=S.titledCard(curtain,360,610,610,666,nil,"自动模式","auto_close",close,62)
    curtain.props.onClick=function() if not p.history then close() end end
    S.art(p,"qc_bg_02",305,292,560,442)
    for _,y in ipairs({155,287,420}) do rect(p,309,y,518,1.5,"#B4D2E9",nil,0) end
    local function caption(s,x,y,w,size)
        return word(p,s,x+w/2,y,w,40,size or 26,ink,nil,"left")
    end
    -- 提示位固定在上方消耗行，不挡住勾选结果。连续点按只替换这一条。
    -- 只在浮层内部按层级排序，避免底图和设置项同级重排后互相遮挡。
    local floating=UI.Panel{position="absolute",left=0,top=0,width="100%",height="100%",pointerEvents="box-none"}
    local banner=put(floating,UI.Panel{id="auto_unlock_hint",visible=false,zIndex=100,
        backgroundColor={24,57,88,218},pointerEvents="none"},305,103,608,70)
    local hint=word(banner,"",304,34,578,50,25,white)
    local target
    local go=dialog.link(banner,"auto_unlock_go","前往",539,35,108,60,25,function()
        if curtain and target then require("hero_item_access_ui").go(target) end
    end,"#A4EDFF")
    local remaining=0
    function banner:Update(dt)
        if remaining<=0 then return end
        remaining=remaining-dt
        if remaining<=0 then self:SetVisible(false)
        elseif remaining<.25 then self:SetStyle{opacity=remaining*4} end
    end
    local function showHint(message,page)
        target=page
        banner:SetStyle{pointerEvents=page and "box-none" or "none"}
        go:SetVisible(page~=nil)
        hint:SetStyle{width=(page and 466 or 578)*1.5}
        if not message then
            banner:SetVisible(false)
            remaining=0
            return false
        end
        hint:SetText(message)
        banner:SetStyle{opacity=1}
        banner:SetVisible(true)
        remaining=page and 6 or 2
        return true
    end
    local function locked(key) return showHint(auto.lockReason(GD.main.heroResources.gear,key)) end
    local popup,resetArrow
    -- 教学只读取当前草稿。关窗、反勾和未保存的次数都不能推进实际设置。
    function curtain:GuideTarget(key)
        if p.history or self:FindById("auto_stop_confirm") then return end
        if popup then
            local targetId="auto_count_"..cfg.count
            if key=="boss" and a.boss==1 and popup:FindById(targetId) then
                return targetId,"选择"..cfg.count.."次"
            end
            return
        end
        if a[key]~=1 then return "auto_"..key end
        if key=="boss" and a.count~=cfg.count then return "auto_count","点这里设置挑战次数" end
        local text=key=="boss" and "确认挑战"..cfg.count.."次，" or ""
        if enabled then return "auto_save",text.."保存设置" end
        return "auto_start",text.."开始自动"
    end
    local function hide()
        if popup then popup:Destroy();popup=nil end
        if resetArrow then resetArrow();resetArrow=nil end
    end
    local function pop(x,y,w,h,id)
        hide()
        popup=UI.Panel{position="absolute",width="100%",height="100%",zIndex=80,onClick=hide}
        floating:AddChild(popup)
        return put(popup,UI.Panel{id=id,backgroundColor="#244B70",borderWidth=2,borderRadius=9,
            borderColor="#94C7E8",onClick=hide},x,y,w,h)
    end
    local function tip(key,y,lines)
        local height=#lines*24+24
        local pane=pop(400,y-18-height/2,400,height,"auto_tip_"..key)
        ornament(pane,337,height+3,26,17,function(path)
            path({0,3,13,15,26,3},0x244B70,0x94C7E8,2)
        end)
        for i,line in ipairs(lines) do
            word(pane,line,199,21+(i-1)*24,370,25,20,white,nil,"left")
        end
    end
    local function info(key,y,lines)
        local hit=put(p,UI.Panel{id="auto_info_"..key,onClick=function()tip(key,y,lines)end},539,y,49,48)
        S.art(hit,"phb_btn_01",24,24,33,33)
    end
    local stone=require("hero_resources").item(require("hero_resources_config").rules.energyItemId)
    local function costText() return stone.nameCN.."（"..a.cost.."倍经验和掉落）" end
    local desc=caption(costText(),286,103,289,24)
    local choices={cost={},count={}}
    for _,v in ipairs(cfg.costs) do
        table.insert(choices.cost,{v.cost,tonumber(g.world)<v.world and "天命等级"..v.world.."级解锁" or nil})
    end
    for i=1,cfg.count do choices.count[i]={i} end
    local function selectBox(id,x,y,w)
        ---@type number
        local value=a[id]
        if id=="count" and enabled and a.boss==1 then value=value-(tonumber(g.autoUsed) or 0) end
        local node=put(p,UI.Panel{id="auto_"..id},x,y,w,48)
        S.art(node,"jb_btn_01",w/2,24,w,48)
        local txt=word(node,tostring(value),w*.33,23,w*.54,39,27,white,"#2B547B")
        if id=="count" and enabled then
            -- 已保存的挑战仍在消耗次数；玩家重新选过次数后保留本次草稿。
            function node:Update()
                if renew then return end
                local used=enabled and a.boss==1 and tonumber(GD.main.heroResources.gear.autoUsed) or 0
                local left=a.count-used
                if left~=value then value=left;txt:SetText(tostring(left)) end
            end
        end
        local arrow=ornament(node,w*.72,21,28,18,function(path)
            path({1,2,27,2,14,16},0xEFFAFF,0x34628B,2)
        end)
        local dot=diamond(node,w-2,2,"auto_red_"..id)
        dot:SetVisible(id=="cost" and auto.unreadCost(g))
        node.props.onClick=function()
            if id=="count" and locked("boss") then return end
            local list=choices[id]
            local h=id=="cost" and 220 or #list*52
            local pane=pop(x,y+24+h/2,w,h,"auto_options")
            pane:SetStyle{backgroundColor="#285174"}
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
                    if lock then showHint(lock,"world");return end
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
                if id=="count" then cell.guideAnchorX=.8 end
                body:AddChild(cell)
                rect(cell,(w-4)/2,step-1,w-13,1.3,"#5C88AD",nil,0)
                word(cell,tostring(chosen),(w-4)/2,step/2,w-30,42,27,lock and "#A6BACC" or white)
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
        hit.guideAnchorX=18/w
        local dim=auto.lockReason(g,key)
        local box=rect(hit,18,22,26,26,dim and "#D8E4ED" or "#FBFDFF","#6999BE",5)
        local tick=put(hit,require("ui_atlas_images").checkmark(),21,20,28,25)
        ticks[key]=tick
        tick:SetVisible(a[key]==1)
        local flag=auto.flags[key]
        local dot=flag and diamond(hit,29,11,key.."_red")
        if dot then dot:SetVisible(auto.unread(g,key)) end
        if dim then
            -- 首通或天命到期可能发生在弹窗打开期间。保留其余草稿，只刷新刚解锁的选项。
            local world,cleared=g.world,g.cleared
            function hit:Update()
                local live=GD.main.heroResources.gear
                if live.world==world and live.cleared==cleared then return end
                world,cleared=live.world,live.cleared
                if auto.lockReason(live,key) then return end
                box:SetStyle{backgroundColor="#FBFDFF"}
                if dot then dot:SetVisible(auto.unread(live,key)) end
                self.Update=nil
            end
        end
        hit.props.onClick=function()
            if locked(key) then return end
            if dot and dot:IsVisible() and change{action="autoRead",option=key} then dot:SetVisible(false) end
            a[key]=1-a[key]
            if key=="low" and a.low==0 then a.equip=0 end
            if key=="equip" and a.equip==1 then a.low=1 end
            if key=="boss" and a.boss==0 then a.stop=0 end
            if key=="stop" and a.stop==1 then a.boss=1 end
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
    check("task","自动完成任务",68,459,433)
    info("boss",329,{"每次发起自动挑战消耗一次挑战次数。","挑战成功后自动进入下一关。","挑战失败后，本关不再自动挑战首领。","勾选失败后停止时，同时关闭自动模式。","次数用完后，重新选择次数并保存可续用。"})
    info("task",459,{"消耗封神石、通关、角色升级、击败","怪物或分解装备的主线任务完成后，","按任务设置自动领取奖励。"})
    local log=put(p,UI.Panel{id="auto_log"},539,244,60,70)
    put(log,tile("rewards",3,68),30,26,45,45)
    word(log,"日志",30,55,60,24,18,white,"#28577F")
    local unread=diamond(log,47,9,"log_red")
    unread:SetVisible(tonumber(g.autoUnread)==1)
    log.props.onClick=function()
        if tonumber(g.autoUnread)==1 and change{action="autoRead",log=true} then unread:SetVisible(false) end
        showHistory(p,opt,g.autoLog or {})
    end
    local function confirmStop()
        local mask=put(assert(curtain),UI.Panel{id="auto_stop_confirm",backgroundColor={0,0,0,166},zIndex=120,
            onClick=function()end},opt.sw/3,opt.sh/3,opt.sw/1.5,opt.sh/1.5)
        local cx,cy=opt.sw/3,opt.sh/3
        local modal=S.titledCard(mask,cx,cy,522,290,nil,"提示","auto_stop_close",function()mask:Destroy()end,56)
        opt.bindPressFeedback(modal:FindById("auto_stop_close"),nil,1.05)
        word(modal,"确定要关闭自动模式吗？",261,88,470,50,28)
        word(modal,"改为手动攻击，暂停自动换装、挑战和领奖。",261,142,482,44,21,ink)
        btn(modal,"auto_stop_back","取消",145,222,true,function()mask:Destroy()end)
        btn(modal,"auto_stop_ok","确定",377,222,false,function()mask:Destroy();save(false)end)
    end
    local function enable() save(true) end
    if enabled then
        local cancel=btn(p,"auto_cancel","取消自动",190,569,true,confirmStop)
        local apply=btn(p,"auto_save","保存设置",438,569,false,enable)
        -- 首领战败可能在窗口内触发自动停止，不能让“保存设置”误开自动。
        function curtain:Update()
            if not enabled or auto.enabled(GD.main.heroResources.gear) then return end
            enabled=false
            cancel:SetVisible(false)
            apply:SetVisible(false)
            btn(p,"auto_start","开始自动",305,569,false,enable)
        end
    else btn(p,"auto_start","开始自动",305,569,false,enable) end
    word(p,"条件不足的装备将自动",284,628,247,36,22,ink,nil,"right")
    word(p,"分解",431,628,50,36,22,{144,40,29,255},nil,"left")
    p:AddChild(floating)
end

return M
