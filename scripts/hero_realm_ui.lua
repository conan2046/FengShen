local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local tile=require("hero_icon")
local view=require("hero_reward_view")
local S=require("hero_scroll_skin")
local ink="#23486C"
local white={255,247,210,255}
local function put(root,o,x,y,w,h)
    o:SetStyle{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,width=w*1.5,height=h*1.5}
    root:AddChild(o)
    return o
end
local function label(str,n,col,stroke)
    return UI.Label{text=str,fontSize=n,fontWeight="bold",lineHeight=1.1,fontColor=col or ink,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none",
        textStroke=stroke and {width=1.5,color=stroke}}
end
local Theme=require("urhox-libs/UI/Core/Theme")
local font="sans"
local function word(p,s,x,y,w,h,size,color,stroke,align)
    local n=label(s,size,color,stroke)
    local weight="normal"
    local face=Theme.FontFace(font,weight)
    n:SetStyle{fontFamily=font,fontWeight=weight}
    while size>10 and UI.MeasureTextWidth(s,Theme.FontSize(size),face)>w*1.5-3 do size=size-.5 end
    n:SetStyle{fontSize=size,textAlign=align or "center",fontWeight=weight}
    return put(p,n,x,y,w,h)
end
local function rect(p,x,y,w,h,bg,border,r)
    return put(p,UI.Panel{backgroundColor=bg,borderColor=border,borderWidth=border and 2.5 or 0,
        borderRadius=r or 4,pointerEvents="none"},x,y,w,h)
end
local function beam(host,x,y,w,h,img)
    return put(host,UI.Panel{pointerEvents="none",backgroundFit="fill",
        backgroundImage="image/effects/attr_flash/"..img.."_rgba.png"},x,y,w,h)
end
local function sparkle(host,x,y,size,period,dx,dy)
    local o=beam(host,x,y,size,size,"soraka_heal_sparkle")
    o:Animate{loop=true,duration=period,keyframes={[0]={opacity=.15,translateX=0,translateY=0},
        [.58]={opacity=1,translateX=dx*.62,translateY=dy*.62},[1]={opacity=.15,translateX=dx,translateY=dy}}}
end
local function claimable(host,y)
    local edge=rect(host,88,y,84,84,{255,209,52,18},{255,233,130,255},2)
    edge:Animate{loop=true,duration=1.32,keyframes={[0]={opacity=.24},[.5]={opacity=1},[1]={opacity=.24}}}
end
local function compare(p,offset,a,b)
    local function badge(x,name,index)
        put(p,UI.Panel{backgroundImage="atlas:common:image__hero_realm__dj_ys_0"..index,backgroundFit="sliced",
            backgroundSlice={12,18,12,18},pointerEvents="none"},x,offset+91,228,58).atlasSliceScale=1.5
        word(p,name,x,offset+91,190,46,28,"#FFFFFF",index==1 and "#214369" or "#822E2B")
    end
    local function arrow(y)
        put(p,UI.Panel{backgroundImage="atlas:common:image__hero_realm__dj_ys_03",backgroundFit="contain",
            pointerEvents="none"},314,offset+y,32,26)
    end
    badge(164,a.name,1)
    badge(464,b and b.name or "已满阶",2)
    arrow(91)
    S.art(p,"qc_bg_02",314,offset+271,560,242)
    S.art(p,"df_ys_16",180,offset+180,258,43)
    S.art(p,"df_ys_16",454,offset+180,258,43)
    word(p,"等级上限 "..a.cap.."级",180,offset+180,248,41,24,"#FFFFFF","#254D78")
    word(p,b and "等级上限 "..b.cap.."级" or "已达上限",454,offset+180,248,41,24,"#FFECAD","#254D78")

    for i,key in ipairs({6,4,5}) do
        local prefix=({"生命 ","攻击 ","防御 "})[i]
        local y=203+43*i
        word(p,prefix..a[key],209,offset+y,219,40,26,ink,nil,"left")
        if b then word(p,prefix..b[key],488,offset+y,219,40,26,{37,111,29,255},nil,"left") end
        arrow(y-2)
    end
end
local function layer(opt,id,close)
    local o=UI.Panel{id=id,position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        zIndex=420,backgroundColor={3,3,7,215},onClick=close}
    opt.root:AddChild(o)
    return o
end
local realm=require("hero_realm")
local battle=require("hero_gear_battle")
local rewards=require("hero_reward_ui")
local M={}
local dialog,finish,options,deadline,refreshTasks
local function description(t)
    if t.kind==2 then return "角色等级达到"..t.target.."级" end
    if t.kind==3 then return "天命等级达到"..t.target.."级" end
    if t.kind==5 then return "通关 "..require("hero_campaign").label(t.stage) end
    if t.kind==7 then return "消耗"..t.target.."体力" end
    return "击杀"..t.target.."只怪物"
end
function M.active() return dialog~=nil end
function M.close()
    if finish then finish:Destroy();finish=nil end
    if dialog then dialog:Destroy();dialog=nil end
    deadline,options,refreshTasks=nil,nil,nil
end
function M.tick()
    if not dialog or finish or rewards.isOpen(options.root) then return end
    if deadline and battle.now()>=deadline then
        deadline=nil
        M.open(options)
    elseif refreshTasks then
        refreshTasks()
    end
end
function M.open(opt)
    local raw=GD.main.heroResources
    if not raw or not raw.gear then return end
    if raw.gear.endsAt and tonumber(raw.gear.endsAt)<=battle.now() then
        local ok,msg=battle.change({action="world"})
        if not ok then opt.notify(msg);return end
    end
    M.close()
    local st=require("hero_resource_save").read(GD.main)
    local data=realm.view(st)
    options,deadline=opt,st.gear.endsAt
    local root=opt.root
    local window
    local function close()
        if dialog~=window then return end
        M.close()
        if opt.sourceBack then opt.sourceBack() end
    end
    local function success(previous,current)
        local function dismiss() if finish then finish:Destroy();finish=nil end end
        finish=layer(opt,"realm_finish",dismiss)
        local p=S.titledCard(require("hero_fullscreen").centerPage(finish),360,640,623,440,nil,"晋升成功","realm_finish_close",dismiss,56)
        p.props.onClick=dismiss
        compare(p,9,previous,current)
        local fx=put(p,UI.Panel{id="realm_success_fx",pointerEvents="none"},311.5,227.5,623,440)
        for i=1,12 do
            local a=i*math.pi/6
            local x,y=math.cos(a),math.sin(a)
            local o=beam(fx,311.5+x*260,218+y*196,47,47,"soraka_heal_sparkle")
            o:Animate{duration=1.08,keyframes={[0]={opacity=0},[.29]={opacity=1,translateX=x*36,translateY=y*24},
                [1]={opacity=0,translateX=x*111,translateY=y*88}}}
        end
        beam(fx,311.5,40,420,91,"guangxian_43"):Animate{duration=.95,keyframes={
            [0]={opacity=0,translateY=70},[.25]={opacity=.76,translateY=21},[1]={opacity=0,translateY=-80}}}
        for i=1,3 do sparkle(fx,80+111*i,3,40,1.1+i*.24,18,-36) end
    end
    dialog=layer(opt,"realm_view",close)
    window=dialog
    local p=S.titledCard(require("hero_fullscreen").centerPage(dialog),360,675,628,874,nil,"境界晋升","realm_close",close,56)
    compare(p,0,data.rank,data.next)
    S.art(p,"jb_bg_01",314,570,560,330)
    local function submit(action,id)
        if dialog~=window or finish or rewards.isOpen(root) then return end
        local ok,result=battle.change({action=action,title=data.rank.id,task=id})
        if not ok then opt.notify(result);return end
        if result.duplicate then return end
        if result.previous then opt.changed(action) else require("gameui").RefreshHeroHome() end
        M.open(opt)
        if result.previous then success(result.previous,result.current)
        else rewards.enqueue(root,true,result) end
    end
    local function task(i,t)
        local got,ready=t.claimed,t.ready
        local x=314+(i-2)*188
        local node=put(p,UI.Panel{id="realm_task_"..i},x,544,176,256)
        S.art(node,"qc_bg_02",88,128,176,256)
        local iconY,barY,actionY=96,168,220
        word(node,description(t),88,26,160,31,20)
        local drops=require("hero_drops").fixed(t.rewards,st.actor.profession)
        local g=drops[1]
        local reward=view.describe(g.itemId)
        local red=g.itemId==105
        rect(node,88,iconY,88,88,red and {106,26,14,255} or {76,48,9,255},{65,34,15,255},1)
        rect(node,88,iconY,83,83,{0,0,0,0},red and {255,71,27,255} or {255,212,63,255},1)
        rect(node,88,iconY,77,77,{0,0,0,0},red and {69,19,7,255} or {71,38,5,255},1)
        put(node,tile("rewards",reward.icon,97.5),88,iconY,65,65)
        require("hero_item_fx").attach(node,reward,88,88,iconY)
        if got then
            rect(node,88,iconY,85,85,{17,7,3,108})
            put(node,require("ui_atlas_images").checkmark(),87,iconY-4,55,46)
        elseif ready then
            claimable(node,iconY)
        end
        word(node,tostring(g.count),94,iconY+23,60,31,20,{255,255,255,255},"#2E1505","right")
        local bar=require("hero_progress_bar")(node,88,barY,150,29,t.value/t.target)
        local amount=require("hero_dialog").progressText(word(node,t.value.."/"..t.target,88,barY,145,30,26,"#FFFFFF","#153553"))
        function t.update(value)
            t.value=value
            bar(value/t.target)
            amount:SetText(value.."/"..t.target)
        end
        if ready then
            S.art(node,"jb_btn_02",88,actionY,152,42)
            word(node,"可领取",88,actionY,151,41,23,"#914B16")
            put(node,UI.Panel{id="realm_claim_"..i,onClick=function()
                submit("realmClaim",t.id)
            end},88,actionY,160,56)
        elseif got then
            S.art(node,"ui_qiandao_yilingqu2",88,actionY,100,47)
        else
            put(node,UI.Panel{id="realm_guide_"..i,onClick=function()
                if window~=dialog then return end
                M.close()
                require("hero_guide").realm(t.kind)
            end},88,96,176,192)
        end
    end
    if data.next then
        for i,t in ipairs(data.tasks) do task(i,t) end
        -- 击杀、消耗和等级随结算变化。只在出现领取按钮时重建窗口。
        local observed=GD.main.heroResources
        refreshTasks=function()
            if observed==GD.main.heroResources then return end
            observed=GD.main.heroResources
            for i,t in ipairs(realm.view(observed).tasks) do
                local shown=data.tasks[i]
                if t.ready~=shown.ready then M.open(opt);return end
                if t.value~=shown.value then shown.update(t.value) end
            end
        end
        word(p,data.canUpgrade and "已满足所有条件，可晋升" or "满足所有条件后可晋升",314,701,545,47,25,ink)
    else
        word(p,"已达最高境界",314,562,555,65,34,ink)
    end
    local button=put(p,UI.Panel{id="realm_upgrade",onClick=function()
        if not data.next then return end
        if not data.canUpgrade then opt.notify("请先完成并领取三个任务");return end
        submit("realmPromote")
    end},314,795,177,66)
    local title=word(button,data.next and "晋升" or "已满阶",88.5,31,162,56,33,white)
    require("hero_scroll_skin").paint(button,false,false,title)
    if data.canUpgrade then rect(button,172,5,17,17,{239,38,24,255},{85,25,10,255},9) end
    if not data.next then button:SetStyle{opacity=.55} end
end
return M
