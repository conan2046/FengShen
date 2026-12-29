-- 封神之路与秘境挑战共用题图、列表和奖励操作，页签与事务由功课窗管理。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local Tasks=require("hero_milestones")
local parts=require("hero_skill_ui").parts
local red=require("hero_auto_fx").diamond
local campaign=require("hero_campaign")
local word,put=D.word,D.put
local art=require("hero_activity_skin")

local function stage(n)
    local row=campaign.get(n)
    return (row.chapter-999).."-"..row.sort
end

local function picture(p,path,x,y,w,h)
    put(p,UI.Panel{backgroundImage=path,backgroundFit="fill",pointerEvents="none"},x,y,w,h)
end

local function heading(p,story,n)
    local image=put(p,UI.Panel{overflow="hidden",pointerEvents="none",backgroundColor="#15344A"},305,133,558,116)
    local subtitle
    if story then
        require("hero_camp_ui").prefetch()
        picture(image,"image/ui_bg/mist_terrace.jpg",279,202,558,558)
        picture(image,"atlas:hero_camp:power_unlocked",115,58,126,109)
        subtitle=n>0 and "主线已通关至 "..stage(n) or "尚未通关主线第一关"
    else
        local skin=require("hero_rift_skin")
        skin.prefetch()
        skin.part(image,"gate",279,24,558,327)
        subtitle="普通模式已通关 "..n.." 层"
    end
    local tint=story and "#652F1F" or "#FFF3CD"
    local edge=story and "#FFF2D3" or "#092638"
    word(image,story and "踏上封神之路" or "深入器灵秘境",413,39,277,46,31,tint,edge)
    word(image,subtitle,413,79,270,35,22,tint,edge)
end

return function(p,opt,st,kind,bar,act)
    local story=kind==Tasks.story
    local rows,n=Tasks.list(st,kind)
    heading(p,story,n)
    local step=228
    local function create()
        return UI.Panel{width=840,height=step,pointerEvents="box-none"}
    end
    local function bind(cell,r,i)
        if cell.task==r then return end
        cell.task=r
        cell:ClearChildren()
        art.achievement(cell)
        local ready=r.rank==1
        local ink=ready and "#98430D" or "#244B75"
        local title=story and "通关封神路 "..stage(r.target) or "器灵秘境·普通模式通关第"..r.target.."层"
        cell:SetStyle{opacity=r.rank==3 and .64 or 1}
        word(cell,title,207,26,372,38,24,ready and "#FFEA99" or "#FFFFFF","#224D80","left")
        word(cell,r.rank==2 and "(0/1)" or "(1/1)",486,26,103,38,23,ink,nil,"right")
        bar(cell,280,50,516,r.rank==2 and 0 or 1)
        for j,g in ipairs(Tasks.rewards(r)) do
            local x=59+(j-1)*86
            D.reward(opt.root,cell,g,x,101,72,nil,"road_reward_"..r.id.."_"..j)
            if r.rank==3 then parts.icon(cell,45,x*1.5,151.5,68) end
        end
        if r.rank==3 then
            word(cell,"已领取",475,101,127,48,25)
        else
            local button=D.button(cell,"road_task_"..r.id,ready and "领取" or "前往",475,101,not ready,function()
                if cell.task==r then act(r,story and "campaign" or "normalRift") end
            end,true)
            if ready then red(button,118,4,"road_red_"..r.id) end
        end
    end
    require("hero_scroll_skin").art(p,"jb_bg_01",305,513,560,614)
    local list=UI.VirtualList{id="road_list",width=840,height=step*4,itemHeight=step,itemGap=0,
        data=rows,createItem=create,bindItem=bind,showScrollbar=false,poolBuffer=1}
    put(p,list,305,513,560,608)
    opt.setupScroll(list.scrollView_)
end
