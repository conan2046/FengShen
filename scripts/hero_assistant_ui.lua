-- 离线指引只在解码副本上查询实际门槛，不领取奖励或替玩家操作。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local Rift=require("hero_rift")
local F=require("hero_forge")
local B=require("hero_gear_battle")
local Tasks=require("hero_main_task")
local M={}
local ink,navy,sub,teal="#24527C","#173D64","#436B81","#23725B"
local fox="atlas:hero_pets:pet_fox"
local mark="image/hero_marks/mark_4.png"
local power="atlas:hero_camp:power_unlocked"
local skill="atlas:common:image__fengshen_ui__nav_skill_normal"
local stove="image/effects/alchemy/df_ys_06.png"
local function pic(p,src,x,y,w,h)
    return D.put(p,UI.Panel{backgroundImage=src,backgroundFit="contain",pointerEvents="none"},x,y,w,h or w)
end
local function text(p,s,x,y,w,n,color)
    D.word(p,s,x+w/2,y,w,40,n or 23,color or ink,nil,"left")
end
local function tap(p,id,x,y,w,h,fn)
    return D.put(p,UI.Panel{id="assistant_"..id,onClick=fn},x,y,w,h)
end
local function btn(p,id,title,x,y,w,h,blue,fn)
    D.put(p,S.action("assistant_"..id,title,w,h,blue,fn,22),x,y,w,h)
end
local function head(p,title,y)
    for _,x in ipairs({160,504}) do D.rect(p,x,y,169,2,"#99BACC") end
    D.word(p,title,332,y,172,39,25,navy)
end
local function banner(p,y,h)
    local a=D.put(p,UI.Panel{backgroundColor="#A1D7F7",overflow="hidden",borderRadius=15,
        borderWidth=2,borderColor="#85B8D2",pointerEvents="none"},332,y+h/2,600,h)
    pic(a,"atlas:landscape:cloud",301,61,659,220)
    pic(a,"atlas:landscape:mountain",305,h-76,670,206)
    D.put(a,UI.Panel{backgroundGradient={type="linear",direction="to-right",
        from={239,252,255,255},to={220,248,251,76}},pointerEvents="none"},300,h/2,600,h)
    local size=h>130 and 130 or 106
    pic(a,fox,530,h/2,size,size)
end
function M.available(st)
    return st.gear and Tasks.remaining(st,require("hero_gift_config").assistant)==0
end

function M.status(st,day,now)
    local view=Rift.view(st,day,false,now)
    local ranks=require("hero_rift_config").energy
    local floor=view.nextFloor
    local rank=view.rank
    local target=math.max(rank,floor and floor.rank or 0)
    local goal=ranks[target].required
    local need=math.max(0,goal-view.energy)
    local base=ranks[rank].required
    local step=ranks[rank+1] and ranks[rank+1].required-base or 0
    local blocked=need>0 and view.reason=="需要秘境灵韵"..target.."级"
    local name=view.normal and "器灵秘境·普通" or "器灵秘境·蚀梦"
    local title=name..(floor and "  ·  第 "..(view.cleared+1).." 层" or "")
    local summary=blocked and "秘境灵韵还差 "..need.." 点" or view.reason or "已满足本层挑战条件"
    local detail=blocked and "达到 "..target.." 级，就能继续挑战。" or
        (need>0 and "本层还需 "..need.." 点秘境灵韵。" or "已通关 "..view.cleared.." 层，当前第 "..view.age.." 天。")
    return {title=title,summary=summary,detail=detail,need=need,target=target,goal=goal,rank=rank,points=view.energy,
        step=step,progress=view.energy-base,age=view.age,normal=view.r.normal,mode=view.normal and "normal" or "season"}
end
local function topics(st,s,day)
    local cfg=F.rule
    local function gate(train)
        local hint,why=F.hint(st,day,train)
        local need=train and cfg.skillDay or cfg.castDay
        if why=="day" then
            local cond=Tasks.claimed(st,cfg.task) and "已领取任务奖励" or "尚未领取任务奖励"
            return "当前第 "..s.age.." 天，"..cond,"还需 "..(need-s.age).." 天"
        end
        if hint then return hint,"未开放",why=="floor" and "normal" or "battle" end
        return train and "专精已开放" or "铸造已开放"
    end
    local cast,castLock,castPage=gate(false)
    local train,trainLock,trainPage=gate(true)
    local draw=require("hero_progress_config").draw
    local slots=require("hero_gifts").space(st)
    local skillLevel=require("hero_skill_config").level
    local skillLock=st.actor.level<skillLevel and skillLevel.." 级解锁" or nil
    return {
        {"秘境灵韵","秘境灵韵怎么提升？",mark,"已装配的秘境器灵和铭印才计入灵韵。","换上更强的秘境器灵，或强化铭印。",
         "战斗中施放神通，不会扣除这里的点数。","当前 "..s.rank.." 级，"..(s.need>0 and "距离 "..s.target.." 级还差 "..s.need.." 点" or "已有 "..s.points.." 点灵韵"),"查看进度","guide"},
        {"器灵铸造","器灵铸造为什么没开放？",96,"第 "..cfg.castDay.." 天起，需领取装配器灵后的主线装备任务奖励。",
         "器灵秘境普通模式第"..cfg.floor.."层起可获得太古器灵","仅太古及以上品质可铸造。",cast,"去铸造","forge",castLock,castPage},
        {"器灵专精","怎样解锁器灵专精？",98,"第"..cfg.skillDay.."天起，通关器灵秘境普通模式第"..cfg.needFloor.."层",
         "还要领取装配器灵之后的主线装备任务奖励。","洗炼和铸造能积累熟练度，用来提升专精。",train,"看专精","train",trainLock,trainPage},
        {"神通方案","第一次换方案，怎样保留原搭配？",skill,"打开神通页的「方案」，先保存当前搭配。",
         "再选另一套方案，核对差异后切换。","可以保存三套方案，预览时不会更换神通。","可保存三套神通搭配","看方案","plans",skillLock,skillLock and "battle"},
        {"丹炉祈珍","单抽和十连共用保底吗？",stove,"单抽和十连共用保底，十连逐次计算。",
         "每 "..draw.limit.." 次内必得醒神石，提前获得就重新计数。","先用每日免费次数，再选择消耗灵液。","十连需 "..draw.ten[2].." 瓶丹炉灵液","去祈珍","alchemy",
         require("hero_progress").drawLock(st)},
        {"仓库使用","自选匣打不开怎么办？",203,"太古自选匣先选一件器灵，再确认数量。",
         "每开一匣需要一个器灵背包空位。","空间不足时可减少数量，或先分解多余器灵。","器灵背包剩余 "..slots.." 格","看仓库","warehouse"}
    }
end

function M.open(p,opt,position,go)
    local st=require("hero_resource_save").read(GD.main)
    local day=B.day()
    local s=M.status(st,day,B.now())
    local rows=topics(st,s,day)
    local body,draw
    local faq,active=position and position.faq,position and position.active
    local function route(dest)
        if dest=="guide" then faq=false;draw();return end
        local check=dest=="marks" and "marks" or (dest=="power" or dest=="train" or dest=="forge") and "powerTrain"
        if check and require("hero_item_access_ui").guideLocked(check) then return end
        go(dest,{faq=faq,active=active})
    end
    local function icon(row,x,y,size)
        if type(row[3])=="number" then
            D.put(body,require("hero_icon")("rewards",row[3],size*1.5),x,y,size,size)
        else pic(body,row[3],x,y,size) end
    end
    local function overview()
        banner(body,170,163)
        D.link(body,"assistant_rift",s.title,242,207,387,51,24,function()
            require("hero_item_access_ui").go(s.mode)
        end)
        text(body,s.summary,57,260,410,34,navy)
        text(body,s.detail,59,305,412,22)
        text(body,"当前 "..s.rank.." 级",49,379,265,24)
        D.word(body,s.target>s.rank and "目标 "..s.target.." 级" or "本层等级已满足",488,379,254,41,23,ink,nil,"right")
        require("hero_progress_bar")(body,332,419,564,20,s.step>0 and s.progress/s.step or 1)
        text(body,s.step>0 and "本级进度  "..s.progress.." / "..s.step or "已满级",49,461,255,21,sub)
        D.word(body,"总灵韵  "..s.points..(s.need>0 and " / "..s.goal or "").." 点",466,461,298,39,21,sub,nil,"right")
        head(body,"提升途径",523)
        local ok,why,target,reason=Rift.seasonOpen(st,day)
        if reason=="floor" then why="器灵秘境·普通通关"..Rift.seasonFloor.."层" end
        for i,a in ipairs({{power,"装配秘境器灵","换上灵韵点数更高的器灵。","去装配","power"},
                {mark,"强化铭印",ok and "优先升级已装配的铭印。" or why,"去强化","marks"}}) do
            local y=625+(i-1)*140
            S.art(body,"js_bg_02",332,y,594,127)
            pic(body,a[1],100,y,94,91)
            text(body,a[2],166,y-21,282,26,navy)
            text(body,a[3],166,y+24,284,20,sub)
            local dest=i==2 and not ok and target
            btn(body,a[5],dest and (dest=="battle" and "去征战" or "去秘境") or a[4],537,y,143,62,i==2,function()
                if dest then require("hero_item_access_ui").go(dest) else route(a[5]) end
            end)
        end
        D.word(body,"只有已装配的秘境器灵和铭印计入秘境灵韵。",332,874,586,36,21,sub)
        head(body,"常见问题",933)
        for i=2,4 do
            local x=139+(i-2)*193
            S.art(body,"jb_bg_01",x,1024,181,94)
            icon(rows[i],x-52,1024,51)
            text(body,rows[i][1],x-18,1024,102,22)
            tap(body,"quick_"..i,x,1024,181,94,function()faq=true;active=i;draw()end)
        end
    end
    local function answers()
        banner(body,168,124)
        text(body,"修行解惑",57,207,398,31,navy)
        text(body,"点开问题，查看条件和提升方法。",57,256,421,22)
        local y=312
        for i,t in ipairs(rows) do
            local expanded=active==i
            local h=expanded and 262 or 93
            S.art(body,expanded and "jb_bg_01" or "js_bg_02",332,y+h/2,596,h)
            icon(t,87,y+46,64)
            text(body,t[2],137,y+46,419,23,navy)
            local arrow=pic(body,"atlas:hero_camp:arrow",587,y+46,34,29)
            if expanded then arrow:SetStyle{rotate=180,transformOrigin="center"} end
            tap(body,"topic_"..i,332,y+46,591,92,function()
                if expanded then active=nil else active=i end
                draw()
            end)
            if expanded then
                D.rect(body,332,y+86,548,1.5,"#95BFD1")
                for j=4,6 do
                    local cy=y+116+(j-4)*36
                    if i==2 and j==5 or i==3 and j==4 then
                        D.link(body,"assistant_normal_"..i,t[j],332,cy,544,36,21,function()
                            require("hero_item_access_ui").go("normal")
                        end)
                    else text(body,t[j],63,cy,540,21) end
                end
                text(body,t[7],63,y+227,370,20,teal)
                if t[11] then
                    D.link(body,"assistant_prerequisite_"..i,t[11]=="normal" and "去秘境" or "去征战",530,y+224,146,55,22,function()
                        require("hero_item_access_ui").go(t[11])
                    end)
                elseif t[10] then D.word(body,t[10],532,y+227,148,35,22,"#AC4A1D")
                else btn(body,"go_"..i,t[8],530,y+224,146,55,false,function()route(t[9])end) end
            end
            y=y+h+10
        end
    end
    draw=function()
        if body then body:Destroy() end
        body=D.put(p,UI.Panel{pointerEvents="box-none"},332,559,664,1118)
        for i,name in ipairs({"卡关指引","玩法问答"}) do
            local x=i==1 and 182 or 482
            S.tab(body,x,121,name,(i==2)==(faq==true),false,288,60)
            tap(body,i==1 and "guide" or "faq",x,121,288,60,function()faq=i==2;draw()end)
        end
        if faq then answers() else overview() end
    end
    draw()
end
return M
