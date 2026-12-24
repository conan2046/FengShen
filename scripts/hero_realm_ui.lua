local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local tile=require("hero_icon")
local view=require("hero_reward_view")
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
local function card(parent,x,y,w,h,opt)
    local c=put(parent,UI.Panel{onClick=function()end},x,y,w,h)
    skin.paper(c,opt)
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
local function beam(host,x,y,w,h,img)
    return put(host,UI.Panel{pointerEvents="none",backgroundFit="fill",
        backgroundImage="image/effects/attr_flash/"..img.."_rgba.png"},x,y,w,h)
end
local function sparkle(host,x,y,size,period,dx,dy)
    local o=beam(host,x,y,size,size,"soraka_heal_sparkle")
    o:Animate{loop=true,duration=period,keyframes={[0]={opacity=.15,translateX=0,translateY=0},
        [.58]={opacity=1,translateX=dx*.62,translateY=dy*.62},[1]={opacity=.15,translateX=dx,translateY=dy}}}
end
local function light(host,id,ready)
    -- 流光全部裁切在奖励品质框内，不给任务卡或进度条挂动效。
    local fx=put(host,UI.Panel{id=id,pointerEvents="none",overflow="hidden"},88,187,88,88)
    local duration=ready and 1.32 or 2.65
    for i=0,1 do
        local x=i==0 and 9 or 79
        local y=i==0 and 3 or 85
        local dx=(1-2*i)*105
        local line=beam(fx,x,y,ready and 62 or 35,ready and 36 or 20,"guangxian_43")
        line:Animate{loop=true,duration=duration,keyframes={[0]={opacity=0,translateX=0},
            [.37]={opacity=ready and 1 or .65,translateX=dx*.5},[.78]={opacity=0,translateX=dx},[1]={opacity=0,translateX=dx}}}
        sparkle(fx,x,y,ready and 42 or 26,duration,dx,0)
        sparkle(fx,i==0 and 6 or 81,i==0 and 71 or 41,ready and 26 or 13,1.9+i*.4,0,-46)
    end
    if ready then
        local edge=rect(fx,44,44,84,84,{255,209,52,18},{255,233,130,255},2)
        edge:Animate{loop=true,duration=1.32,keyframes={[0]={opacity=.24},[.5]={opacity=1},[1]={opacity=.24}}}
    end
end
local function badge(p,x,y,str,stage)
    local shade=skin.badge(p,x,y,stage)
    word(p,str,x,y,174,46,28,shade[6],shade[7])
end
local function compare(p,offset,a,b)
    local function arrow(y) skin.arrow(p,offset+y) end
    badge(p,164,offset+89,a.name,a.stage)
    badge(p,464,offset+89,b and b.name or "已满阶",b and b.stage or 1)
    arrow(87)
    rect(p,314,offset+271,560,242,{89,53,23,42},nil,1)
    skin.band(p,offset+180)
    word(p,"等级上限 "..a.cap.."级",180,offset+180,248,41,24,{255,250,235,255},"#886440")
    word(p,b and "等级上限 "..b.cap.."级" or "已达上限",454,offset+180,248,41,24,{255,235,164,255},"#865D2F")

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
local dialog,finish,options,deadline
local function description(t)
    if t.kind==2 then return "角色等级达到"..t.target.."级" end
    if t.kind==3 then return "世界等级达到"..t.target.."级" end
    if t.kind==5 then return "通关第"..t.stage.."关" end
    if t.kind==7 then return "消耗"..t.target.."体力" end
    return "击杀"..t.target.."只怪物"
end
function M.active() return dialog~=nil end
function M.close()
    if finish then finish:Destroy();finish=nil end
    if dialog then dialog:Destroy();dialog=nil end
    deadline,options=nil,nil
end
function M.tick()
    if deadline and battle.now()>=deadline and not finish and not rewards.isOpen(options.root) then
        deadline=nil
        M.open(options)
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
    local nvg=UI.GetNVGContext()
    if nvgFindFont(nvg,font)<0 and nvgCreateFont(nvg,font,"Fonts/MiSans-Regular.ttf")<0 then font="sans" end
    local root=opt.root
    local window
    local function close() if dialog==window then M.close() end end
    local function success(previous,current)
        local function dismiss() if finish then finish:Destroy();finish=nil end end
        finish=layer(opt,"realm_finish",dismiss)
        local p=card(finish,360,640,623,440,opt)
        p.props.onClick=dismiss
        compare(p,9,previous,current)
        skin.heading(p,"晋升成功","realm_finish_close",dismiss)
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
    local p=card(dialog,360,675,628,874,opt)
    skin.heading(p,"境界晋升","realm_close",close)
    compare(p,0,data.rank,data.next)
    rect(p,314,570,560,330,{89,53,23,42},nil,1)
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
        skin.task(node,got,ready)
        local tint=got and {116,108,99,235} or ready and {187,121,26,239} or {121,152,70,221}
        local fade={tint[1],tint[2],tint[3],16}
        for _,sign in ipairs({-1,1}) do
            local strip=rect(node,88+40*sign,31,80,46,{0,0,0,0},nil,0)
            strip:SetStyle{backgroundGradient={type="linear",direction="to-right",
                from=sign<0 and fade or tint,to=sign<0 and tint or fade}}
        end
        rect(node,88,55,161,1,{225,208,165,155})
        word(node,got and "已领取" or ready and "可领取" or "进行中",88,30,151,41,23,
            got and {214,212,211,255} or ready and {255,250,163,255} or {195,242,153,255},
            got and "#6A6A6A" or ready and "#9E7E00" or "#668D3D")
        rect(node,88,55,9,9,got and {144,132,114,255} or {196,247,161,255},tint,5)
        word(node,description(t),88,80,160,31,18)
        rect(node,88,112,150,29,{143,116,85,255},{92,63,37,255},1)
        local fill=146*t.value/t.target
        if fill>0 then rect(node,15+fill/2,112,fill,25,{220,174,63,255},nil,1) end
        word(node,t.value.."/"..t.target,88,112,145,30,26,white,"#624222")
        local drops=require("hero_drops").fixed(t.rewards,st.actor.profession)
        local g=drops[1]
        local icon=view.describe(g.itemId).icon
        local red=g.itemId==105
        rect(node,88,187,88,88,red and {106,26,14,255} or {76,48,9,255},{65,34,15,255},1)
        rect(node,88,187,83,83,{0,0,0,0},red and {255,71,27,255} or {255,212,63,255},1)
        rect(node,88,187,77,77,{0,0,0,0},red and {69,19,7,255} or {71,38,5,255},1)
        put(node,tile("rewards",icon,97.5),88,187,65,65)
        if got then
            rect(node,88,187,85,85,{17,7,3,108})
            skin.tick(node)
        else
            light(node,(ready and "realm_reward_fx_" or "realm_quality_fx_")..i,ready)
        end
        word(node,tostring(g.count),94,210,60,31,20,{255,255,255,255},"#2E1505","right")
        if ready then
            put(node,UI.Panel{id="realm_claim_"..i,onClick=function()
                submit("realmClaim",t.id)
            end},88,128,176,256)
        elseif not got then
            node.props.onClick=function()
                if window~=dialog then return end
                close()
                require("hero_guide").realm(t.kind)
            end
        end
    end
    if data.next then
        for i,t in ipairs(data.tasks) do task(i,t) end
        word(p,data.canUpgrade and "已满足所有条件，可晋升" or "满足所有条件后可晋升",314,701,545,47,25,{255,246,175,255},"#99571E")
    else
        word(p,"已达最高境界",314,562,555,65,34,white,"#805128")
    end
    local button=put(p,UI.Panel{id="realm_upgrade",onClick=function()
        if not data.next then return end
        if not data.canUpgrade then opt.notify("请先完成并领取三个任务");return end
        submit("realmPromote")
    end},314,795,177,66)
    skin.confirm(button)
    word(button,data.next and "晋升" or "已满阶",88.5,33,162,56,33,{248,222,193,255},"#45201A")
    if data.canUpgrade then rect(button,172,5,17,17,{239,38,24,255},{85,25,10,255},9) end
    if not data.next then button:SetStyle{opacity=.55} end
end
return M
