-- 每日功课。所有结算走统一资源事务，只有落盘成功才刷新红点、弹出领奖。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local skin=require("hero_realm_skin")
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
local show
local function state() return GD.main.heroResources end
local function todayRed(st) return #Progress.ready(st,2)>0 or #Progress.ready(st,6)>0 end
local function submit(kind,group,period,id)
    local st=state()
    return GD.ChangeHeroResources("progress",(tonumber(st.sequence.progress) or 0)+1,
        {day=Battle.day(),open={[cfg.daily.feature]=Progress.unlocked(st)},kind=kind,group=group,period=period,id=id})
end

local function bar(parent,x,y,w,pct)
    rect(parent,x,y,w,8,{101,61,31,115},nil,5)
    local a=math.min(1,pct)*w
    if a>0 then rect(parent,x-(w-a)/2,y,a,7,{176,93,36,255},nil,5) end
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
    rect(p,305,y,560,h+6,{89,53,23,35},nil,1)
    local s=put(p,UI.ScrollView{id=id,scrollY=true,showScrollbar=false},305,y,560,h)
    opt.setupScroll(s)
    local body=UI.Panel{width=840,flexShrink=0,pointerEvents="box-none"}
    s:AddChild(body)
    return body,s
end
local function daily(p,st,owner)
    local d=st.progress.daily
    local count=tonumber(st.items[tostring(cfg.daily.pointItem)] or 0)
    rect(p,305,150,560,147,{89,53,23,42},nil,1)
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
        rect(p,x,183,44,26,count>=g.target and {147,70,32,255} or {135,104,77,255},nil,6)
        word(p,tostring(g.target),x,183,46,26,19,white)
    end
    local rows={}
    for id,info in pairs(layout.tasks) do
        if Progress.available(st,id) then
            local key=tostring(id)
            local target=cfg.goals[id].target
            local current=tonumber(d.counts[key]) or 0
            rows[#rows+1]={id=id,title=info.name,desc=string.format(info.desc,target),route=info.route,val=current,max=target,rank=d.claimed[key] and 3 or current==target and 1 or 2}
        end
    end
    table.sort(rows,function(a,b) if a.rank==b.rank then return a.id<b.id end return a.rank<b.rank end)
    local body=list(p,"daily_list",526,564)
    for i,r in ipairs(rows) do
        local row=Parts.row(body,840,165)
        local active=r.rank==1
        local col=active and {135,59,18,255} or ink
        local grant=Drops.fixed(cfg.goals[r.id].rewards)[1]
        icon(row,grant.itemId,51,43,55)
        word(row,tostring(grant.count),51,80,76,28,22,col)
        word(row,r.title,201,25,212,37,23,col,nil,"left")
        word(row,r.desc,212,57,234,34,20,col,nil,"left")
        word(row,"("..r.val.."/"..r.max..")",358,51,99,43,23,col,nil,"right")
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

local function weekly(p,st,owner)
    local w=st.progress.weekly
    local score,claimed,period=tonumber(w.score),tonumber(w.claimed),tonumber(w.period)
    rect(p,305,130,560,100,{89,53,23,42},nil,1)
    icon(p,cfg.daily.pointItem,78,128,62)
    word(p,"本周积分  "..score,206,110,192,39,25)
    timer=word(p,timeLeft(),432,110,225,39,23)
    word(p,"每领一枚功课玉牌积一分，周一零点重置",326,150,455,33,19)
    word(p,"积分",98,211,105,43,22)
    word(p,"免费赏赐",239,211,158,43,23)
    word(p,"进阶赏赐",440,211,192,43,23)
    local body,scroll=list(p,"week_list",521,552)
    local function take() collect(owner,nil,period) end
    for i,tier in ipairs(Weekly.rows) do
        local row=Parts.row(body,840,201)
        local opened=score>=tier.score
        local available=opened and claimed<i
        local col=opened and {155,65,20,255} or {109,91,76,255}
        word(row,tostring(tier.score),73,66,110,52,31,col)
        local free,extra=Weekly.preview(st,tier)
        local b=D.reward(opt.root,row,free[1],214,57,75,available and take,"weekly_free_"..i)
        if available then F.diamond(b,70,4,"weekly_ready_"..i) end
        word(row,available and "可领取" or opened and "已领取" or "未达成",214,111,124,33,19,col)
        for j,g in ipairs(extra) do
            local x=415+(j-1.5)*103
            D.reward(opt.root,row,g,x,65,75,nil,"weekly_locked_"..i.."_"..j)
            Parts.icon(row,35,(x+31)*1.5,53,41)
        end
    end
    if claimed>1 then scroll:SetScrollDirect(0,math.min(claimed-1,#Weekly.rows-4)*201) end
end

local getOptions
function M.active()return curtain~=nil end
function M.close()
    if curtain then curtain:Destroy();curtain=nil end
    timer=nil
    tab=nil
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

show=function(index)
    M.close()
    if not sync() then return end
    opt=getOptions()
    tab=index
    curtain=UI.Panel{id="daily_modal",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,zIndex=420,
        backgroundColor={3,3,7,194},onClick=M.close}
    opt.root:AddChild(curtain)
    local p=D.card(curtain,360,628,610,932,opt)
    local st,owner=state(),curtain
    local labels={"每日功课","每周赏赐","封神之路"}
    if Tasks.open(st,Tasks.rift) then labels[4]="秘境挑战" end
    if not labels[index] then index=1;tab=index end
    skin.heading(p,labels[index],"daily_close",M.close)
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
        local x=305+(i-(#labels+1)/2)*(#labels==4 and 138 or 182)
        D.button(p,"daily_tab_"..i,label,x,868,i~=index,function()
            if owner==curtain and i~=tab then show(i) end
        end,true)
        if dots[i] then
            F.diamond(p,x+58,846,"daily_tab_red_"..i)
        end
    end
end

function M.open()
    if not M.active() then show(1) end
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
    local before=state()
    if not sync() then return end
    if curtain and before~=state() then show(tab) end
    if timer then timer:SetText(timeLeft()) end
end
return M
