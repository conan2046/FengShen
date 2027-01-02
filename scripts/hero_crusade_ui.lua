-- 历练 · 首领讨伐。名单随日历轮换，不提供跨日选关。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local B=require("hero_gear_battle")
local Save=require("hero_resource_save")
local Q=require("hero_crusade")
local cfg=Q.cfg
local D=require("hero_dialog")
local Skin=require("hero_rift_skin")
local Blue=require("hero_scroll_skin")
local Realm=require("hero_realm_skin")
local Combat=require("hero_rift_combat_ui")
local Reward=require("hero_reward_ui")
local put=D.put
local gold,green={255,223,126,255},{173,239,146,255}
local M={}
local c,draw
local function fmt(n)
    return n<100000000 and GD.fmtNum(n) or require("hero_power").format(tostring(n))
end
local function label(p,s,x,y,w,n,color,edge)
    return put(p,D.label(s,n*1.2,color,edge),x,y,w,n*1.6)
end
local function dismiss()
    if c and c.mask then c.mask:Destroy();c.mask=nil end
end
local function modal(title,h)
    dismiss()
    c.mask=put(c.root,UI.Panel{backgroundColor={10,9,15,180},onClick=dismiss},c.width/2,c.height/2,c.width,c.height)
    local p=D.card(c.mask,c.width/2,c.centerY,646,h,c.opt)
    Realm.heading(p,title,"crusade_cancel",dismiss,c.opt.bindPressFeedback)
    return p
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
    local game,source=c.game,c.opt.sourceBack
    M.close()
    if source then source() else game.OpenHeroDestination("adventure") end
end
local function help()
    require("hero_help_ui").show(c.opt,646,function(h)return modal("首领讨伐说明",h) end,{
        {"今日首领","龙须虎、琵琶精、赤龙骑每日轮换，零点更换首领并恢复 "..cfg.free.." 次挑战。",
          "限时 "..cfg.seconds.." 秒。累计伤害每达到一档，掉落一个宝箱。阵亡或超时按实际伤害结算，未破层或中途退出不扣次数。"},
        {"灵宠精魄","每层获得 "..cfg.essence.." 精魄，最多计算 "..cfg.cap.." 层。首次击破血条的那一场合计至少获得 "..cfg.first.." 精魄，仅一次。",
          "挑战另有随机奖励。今日获得宝箱后，可消耗一次挑战次数，按今日最高伤害快速挑战。"}
    },{floating=true})
end
local function fail(reason)
    draw()
    c.opt.notify((tostring(reason):gsub("^.-:%d+: ","")),"warning")
end
local function commit(req)
    c.busy=true
    local ok,r=B.change(req)
    if not ok then fail(r);return end
    draw()
    c.game.RefreshTasks()
    c.game.RefreshHeroHome()
    if r.duplicate then return end
    if r.boxes==0 then c.opt.notify("未击破血条，不扣次数");return end
    Reward.enqueue(c.opt.root,true,r,false,{title="讨伐战果",
        result="累计伤害  "..fmt(r.damage).."    宝箱 × "..r.boxes,
        note=r.first and ("首次击破血条，精魄保底 "..fmt(cfg.first)) or nil})
end
local function sweep()
    local v=c.v
    local req=Q.request(v,"sweep")
    local p=modal("快速挑战",335)
    D.word(p,v.choice.name.." · 今日最高伤害 "..fmt(v.damage),323,112,548,46,31,D.ink)
    D.word(p,"消耗 1 次挑战，开启 "..v.boxes.." 个宝箱",323,172,548,46,30,D.ink)
    Skin.press(c.opt,D.button(p,"crusade_no","取消",214,249,true,dismiss))
    local mask=c.mask
    Skin.press(c.opt,D.button(p,"crusade_yes","确定",432,249,false,function()
        if c and c.mask==mask and not c.busy then dismiss();commit(req) end
    end))
end
local function challenge()
    local owner,v=c,c.v
    Combat.runWaves(c,Q.request(v,"fight"),{
        prefix="crusade",label="首领讨伐",title="首领讨伐",damageText=fmt,
        objective=v.choice.name.." · 累计伤害得宝箱",seconds=cfg.seconds,
        modal=modal,dismiss=dismiss,abandon=draw,fail=fail,commit=commit,
        valid=function() return c==owner and c.v==v end,
        fight=function(play)return Q.fight(owner.st,v,play,GD.main.pets)end,
    })
end
draw=function()
    if c.root then c.root:Destroy() end
    c.mask,c.fighting,c.busy=nil,false,false
    local day=B.day()
    c.st=Save.read(GD.main)
    c.v=Q.view(c.st,day)
    local v,w,h=c.v,c.width,c.height
    local root=put(c.opt.root,UI.Panel{id="crusade_page",zIndex=580,coversScreen=true,onClick=function()end,
        backgroundColor={14,30,54,255}},w/2,h/2,w,h)
    c.root=root
    local p=put(root,UI.Panel{pointerEvents="box-none"},w/2,h/2,720,h)
    local function safe(fn)
        return function()
            if not c or c.root~=root or c.mask or c.busy or c.fighting then return end
            if B.day()~=day then draw();return end
            fn()
        end
    end
    local function tap(key,x,y,width,height,fn)
        local button=put(p,UI.Panel{id="crusade_"..key,onClick=safe(fn)},x,y,width,height)
        Skin.press(c.opt,button)
        return button
    end
    local strip=h-c.bottom-154
    put(p,UI.Panel{backgroundImage="image/ui_bg/abyss_night.jpg",backgroundFit="fill",pointerEvents="none"},360,strip/2,720,strip)
    local _,top=Combat.safeTop(c)
    local title=math.max(80,top+36)
    Realm.titlePlate(p,"首领讨伐",360,title)
    D.symbol(tap("help",56,title,70,70,help),"help",35,35,48)
    local b=v.choice
    label(p,b.name,360,title+91,360,39,gold,"#381f24")
    local artTop,artBottom=title+132,strip-570
    local model=c.game.CreateCombatPreview("boss",1,1,1,b.spine)
    local box=require("spine_bounds")[b.spine]
    local height=math.min(artBottom-artTop,box and 478*box.h/box.w or 330)
    put(p,model,360,(artTop+artBottom)/2,box and height*box.w/box.h or 422,height)
    label(p,"限时 "..cfg.seconds.." 秒  ·  每击破一层，掉落一个宝箱",360,strip-515,660,23,D.white,"#101c35")
    local y=strip-357
    Blue.card(p,360,y,654,240,"crusade_rewards","qc_bg_02")
    label(p,"奖励预览",360,y-79,280,25,D.ink)
    for i,id in ipairs({106,105,103,107}) do
        local x=144*i
        local row=require("hero_reward_view").describe(id)
        local cell=put(p,UI.Panel{borderColor=row.border,borderWidth=4,borderRadius=10,
            backgroundColor=row.base,pointerEvents="none"},x,y-6,86,86)
        D.icon(cell,id,41,41,72,86)
        label(p,row.name,x,y+61,137,22,D.ink)
        tap("reward_"..id,x,y-6,110,104,function()require("hero_item_access_ui").detail(c.opt.root,id,cell)end)
    end
    label(p,"今日最高  "..fmt(v.damage),196,strip-192,310,22,gold,"#101c35")
    label(p,"历史最高  "..fmt(v.history),517,strip-192,310,22,gold,"#101c35")
    label(p,"挑战次数   "..v.left.." / "..cfg.free,360,strip-134,335,25,green,"#101c35")
    local function action(key,x,text,fn,secondary)
        local button=Blue.action("crusade_"..key,text,225,74,secondary,safe(function()
            if v.left==0 then c.opt.notify("今日挑战次数已用完");return end
            fn()
        end),30)
        put(p,button,x,strip-60,225,74)
        if v.left==0 then button:SetStyle{opacity=.55} end
        Skin.press(c.opt,button)
    end
    action("challenge",v.boxes>0 and 228 or 360,"挑 战",challenge,false)
    if v.boxes>0 then action("sweep",492,"快速挑战",sweep,true) end
    D.rect(p,360,strip,720,2,{202,155,86,255})
    require("hero_fullscreen").back(p,c.opt,"crusade_close",safe(back),strip+76)
    for i,text in ipairs({"今日","明日","后天"}) do
        local row=cfg.bosses[(v.index+i-2)%#cfg.bosses+1]
        local x=201+(i-1)*161
        local slot=put(p,UI.Panel{backgroundColor=i==1 and {100,68,42,255} or {27,42,65,255},
            borderRadius=14,borderWidth=i==1 and 5 or 2,borderColor=i==1 and gold or {141,120,86,255}},x,strip+59,108,86)
        put(slot,UI.Panel{backgroundImage="image/monster_atlas_spine/icon/"..row.icon..".png",backgroundFit="contain",
            pointerEvents="none"},52,40,84,84)
        label(p,text,x,strip+128,108,21,i==1 and gold or D.white)
        tap("day_"..i,x,strip+72,134,128,function()c.opt.notify(text.."首领 · "..row.name.." · "..row.skill,"info")end)
    end
    local elapsed=0
    function root:Update(dt)
        elapsed=elapsed+dt
        if elapsed>=1 and c and c.root==root and not c.fighting and not c.busy and not c.mask then
            elapsed=0
            if day~=B.day() then draw() end
        end
    end
end
function M.open(opt,game)
    if c then return end
    if not Q.unlocked(GD.main.heroResources) then opt.notify((Q.lockHint(GD.main.heroResources)));return end
    Skin.prefetch()
    c={opt=opt,game=game,width=opt.sw/1.5,height=opt.sh/1.5,centerY=opt.sh/3,bottom=(opt.bottomInset or 0)/1.5}
    draw()
end
return M
