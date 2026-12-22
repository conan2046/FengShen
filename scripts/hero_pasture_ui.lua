-- 灵兽牧场。预览、挑战、到账各自使用独立状态，关闭页面不保留未结算战斗。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local B=require("hero_gear_battle")
local R=require("hero_resources")
local Save=require("hero_resource_save")
local Q=require("hero_pasture")
local D=require("hero_dialog")
local Skin=require("hero_rift_skin")
local Realm=require("hero_realm_skin")
local Reward=require("hero_reward_ui")
local put=D.put
local gold,red,green={255,223,126,255},{255,171,135,255},{173,239,127,255}
local M={}
local c,draw
local function label(p,s,x,y,w,n,color,edge)
    return put(p,D.label(s,n*1.11,color,edge),x,y,w,n*1.55)
end
local function tap(p,id,x,y,w,h,fn,face)
    local owner,root=c,c.root
    local node=put(p,UI.Panel{id="pasture_"..id,onClick=function()
        if c==owner and c.root==root and not c.busy and not c.mask and not c.fighting then fn() end
    end},x,y,w,h)
    Skin.press(c.opt,node,face)
end
local function dismiss()
    if c and c.mask then c.mask:Destroy();c.mask=nil end
end
local function modal(title,h)
    dismiss()
    local w,height=c.width,c.height
    c.mask=put(c.root,UI.Panel{backgroundColor={10,9,15,180},onClick=dismiss},w/2,height/2,w,height)
    local panel=D.card(c.mask,w/2,c.centerY,646,h,c.opt)
    Realm.heading(panel,title,"pasture_cancel",dismiss,c.opt.bindPressFeedback)
    return panel
end
function M.active() return c~=nil end
function M.close()
    if not c then return end
    local old=c
    c=nil
    old.root:Destroy()
    old.game.RefreshTasks()
    old.game.RefreshHeroHome()
end
local function back()
    local game=c.game
    M.close()
    game.OpenHeroDestination("adventure")
end
local function help()
    local p=modal("牧场说明",532)
    local prices={}
    for i=2,Q.rule.sweepLimit do prices[#prices+1]=Q.rule.prices[i][2] end
    local rows={
        "挑战不消耗次数。限时内击败全部守卫即可通关。",
        "战败、超时或退出不消耗资源。",
        "首次通关后，可扫荡已通关的最高难度。",
        "每天普通扫荡 "..Q.rule.sweepLimit.." 次，首次免费。",
        "后续依次消耗 "..table.concat(prices,"、").." 金锭。",
        "完整观看视频可加 1 次免费扫荡，每天最多 "..Q.rule.adLimit.." 次。",
        "优先使用额外次数，不提高普通扫荡的价格。",
        "每日零点重置次数，保留通关进度。"}
    for i,s in ipairs(rows) do D.word(p,s,323,53+i*54,550,48,29,D.ink,nil,"left") end
end
local function fail(reason)
    draw()
    c.opt.notify(tostring(reason):gsub("^.-:%d+: ",""),"warning")
end
local function commit(req)
    c.busy=true
    local ok,receipt=B.change(req)
    if not ok then fail(receipt);return end
    draw()
    c.game.RefreshTasks()
    c.game.RefreshHeroHome()
    if receipt.added then c.opt.notify("已增加1次免费扫荡","success")
    elseif receipt.grants then Reward.enqueue(c.opt.root,true,receipt) end
end
local function sweep()
    local v=c.v
    if v.remaining<1 then c.opt.notify("今日扫荡次数不足");return end
    local req=Q.request(v,"sweep")
    if v.cost==0 then commit(req);return end
    local owned=R.balance(c.st,v.currency)
    if owned<v.cost then c.opt.notify("金锭不足，还差 "..(v.cost-owned).." 金锭");return end
    local p=modal("确认扫荡",328)
    D.word(p,"扫荡第 "..v.passed.id.." 层，消耗 "..v.cost.." 金锭",323,106,546,52,33,D.ink)
    D.icon(p,v.currency,204,169,44)
    D.word(p,"持有 "..owned,363,169,264,44,28,D.ink)
    Skin.press(c.opt,D.button(p,"pasture_no","取消",214,251,true,dismiss))
    local mask=c.mask
    Skin.press(c.opt,D.button(p,"pasture_yes","确定",432,251,false,function()
        if c and c.mask==mask and not c.busy then dismiss();commit(req) end
    end))
end
local function watch()
    local owner,v=c,c.v
    if v.adLeft==0 then c.opt.notify("今日视频次数已用完");return end
    local req=Q.request(v,"video")
    local done=false
    c.busy=true
    c.game.gameShowAd(function(ok)
        if done or c~=owner or c.v~=v then return end
        done=true
        c.busy=false
        if ok~=true then c.opt.notify("视频未完整播放，未增加次数");return end
        req.videoCompleted=true
        commit(req)
    end,"pasture_sweep")
end

local function safeTop()
    local ok,ins=pcall(UI.GetSafeAreaInsets)
    local system=ok and ins and ins.top or c.opt.topInset or 0
    local menu=c.game.NativeMenuBottom()
    local top=math.ceil(math.max(system,menu)/1.5)
    -- 部分模拟器的宿主胶囊不在游戏视口 API 内，按实测长屏预留。
    if menu==0 then top=math.max(top,math.min(120,math.max(0,c.height-1280))) end
    local cutout=c.game.IsCutoutScreenLayout()
    if cutout then top=math.max(top,120) end
    -- 战斗页右上没有关闭键，标题组收窄至胶囊左侧，只需给中间的挖孔留空。
    return top,math.max(math.ceil(system/1.5),cutout and 72 or math.min(top,48))
end
local function challenge()
    local owner,v=c,c.v
    if c.st.actor.level<v.level.level then c.opt.notify(v.level.level.."级可挑战");return end
    local req=Q.request(v,"challenge")
    c.fighting=true
    c.safeTop,c.combatTop=safeTop()
    local hud=require("hero_rift_combat_ui").new(c,req,{pasture=v.level,glyph=Skin.glyph,modal=modal,
        dismiss=dismiss,abandon=function()draw()end})
    local thread=coroutine.create(function()return Q.fight(owner.st,v,coroutine.yield)end)
    local budget=0
    function hud.root:Update(dt)
        if c~=owner or not c.fighting or c.v~=v then self.Update=nil;return end
        if c.mask then hud.setSpeed();return end
        budget=math.min(.2,budget+dt*hud.speed)
        if budget<1/30 then hud.setSpeed();return end
        local ok,kind,view
        repeat
            budget=budget-1/30
            ok,kind,view=coroutine.resume(thread)
            if not ok or coroutine.status(thread)=="dead" then
                self.Update=nil
                if not ok then fail(kind);return end
                if not kind then
                    draw()
                    local p=modal(view.reason=="超时" and "挑战超时" or "挑战失败",288)
                    D.word(p,"第 "..#view.rooms.." 波 · 共击败 "..view.kills.." 名守卫",323,102,550,52,30,D.ink)
                    Skin.press(c.opt,D.button(p,"pasture_return","返回牧场",323,207,false,dismiss))
                else req.result=kind;commit(req) end
                return
            end
        until budget<1/30
        hud:refresh(kind,view)
    end
end
local function action(p,id,title,x,y,on,fn)
    local face=Skin.face(p,x,y,177,66)
    Skin.plate(face,on and "red" or "locked",88.5,33,177,66)
    label(face,title,88.5,33,144,30,on and D.white or {213,210,202,255},on and "#542117" or "#464441")
    tap(p,id,x,y,177,66,fn,face)
end
local function power(p,y)
    for i=0,1 do
        local clip=put(p,UI.Panel{pointerEvents="none",overflow="hidden"},360,y-10,300,300*96/370)
        local frame=put(clip,UI.Panel{pointerEvents="none",backgroundFit="fill",
            backgroundImage="image/combat_power/efx_main_zhanlitisheng_down.png"},
            (420-i*372)*300/370,-324*300/370,844*300/370,844*300/370)
        if i==1 then
            local render=frame.Render
            function frame:Render(ctx)
                local l=clip:GetAbsoluteLayout()
                nvgSave(ctx);nvgTranslate(ctx,2*l.x+l.w,0);nvgScale(ctx,-1,1)
                render(self,ctx)
                nvgRestore(ctx)
            end
        end
    end
    local s="战力要求:"..require("hero_power").format(c.v.level.fight)
    local theme=require("urhox-libs/UI/Core/Theme")
    local face=theme.FontFace(nil,"bold")
    local size=30
    while size>20 and UI.MeasureTextWidth(s,theme.FontSize(size*1.11),face)>244*1.5 do size=size-1 end
    label(p,s,360,y+8,256,size,gold,"#6c260c")
end
local function rewards(p,x,y,w,row,passed)
    D.rect(p,x,y,w,146,{154,88,18,28},{165,105,48,89},12)
    local title=(passed and "扫荡奖励" or "关卡奖励").." · "..row.id.."层"
    label(p,title,x,y-49,w-8,row.id>=100 and 19 or 21,D.ink)
    local rows=require("hero_drops").fixed(passed and row.sweepDrops or row.passDrops,c.st.actor.profession)
    for i,item in ipairs(rows) do
        local cell=D.reward(c.opt.root,p,item,x+(i-(#rows+1)/2)*115,y+16,85,nil,
            "pasture_"..(passed and "sweep_" or "pass_")..i)
        Skin.press(c.opt,cell)
    end
end

draw=function()
    if c.root then c.root:Destroy() end
    c.mask,c.fighting,c.busy=nil,false,false
    local day=B.day()
    c.st=Save.read(GD.main)
    c.v=Q.view(c.st,day)
    local v,w,h=c.v,c.width,c.height
    local root=put(c.opt.root,UI.Panel{id="pasture_page",zIndex=580,onClick=function()end,
        backgroundColor={13,53,53,255}},w/2,h/2,w,h)
    c.root=root
    local p=put(root,UI.Panel{pointerEvents="box-none"},w/2,h/2,720,h)
    local offset=c.centerY-640
    local scene=UI.Panel{pointerEvents="none",backgroundFit="contain",backgroundImage="image/fengshen_ui/pasture.png"}
    if h>1280 then
        -- 只延展最外两行像素，月亮、草地和模型保持原比例。
        scene:SetStyle{backgroundFit="sliced",backgroundSlice={2,0,2,0}}
        function scene:RenderSlicedImage(ctx,handle,iw,ih,l,edge,radius,tint,opacity)
            local y=l.y+offset*1.5
            require("evolution_image_slices").Draw(ctx,handle,iw,ih,{0,0,iw,iw},{0,2,ih-2,ih},
                {l.x,l.x,l.x+l.w,l.x+l.w},{l.y,y+3,y+1917,l.y+l.h},tint,opacity)
        end
    end
    put(p,scene,360,h/2,720,h)
    c.safeTop=safeTop()
    local header=math.max(89,c.safeTop+48)
    local title=Skin.face(p,360,header+27,350,54)
    Realm.ribbon(title,350)
    label(p,"灵兽牧场",360,header,255,33,D.white,"#371228")
    local info=Skin.face(p,62,header,48,50)
    Skin.part(info,"cinnabar",24,25,48,49.5)
    label(info,"?",24,25,42,27,D.white,"#512712")
    tap(p,"help",62,header,72,72,help,info)
    local closeHost=put(p,UI.Panel{width=80*1.5},648,header,100,80)
    Realm.closeButton(closeHost,"pasture_close",function()
        if c and c.root==root and not c.busy and not c.fighting and not c.mask then back() end
    end,c.opt.bindPressFeedback)
    local difficulty=math.max(offset+169,header+80)
    label(p,tostring(v.level.id),360,difficulty,210,59,gold,"#46250f")
    label(p,"难度",360,difficulty+52,126,23,D.white,"#3b281c")
    for _,side in ipairs({-1,1}) do
        D.rect(p,360+side*85,difficulty+52,80,1,{248,212,132,190})
        D.rect(p,360+side*43,difficulty+52,6,6,gold,nil,4)
    end
    local model=c.game.CreateCombatPreview("boss",1,1,1,Q.bossSrc)
    -- 720 宽下，按骨架包围盒等比缩放。锁链落在草地，给待机与战力火焰留空。
    local modelTop=math.max(offset+278,difficulty+97)
    local modelBottom=math.min(offset+724,h-c.bottom-556)
    put(p,model,360,(modelTop+modelBottom)/2,623,modelBottom-modelTop)
    local center=h-c.bottom-363
    power(p,center-132)
    Skin.part(p,"paper",360,center,642,210)
    local both=v.passed and not v.complete
    if not v.complete then rewards(p,both and 257 or 360,center,both and 370 or 574,v.level,false) end
    if v.passed then rewards(p,both and 552 or 360,center,both and 186 or 574,v.passed,true) end
    local y=h-c.bottom-160
    if not v.complete then
        local x=both and 234 or 360
        if c.st.actor.level<v.level.level then label(p,v.level.level.."级可挑战",x,y-59,225,21,red,"#4c221d") end
        action(p,"challenge","挑战",x,y,true,challenge)
    end
    if v.passed then
        local x=both and 486 or 360
        action(p,"sweep","扫荡",x,y,v.remaining>0,sweep)
        label(p,"今日次数 "..v.remaining.."/"..v.limit,x,y+57,210,21,v.remaining>0 and green or red,"#4c221d")
        if v.remaining>0 then
            if v.cost==0 then label(p,"免费",x,y-59,164,21,green,"#35281a")
            else
                D.icon(p,v.currency,x-32,y-59,32)
                label(p,tostring(v.cost),x+14,y-59,72,21,gold,"#35281a")
            end
        end
        if v.adLeft>0 then
            local face=Skin.face(p,x+165,y,60,62)
            Skin.video(face,30,31,60)
            label(p,v.adLeft.."/"..Q.rule.adLimit,x+165,y+57,90,20,gold,"#392213")
            tap(p,"video",x+165,y+10,102,122,watch,face)
        end
    end
    local elapsed=0
    function root:Update(dt)
        elapsed=elapsed+dt
        if elapsed>=1 and c and c.root==root and not c.fighting and not c.busy then
            elapsed=0
            if day~=B.day() or c.safeTop~=safeTop() then draw() end
        end
    end
end
function M.open(opt,game)
    if c then return end
    local st=GD.main.heroResources
    if not Q.unlocked(st) then opt.notify((Q.lockHint(st)));return end
    D.prepare()
    Skin.prefetch()
    local w,h=opt.sw/1.5,opt.sh/1.5
    local extra=math.max(0,h-1280)
    local bottom=(opt.bottomInset or 0)/1.5
    local top=math.min(math.max(0,extra-bottom),(opt.topInset or 0)/1.5)
    c={game=game,opt=opt,width=w,height=h,bottom=bottom,centerY=math.max(640,(top+h-bottom)/2)}
    draw()
end
return M
