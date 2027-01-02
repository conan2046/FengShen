-- 每日功课。所有结算走统一资源事务，只有落盘成功才刷新红点、弹出领奖。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local skin=require("hero_realm_skin")
local S=require("hero_scroll_skin")
local art=require("hero_activity_skin")
local progressBar=require("hero_progress_bar")
local D=require("hero_dialog")
local put,word,rect,ink,white=D.put,D.word,D.rect,D.ink,D.white
local Progress=require("hero_progress")
local Tasks=require("hero_milestones")
local Weekly=require("hero_weekly")
local layout=require("hero_daily_config")
local cfg=require("hero_progress_config")
local Drops=require("hero_drops")
local icon=D.icon
local Award=require("hero_reward_ui")
local Parts=require("hero_skill_ui").parts
local F=require("hero_auto_fx")
local Battle=require("hero_gear_battle")
local M={}
local opt,curtain,tab,lastCheck,timer
local show,displayed
-- 结算可能先于弹窗本秒的 tick 完成。以实际展示的进度为准，无关资源变化不打断滚动。
local function status(st)
    local w=st.progress.weekly
    local g=st.gear
    return table.concat({st.progress.daily.day,table.concat(Progress.ready(st,2,GD.main.pets),","),
        table.concat(Progress.ready(st,6),","),w.score,w.claimed,w.advancedClaimed or "-",
        g.cleared or 0,g.rift and g.rift.normal or 0,Tasks.open(st,Tasks.rift) and 1 or 0,
        st.sequence.progress or 0},"/")
end
local function state() return GD.main.heroResources end
local function todayRed(st) return #Progress.ready(st,2,GD.main.pets)>0 or #Progress.ready(st,6)>0 end
local function submit(kind,group,period,id,price)
    local st=state()
    return GD.ChangeHeroResources("progress",(tonumber(st.sequence.progress) or 0)+1,
        {day=Battle.day(),open={[cfg.daily.feature]=Progress.unlocked(st)},kind=kind,group=group,period=period,id=id,price=price})
end

local function bar(parent,x,y,w,pct)
    progressBar(parent,x,y,w,8,pct)
end
local function collect(owner,group,period,id)
    if owner~=curtain or Award.isOpen(opt.root) then return end
    local ok,result=submit(id and "claimMilestone" or period and "claimWeekly" or "claimAll",group,period,id)
    if not ok then opt.notify(result);return end
    if not result.duplicate then
        show(tab)
        Award.enqueue(opt.root,true,result)
    end
end
local function list(p,id,y,h)
    S.art(p,"jb_bg_01",305,y,560,h+6)
    local s=put(p,UI.ScrollView{id=id,scrollY=true,showScrollbar=false},305,y,560,h)
    opt.setupScroll(s)
    local body=UI.Panel{width=840,flexShrink=0,pointerEvents="box-none"}
    s:AddChild(body)
    return body,s
end
local function daily(p,st,owner)
    local d=st.progress.daily
    local count=tonumber(st.items[tostring(cfg.daily.pointItem)] or 0)
    art.card(p,305,150,560,147)
    icon(p,126,86,135,79)
    local cap=cfg.goals[6105].target
    word(p,math.min(cap,count).."/"..cap,86,189,102,33,23)
    bar(p,340,183,426,count/cap)
    for i=1,5 do
        local x=99+86*i
        local key=tostring(6100+i)
        local earned=d.claimed[key]
        local g=cfg.goals[6100+i]
        local active=not earned and tonumber(d.counts[key])==g.target
        local b=D.reward(opt.root,p,Drops.fixed(g.rewards)[1],x,132,63,active and function()collect(owner,6)end,"daily_milestone_"..i)
        if active then F.diamond(b,59,3) end
        if earned then Parts.icon(p,45,x*1.5,132*1.5,60) end
        rect(p,x,183,44,26,count>=g.target and "#AE611B" or "#396895",nil,6)
        word(p,tostring(g.target),x,183,46,26,19,white)
    end
    local rows={}
    for id,info in pairs(layout.tasks) do
        if Progress.available(st,id,GD.main.pets) then
            local key=tostring(id)
            local target=cfg.goals[id].target
            local current=tonumber(d.counts[key]) or 0
            rows[#rows+1]={id=id,title=info.name,desc=string.format(info.desc,target),route=info.route,val=current,max=target,rank=d.claimed[key] and 3 or current==target and 1 or 2}
        end
    end
    table.sort(rows,function(a,b) if a.rank==b.rank then return a.id<b.id end return a.rank<b.rank end)
    local body=list(p,"daily_list",526,564)
    for i,r in ipairs(rows) do
        local row=art.taskRow(body,165,true)
        local active=r.rank==1
        local col=active and "#974717" or "#23486B"
        local grant=Drops.fixed(cfg.goals[r.id].rewards)[1]
        local grantIcon=require("hero_reward_ui").itemIcon(require("hero_reward_view").describe(grant.itemId),55*1.5)
        D.put(row,grantIcon,51,43,55,55)
        word(row,tostring(grant.count),51,80,76,28,22,col)
        word(row,r.title,184,25,178,36,28,col,nil,"left")
        word(row,r.desc,251,58,312,34,25,col,nil,"left")
        word(row,"("..r.val.."/"..r.max..")",342,25,130,36,25,col,nil,"right")
        bar(row,251,85,312,r.val/r.max)
        if r.rank==3 then
            row:SetStyle{opacity=.62}
            word(row,"已领取",479,55,121,55,26)
        else
            local b=D.button(row,"daily_task_"..r.id,active and "领取" or "前往",479,55,not active,function()
                if owner~=curtain then return end
                if active then collect(owner,2) else
                    M.close()
                    opt.goTask(r.route,r.title)
                    require("hero_guide").daily(r.id)
                end
            end,true)
            if active then F.diamond(b,118,4) end
        end
    end
end
local function timeLeft()
    local left=Weekly.remaining(Battle.now())
    if left>=86400 then return string.format("剩余  %d天 %02d时",left//86400,left//3600%24) end
    return string.format("剩余  %02d:%02d:%02d",left//3600,left//60%60,left%60)
end

local function buyWeekly(p,st,owner,period)
    local price=Weekly.price
    local owned=tonumber(st.items[tostring(Weekly.coupon)]) or 0
    local enough=owned>=price
    word(p,"消耗 "..price.." 张广告券",173,750,248,38,24)
    require("hero_item_access_ui").hit(p,Weekly.coupon,173,767,248,74,price)
    word(p,"持有 "..GD.fmtNum(owned).." 张",173,785,248,32,20,enough and "#38623b" or "#a63922")
    local modal
    local function ask()
        if modal or curtain~=owner or Award.isOpen(opt.root) then return end
        if not enough then return require("hero_item_access_ui").coupon(price) end
        modal=UI.Panel{id="weekly_confirm",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
            backgroundColor={16,22,28,170},zIndex=5}
        owner:AddChild(modal)
        local function close()
            if not modal or owner~=curtain then return false end
            modal:Destroy();modal=nil
            return true
        end
        modal.props.onClick=close
        local c=S.titledCard(require("hero_fullscreen").centerPage(modal),360,628,536,342,nil,"解锁进阶赏赐","weekly_cancel",close,62)
        opt.bindPressFeedback(c:FindById("weekly_cancel"),nil,1.05)
        word(c,"消耗 "..price.." 张广告券，解锁本周进阶赏赐？",268,105,465,44,25)
        word(c,"可补领本周已达档位，周一零点重置。",268,156,462,40,22)
        word(c,"持有广告券  "..GD.fmtNum(owned),268,200,444,35,21,"#38623b")
        opt.bindPressFeedback(D.button(c,"weekly_back","取消",160,272,true,close))
        opt.bindPressFeedback(D.button(c,"weekly_pay","确认解锁",376,272,false,function()
            if not close() then return end
            local req={kind="buyWeekly",period=period,price=price,day=Battle.day(),
                open={[cfg.daily.feature]=Progress.unlocked(state())}}
            require("hero_coupon_online").pay("progress",req,function(ok,result)
                if owner~=curtain then return end
                if not ok then opt.notify(result);return end
                show(2)
                if not result.duplicate then opt.notify("本周进阶赏赐已解锁","success") end
            end)
        end))
    end
    opt.bindPressFeedback(D.button(p,"weekly_buy","解锁进阶",423,767,false,ask),nil,1.05)
end

local weekStep=118
local function weekTrack(body,score)
    -- 从列表顶端到最后一档中心。首档占半行，后续每两个中心相距一行。
    local height=(#Weekly.rows-.5)*weekStep
    local previous,filled=0,0
    for i,tier in ipairs(Weekly.rows) do
        local y=(i-.5)*weekStep
        if score<tier.score then
            filled=filled+(y-filled)*(score-previous)/(tier.score-previous)
            break
        end
        previous,filled=tier.score,y
    end
    progressBar(body,224,height/2,14,height,filled/height,"down")
    for i,tier in ipairs(Weekly.rows) do
        local y=(i-.5)*weekStep
        local reached=score>=tier.score
        skin.ornament(body,224,y,82,76,function(path)
            path({41,1,81,38,41,75,1,38},reached and 0xAE581D or 0xD8EDFB,0x3F719F,2)
            path({41,6,75,38,41,70,7,38,41,6},nil,reached and 0xFFD87A or 0x8CBADA,1.6)
        end)
        word(body,tostring(tier.score),224,y,61,39,25,reached and white or ink)
    end
end

local function weekly(p,st,owner)
    local w=st.progress.weekly
    local score,claimed,period=tonumber(w.score),tonumber(w.claimed),tonumber(w.period)
    local advanced=tonumber(w.advancedClaimed)
    art.card(p,305,130,560,100)
    icon(p,cfg.daily.pointItem,78,128,62)
    word(p,"本周积分  "..score,206,110,192,39,25)
    timer=word(p,timeLeft(),432,110,225,39,23)
    word(p,"每领一枚功课玉牌积一分，周一零点重置",326,150,455,33,19)
    word(p,"免费赏赐",126,209,158,43,23)
    word(p,"积分",249,209,105,43,22)
    word(p,"进阶赏赐",433,209,192,43,23)
    local body,scroll=list(p,"week_list",474,472)
    local function take() collect(owner,nil,period) end
    for i,tier in ipairs(Weekly.rows) do
        local row=art.taskRow(body,weekStep*1.5)
        local opened=score>=tier.score
        local available=opened and claimed<i
        local extraReady=advanced and opened and advanced<i
        local col=opened and "#974717" or "#3E6183"
        local free,extra=Weekly.preview(st,tier)
        local b=D.reward(opt.root,row,free[1],101,46,72,available and take,"weekly_free_"..i)
        if available then F.diamond(b,68,4,"weekly_ready_"..i) end
        word(row,available and "可领取" or opened and "已领取" or "未达成",101,99,124,30,19,col)
        for j,g in ipairs(extra) do
            local x=408+(j-(#extra+1)/2)*107
            local suffix=i.."_"..j
            local id=(advanced and "weekly_extra_" or "weekly_locked_")..suffix
            local cell=D.reward(opt.root,row,g,x,advanced and 46 or 59,72,extraReady and take,id)
            if not advanced then Parts.icon(row,35,(x+29)*1.5,46,41)
            elseif extraReady then F.diamond(cell,68,4,"weekly_extra_ready_"..suffix) end
        end
        if advanced then
            word(row,extraReady and "可领取" or opened and "已领取" or "未达成",408,99,184,30,19,col)
        end
    end
    weekTrack(body,score)
    local through=Weekly.through(w)
    if through>1 then scroll:SetScrollDirect(0,math.min(through-1,#Weekly.rows-4)*weekStep*1.5) end
    if advanced then word(p,"本周进阶赏赐已解锁",305,767,440,48,25,"#38623b")
    else buyWeekly(p,st,owner,period) end
end

local getOptions,sourceBack
function M.active()return curtain~=nil end
function M.close()
    if curtain then curtain:Destroy();curtain=nil end
    timer=nil
    tab,sourceBack=nil,nil
end

local function sync()
    local st=state()
    if not Progress.unlocked(st) then return false end
    local d=st.progress and st.progress.daily
    if not d or not st.progress.weekly or d.day<Battle.day() then
        local ok,err=submit("sync")
        if not ok then getOptions().notify(err);return false end
    end
    return true
end

show=function(index,fromTab,back)
    back=back or sourceBack
    M.close()
    if not sync() then return end
    sourceBack=back
    local function exit()
        M.close()
        if back then back() end
    end
    opt=getOptions()
    tab=index
    curtain=UI.Panel{id="daily_modal",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,zIndex=420,
        backgroundColor={3,3,7,194},onClick=exit}
    opt.root:AddChild(curtain)
    local st,owner=state(),curtain
    displayed=status(st)
    local labels={"每日功课","每周赏赐","封神之路"}
    if Tasks.open(st,Tasks.rift) then labels[4]="秘境挑战" end
    if not labels[index] then index=1;tab=index end
    local p=S.titledCard(require("hero_fullscreen").centerPage(curtain),360,628,610,932,nil,labels[index],"daily_close",exit,62)
    if index==1 then daily(p,st,owner)
    elseif index==2 then weekly(p,st,owner)
    else
        local kind=index==3 and Tasks.story or Tasks.rift
        require("hero_milestones_ui")(p,opt,st,kind,bar,function(row,route)
            if owner~=curtain or Award.isOpen(opt.root) then return end
            if row.rank==1 then collect(owner,kind,nil,row.id)
            else
                M.close()
                opt.goTask(route,labels[index])
            end
        end)
    end
    local dots={todayRed(st),Weekly.ready(st),Tasks.ready(st,Tasks.story),Tasks.ready(st,Tasks.rift)}
    for i,label in ipairs(labels) do
        local x=515-(#labels-i)*138
        local button=put(p,UI.Panel{id="daily_tab_"..i,onClick=function()
            if owner==curtain and i~=tab then show(i,true) end
        end},x,868,134,60)
        S.tab(button,67,30,label,i==index,false,130,58)
        opt.bindPressFeedback(button,nil,1.06)
        -- 切页会销毁旧按钮，新选中的按钮接续松手回弹。
        if fromTab and i==index then
            button:Animate{keyframes={[0]={scale=1.06},[1]={scale=1}},
                duration=0.12,easing="easeOut",fillMode="backwards"}
        end
        if dots[i] then
            F.diamond(p,x+58,846,"daily_tab_red_"..i)
        end
    end
end

function M.open(index,back)
    if not M.active() then show(index or 1,nil,back) end
end

function M.bind(options)
    M.close()
    getOptions=options
    lastCheck=nil
end

function M.ready(st)
    return todayRed(st) or Weekly.ready(st) or Tasks.ready(st,Tasks.story) or Tasks.ready(st,Tasks.rift)
end

function M.tick()
    local sec=Battle.now()//1000
    if lastCheck==sec then return end
    lastCheck=sec
    if not sync() then return end
    if curtain and displayed~=status(state()) and not Award.isOpen(opt.root)
        and not opt.root.heroItemDetail and not curtain:FindById("weekly_confirm") then show(tab) end
    if timer then timer:SetText(timeLeft()) end
end
return M
