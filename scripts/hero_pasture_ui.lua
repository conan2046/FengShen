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
-- 每次载入都会创建新的主档对象，免提示只跟随本次登录。
local skipSweepConfirm=setmetatable({},{__mode="k"})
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
    local game,sourceBack=c.game,c.opt.sourceBack
    M.close()
    if sourceBack then sourceBack() else game.OpenHeroDestination("adventure") end
end
local function help()
    local prices={}
    for i=2,Q.rule.sweepLimit do prices[#prices+1]=Q.rule.prices[i][2] end
    require("hero_help_ui").show(c.opt,646,function(h)return modal("牧场说明",h)end,{
        {"挑战与通关","挑战不消耗次数。限时内击败全部守卫即可通关。","战败、超时或退出不消耗资源。",
            "首次通关后，可扫荡已通关的最高难度。"},
        {"扫荡与重置","每天普通扫荡 "..Q.rule.sweepLimit.." 次，首次免费。","后续依次消耗 "..table.concat(prices,"、").." 金锭。",
            "完整观看视频可加 1 次免费扫荡，每天最多 "..Q.rule.adLimit.." 次。",
            "优先使用额外次数，不提高普通扫荡的价格。","每日零点重置次数，保留通关进度。"}
    },{floating=true})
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
    return not receipt.duplicate
end
local function sweep()
    local v=c.v
    if v.remaining<1 then c.opt.notify("今日扫荡次数不足");return end
    local req=Q.request(v,"sweep")
    if v.cost==0 then commit(req);return end
    local owned=R.balance(c.st,v.currency)
    if owned<v.cost then return require("hero_item_access_ui").show(v.currency,v.cost) end
    local main=GD.main
    if skipSweepConfirm[main] then commit(req);return end
    local p=modal("确认扫荡",394)
    D.word(p,"扫荡第 "..v.passed.id.." 层",323,106,546,52,33,D.ink)
    require("hero_detail_ui").cost(p,v.currency,v.cost,owned,323,169,433,44)
    local skip=false
    local option=put(p,UI.Panel{id="pasture_skip_confirm"},323,235,252,60)
    D.rect(option,27,30,28,28,"#FBFDFF","#6999BE",5)
    local tick=put(option,require("ui_atlas_images").checkmark(),30,28,30,27)
    tick:SetVisible(false)
    D.word(option,"本次登录不再提示",151,30,196,44,25,D.ink,nil,"left")
    option.props.onClick=function()
        skip=not skip
        tick:SetVisible(skip)
    end
    Skin.press(c.opt,D.button(p,"pasture_no","取消",214,317,true,dismiss))
    local mask=c.mask
    Skin.press(c.opt,D.button(p,"pasture_yes","确定",432,317,false,function()
        if not c or c.mask~=mask or c.busy or GD.main~=main then return end
        dismiss()
        if commit(req) and skip then skipSweepConfirm[main]=true end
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

local Combat=require("hero_rift_combat_ui")
local function safeTop() return Combat.safeTop(c) end
local function challenge()
    local owner,v=c,c.v
    if c.st.actor.level<v.level.level then c.opt.notify(v.level.level.."级可挑战");return end
    Combat.runWaves(c,Q.request(v,"challenge"),{
        prefix="pasture",label="牧场",title="灵兽牧场 · "..v.level.id.."层",
        modal=modal,dismiss=dismiss,abandon=draw,fail=fail,commit=commit,
        valid=function()return c==owner and c.v==v end,
        fight=function(play)return Q.fight(owner.st,v,play,GD.main.pets)end,
    })
end
local function action(p,id,title,x,y,on,fn)
    local face=Skin.face(p,x,y,177,66)
    local buttons=require("hero_scroll_skin")
    buttons.paint(face,false,not on)
    buttons.actionLabel(face,title,88.5,31,144,50,30,false,not on)
    tap(p,id,x,y,177,66,fn,face)
end
local function rewards(p,x,y,w,row,passed)
    D.rect(p,x,y,w,146,{154,88,18,28},{165,105,48,89},12)
    local title=(passed and "扫荡奖励" or "关卡奖励").." · "..row.id.."层"
    label(p,title,x,y-49,w-8,row.id>=100 and 19 or 21,D.ink)
    local rows=require("hero_drops").fixed(passed and row.sweepDrops or row.passDrops,c.st.actor.profession,
        passed and {bonusItem=Q.sweepBonus(c.st)} or nil)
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
    local root=put(c.opt.root,UI.Panel{id="pasture_page",zIndex=580,coversScreen=true,onClick=function()end,
        backgroundColor={13,53,53,255}},w/2,h/2,w,h)
    c.root=root
    local p=put(root,UI.Panel{pointerEvents="box-none"},w/2,h/2,720,h)
    local offset=c.centerY-640
    local scene=UI.Panel{pointerEvents="none",backgroundFit="contain",backgroundImage="image/ui_bg/pasture.jpg"}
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
    Realm.titlePlate(p,"灵兽牧场",360,header)
    local info=Skin.face(p,62,header,48,50)
    D.symbol(info,"help",24,25,48)
    tap(p,"help",62,header,72,72,help,info)
    require("hero_fullscreen").back(p,c.opt,"pasture_close",function()
        if c and c.root==root and not c.busy and not c.fighting and not c.mask then back() end
    end,h-c.bottom-46)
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
    D.powerBadge(p,360,center-142,300,"战力要求:"):SetPower(v.level.fight)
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
                local owned=R.balance(c.st,v.currency)
                local amount=require("hero_detail_ui").amount(v.cost,owned)
                D.icon(p,v.currency,x-68,y-59,32)
                require("hero_item_access_ui").hit(p,v.currency,x,y-59,181,40,v.cost)
                D.word(p,amount,x+20,y-59,136,34,21,owned>=v.cost and gold or red,"#35281a")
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
    Skin.prefetch()
    local w,h=opt.sw/1.5,opt.sh/1.5
    local extra=math.max(0,h-1280)
    local bottom=(opt.bottomInset or 0)/1.5
    local top=math.min(math.max(0,extra-bottom),(opt.topInset or 0)/1.5)
    c={game=game,opt=opt,width=w,height=h,bottom=bottom,centerY=math.max(640,(top+h-bottom)/2)}
    draw()
end
return M
