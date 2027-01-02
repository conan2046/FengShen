-- MITask 基准为 720 宽。保持底板、图标和特效的中心锚点独立。
local UI=require("urhox-libs/UI")
local tile=require("hero_icon")
local art=require("hero_art")
local function label(id,x,y,w,h,size,color)
    return UI.Label{id="hero_task_"..id,position="absolute",left=x,top=y,width=w,height=h,
        text="",fontSize=size,fontWeight="bold",lineHeight=1,whiteSpace="nowrap",fontColor=color,
        textAlign="left",verticalAlign="middle",pointerEvents="none"}
end

local Theme=require("urhox-libs/UI/Core/Theme")
local taskSize=33/Theme.FontSize(1)
local function fit(widget,value,size)
    local face=Theme.FontFace(nil,"bold")
    while size>8 and UI.MeasureTextWidth(value,Theme.FontSize(size),face)>widget.props.width-2 do
        size=size-1
    end
    widget:SetStyle{fontSize=size}
    widget:SetText(value)
end

local effect=require("hero_auto_fx").task

return function(holder,go,feedback)
    local panel=UI.Panel{id="hero_task",width=364.5,height=108,borderRadius=20,
        backgroundColor={47,117,168,39},onClick=function()go("task")end}
    holder:AddChild(panel)
    local token=UI.Panel{id="hero_task_reward",position="absolute",left=5.25,top=5.25,width=97.5,height=97.5,
        alignItems="center",justifyContent="center",pointerEvents="none"}
    local icon=tile("actions",4,80)
    local iconId
    token:AddChild(icon)
    local amount=label("amount",4,57,88,36,taskSize,{255,255,255,255})
    amount:SetStyle{textAlign="right",textStroke={width=3,color="#361C0A"}}
    token:AddChild(amount)
    panel:AddChild(token)
    feedback(panel,token)
    local title=label("title",114,14,237,39,taskSize,{21,54,84,255})
    local progress=label("progress",114,55,237,39,taskSize,{34,84,127,255})
    panel:AddChild(title)
    panel:AddChild(progress)
    local ready=effect(panel,progress)
    local previous,previousTitle,previousState
    return function(item)
        panel:SetVisible(item~=nil)
        ready(item~=nil and item.complete==true)
        local task=item and item.task
        local id=task and (task.rewardItemId or task.rewardSpirit or task.rewardIcon)
        if iconId~=id then
            iconId=id
            icon:Destroy()
            local row=task and task.rewardItemId and require("hero_reward_view").describe(task.rewardItemId)
            if row then
                icon=require("hero_reward_ui").itemIcon(row,row.spirit and 96 or 80,65)
            else
                icon=id and tile("rewards",id,80) or tile("actions",4,80)
            end
            token:InsertChild(icon,1)
        end
        if not task then return end
        local q=task.rewardSpirit and -1 or task.rewardQuality or 0
        if previous~=q then
            token:SetStyle(q==-1 and {backgroundImage="",backgroundColor={0,0,0,0}} or art.frame("helmet",q))
            previous=q
        end
        local count=tostring(task.reward)
        if amount.props.text~=count then fit(amount,count,taskSize) end
        if previousTitle~=task.description then
            -- 数量已在进度行。仅收短这两类单件任务，不改变配置里的达成条件。
            local name=task.description
            if task.kind=="skill" or task.kind=="gem" then
                name=name:gsub("^佩戴1个","佩戴"):gsub("^镶嵌1颗","镶嵌")
                    :gsub("色或更高品质","色以上"):gsub("色品质","色")
            end
            fit(title,name,taskSize)
            previousTitle=task.description
        end
        local state="("..item.current.."/"..item.total..")"
        if task.kind=="layer" then state=item.complete and "(1/1)" or "(0/1)" end
        if previousState~=state then
            fit(progress,state,taskSize)
            previousState=state
        end
    end
end
