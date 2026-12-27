local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local art=require("hero_activity_skin")
local Parts=require("hero_skill_ui").parts
local Award=require("hero_reward_ui")
local Access=require("hero_item_access_ui")
local tile=require("hero_icon")
local diamond=require("hero_auto_fx").diamond
local Activity=require("hero_activity")
local Battle=require("hero_gear_battle")
local put,word,rect,ink=D.put,D.word,D.rect,D.ink
local M={}
local opt,mask,alert,page,openedDay,timeLabel,elapsedDay
local manualUpdate
local function state() return GD.main.heroResources end
local function dismiss()
    if alert then alert:Destroy();alert=nil end
end
function M.active() return mask~=nil end
function M.close()
    dismiss()
    if mask then
        Access.closeDetail(opt.root)
        mask:Destroy()
        mask=nil
    end
    timeLabel,page,manualUpdate=nil,nil,nil
end

local function window(title,w,h,id,close,layer)
    local host=UI.Panel{id=id,position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        backgroundColor={3,3,7,194},zIndex=layer,onClick=close}
    opt.root:AddChild(host)
    local center=require("hero_fullscreen").centerPage(host)
    if id=="attendance" then return host,art.attendance(center,w,h,close) end
    local panel=S.titledCard(center,360,644,w,h,nil,title,id.."_close",close,62)
    return host,panel
end

local function tick(cell,size)
    rect(cell,size/2-2,size/2-2,size-3,size-3,{32,18,9,95},nil,9)
    Parts.icon(cell,45,size*.71,size*.6,size*.94)
end

local function submit(req)
    local seq=tonumber(state().sequence.activity or 0)+1
    return GD.ChangeHeroResources("activity",seq,req)
end

local function claim(owner,req)
    if owner~=mask or alert or Award.isOpen(opt.root) then return end
    req.day=openedDay
    local ok,result=submit(req)
    if not ok then opt.notify(result);return end
    if result.duplicate then return end
    M.open(opt,page)
    Award.enqueue(opt.root,true,result)
end

local function featureIcon(b,id)
    if id==5 then Parts.icon(b,37,92,88,123)
    elseif id==11 then put(b,tile("actions",4,106),60,59,76,76)
    elseif id==2 then
        put(b,UI.Panel{backgroundImage="image/fengshen_ui/nav_skill_normal.png",
            backgroundFit="contain",pointerEvents="none"},60,59,58,68)
    elseif id==88 then put(b,tile("rewards",123,120),60,59,80,80) end
end
local condition="#2D5983"
local function forecast()
    local p
    mask,p=window("功能预告",610,622,"forecast",M.close,420)
    local owner=mask
    for i,row in ipairs(Activity.forecast(state())) do
        local cfg,ready=row.config,row.rank==1
        local b=put(p,UI.Panel{id="forecast_row_"..row.id},305,135+(i-1)*130,542,120)
        art.card(b,271,60,542,120)
        featureIcon(b,row.id)
        put(b,D.label(cfg.name,25,ready and "#A55018" or "#255486"),199,31,184,38):SetStyle{textAlign="left"}
        word(b,cfg.desc,253,77,292,46,19,ink,nil,"left")
        if row.rank==2 then
            word(b,row.first,466,44,135,32,18,condition)
            word(b,row.second,466,73,135,32,18,condition)
        else
            local function take()claim(owner,{kind="forecast",id=row.id})end
            local cell=D.reward(opt.root,b,{itemId=cfg.itemId,count=cfg.count},465,59,75,
                ready and take,"forecast_item_"..row.id)
            if ready then diamond(cell,70,3,"forecast_red_"..row.id) else tick(cell,75) end
        end
    end
end

local function repair(owner,index,cycle)
    if alert or owner~=mask then return end
    local p
    alert,p=window("补签确认",596,383,"repair",dismiss,460)
    local dialog=alert
    local cfg=Activity.sign
    local balance=tonumber(state().items[tostring(cfg.itemId)] or 0)
    word(p,"补领第 "..index.." 天的签到赏赐",298,106,516,52,27)
    local enough=balance>=cfg.cost
    require("hero_detail_ui").cost(p,cfg.itemId,cfg.cost,balance,298,191,450,48)
    D.button(p,"repair_cancel","取消",188,299,true,dismiss)
    local btn=D.button(p,"repair_confirm",enough and "确认补签" or "金锭不足",408,299,false,function()
        if dialog~=alert or not enough then return end
        dismiss()
        claim(owner,{kind="makeup",index=index,cycle=cycle})
    end)
    if not enough then btn:SetStyle{opacity=.55,pointerEvents="none"} end
end

local function remaining()
    local sec=(Activity.sign.days-elapsedDay+1)*86400-(Battle.now()//1000+28800)%86400
    if sec>=86400 then return string.format("本期剩余 %d天 %02d小时",sec//86400,sec//3600%24) end
    return string.format("本期剩余 %02d:%02d:%02d",sec//3600,sec//60%60,sec%60)
end
local function attendance()
    local p
    mask,p=window("七日签到",635,906,"attendance",M.close,420)
    local owner=mask
    local days,today,cycle=Activity.calendar(state())
    elapsedDay=today
    for i,row in ipairs(days) do
        local wide=i==7
        local w=wide and 553 or 271
        local x=wide and 317.5 or (i%2==1 and 176.5 or 458.5)
        local y=170+((i-1)//2)*190
        local signed,makeup,ready=row.status=="claimed",row.status=="makeup",row.status=="ready"
        local function onClick()
            if owner~=mask or alert or opt.root.heroItemDetail or Award.isOpen(opt.root) then return end
            if ready then claim(owner,{kind="sign",index=i,cycle=cycle})
            elseif makeup then repair(owner,i,cycle)
            elseif not signed then opt.notify("签到时辰未到","info") end
        end
        local b=put(p,UI.Panel{id="sign_day_"..i,onClick=onClick},x,y,w,180)
        art.day(b,w,wide,ready,signed)
        local cx=w/2-2
        local title=signed and "已签到" or "第"..i.."天"..(makeup and " · 补签" or ready and " · 可领取" or "")
        local color=(wide or ready) and "#89420D" or signed and "#82524B" or "#AA292E"
        put(b,D.label(title,22,color,"#FFF5DF"),cx,23,w-24,38)
        if makeup or ready then diamond(b,w-13,9,"sign_red_"..i) end
        local rows=Activity.rewards(state(),row)
        for j,r in ipairs(rows) do
            local function inspect(cell)
                if owner~=mask or alert or opt.root.heroItemDetail or Award.isOpen(opt.root) then return end
                Access.detail(opt.root,r.itemId,cell)
            end
            local cell=D.reward(opt.root,b,r,cx+(j-(#rows+1)/2)*(wide and 124 or 112),109,80,inspect,"sign_item_"..i.."_"..j)
            if signed then tick(cell,80) end
        end
    end
    timeLabel=word(p,remaining(),317.5,856,448,40,19,{112,65,32,255})
    local preview=Access.detailPreview()
    if preview then preview.entry(p,opt.root) end
end

local function syncDay(day)
    if not Activity.needsSync(state(),day) then return true end
    return submit{kind="login",day=day}
end

local function submitManual(req)
    req.day=Battle.day()
    local ok,err=syncDay(req.day)
    if not ok then return false,err end
    return submit(req)
end

function M.refreshManual()
    if manualUpdate then manualUpdate(state().manual) end
end

function M.sync(options)
    local day=Battle.day()
    if Activity.needsSync(state(),day) then
        local ok,err=syncDay(day)
        if not ok then options().notify(err);return false end
        if mask and not manualUpdate then M.open(opt,page) end
    end
    if timeLabel then timeLabel:SetText(remaining()) end
    return true
end

function M.open(options,name)
    M.close()
    opt,page,openedDay=options,name,Battle.day()
    if not state().activity or Activity.needsSync(state(),openedDay) then
        opt.notify("活动日期已变化，请稍后重试")
        return
    end
    if name=="manual" then
        local p
        mask,p=window("封神秘典",610,864,"manual",M.close,420)
        local owner=mask
        manualUpdate=require("hero_manual_ui").open(p,opt,submitManual,function()return owner==mask end)
        M.refreshManual()
    elseif name=="forecast" then forecast() else attendance() end
end
return M
