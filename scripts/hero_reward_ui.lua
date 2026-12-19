local UI=require("urhox-libs/UI")
local tile=require("hero_icon")
local View=require("hero_reward_view")
local M={}
local gold={255,212,94,255}
local white={255,245,212,255}
local function label(id,value,size,color)
    return UI.Label{id=id,text=value,fontSize=size,lineHeight=1.12,fontWeight="bold",
        textAlign="center",verticalAlign="middle",fontColor=color or white,whiteSpace="nowrap",
        textStroke={width=2,color="#361807"},pointerEvents="none"}
end

-- 全屏遮罩的操作提示统一锚在屏幕下方，避开五入口，独立于卡片高度。
local function bottomHint(overlay,id,text)
    local hint=label(id,text,28)
    hint:SetStyle{position="absolute",left=0,bottom=165,width="100%",height=54,verticalAlign="middle"}
    overlay:AddChild(hint)
    return hint
end

local function itemIcon(row,size)
    if not row.rune then return tile("rewards",row.icon,size) end
    local host=UI.Panel{width=size,height=size,flexShrink=0,pointerEvents="none"}
    require("hero_rune_ui").seal(host,row.rune,row.runeGrade,size/2,size/2,size,false)
    return host
end
local function cell(row,index,inspect)
    local frame=UI.Panel{id="hero_reward_item_"..index,width=150,height=150,
        borderRadius=10,borderWidth=5,borderColor=row.border,alignItems="center",justifyContent="center",
        backgroundGradient={type="linear",direction="to-bottom",from={46,20,15,255},to=row.base},
        onClick=function()inspect(row)end}
    frame:AddChild(itemIcon(row,126))
    local number=label("hero_reward_amount_"..index,row.amount,math.min(26,math.floor(138/#row.amount)),{255,255,255,255})
    number:SetStyle{position="absolute",bottom=0,right=5,textStroke={width=4,color="#1d0a06"}}
    frame:AddChild(number)
    local outer=UI.Panel{width=180,height=row.rune and 222 or 209,alignItems="center",gap=6,pointerEvents="box-none"}
    outer:AddChild(frame)
    if row.rune then
        -- 720 宽下每列间隔 122，名称框 116。把所属神通单列，成符与碎片保持同字号。
        local rune=require("hero_rune").cfg.runes[row.rune]
        local title=label("hero_reward_name_"..index,row.runeGrade>0 and rune.nameCN or row.name,20)
        title:SetStyle{width=174,height=30}
        outer:AddChild(title)
        local parent=label("hero_reward_skill_"..index,require("hero_skill").byId[rune.parent].name,18,{255,207,132,255})
        parent:SetStyle{width=174,height=27}
        outer:AddChild(parent)
    else
        outer:AddChild(label("hero_reward_name_"..index,row.name,math.min(21,math.floor(125/utf8.len(row.name)))))
    end
    return outer
end

local function render(root,rows,preview,advance,inspect,more)
    local overlay=UI.Panel{id="hero_reward_sheet",position="absolute",left=0,top=0,
        width="100%",height="100%",zIndex=620,backgroundColor={0,0,0,190},
        alignItems="center",justifyContent="center",onClick=advance}
    local length=math.ceil(#rows/5)
    local lineHeight=222
    for _,row in ipairs(rows) do if row.rune then lineHeight=240;break end end
    local card=UI.Panel{id="hero_reward_card",width="100%",height=120+length*lineHeight,
        borderTopWidth=3,borderBottomWidth=3,borderColor={243,176,70,255},
        backgroundGradient={type="linear",direction="to-bottom",from={138,63,16,229},to={59,22,11,219}},
        alignItems="center",justifyContent="center",paddingTop=42,pointerEvents="box-none"}
    local head=UI.Row{position="absolute",top=-60,width="100%",height=112,alignItems="center",
        justifyContent="center",gap=15,pointerEvents="none"}
    head:AddChild(UI.Panel{width=206,height=3,backgroundColor=gold})
    head:AddChild(tile("rewards",16,68))
    local title=label("hero_reward_title",preview and "奖励预览" or "恭喜获得",55,{255,239,143,255})
    title:SetStyle{textStroke={width=5,color="#953600"}}
    head:AddChild(title)
    head:AddChild(tile("rewards",16,68))
    head:AddChild(UI.Panel{width=206,height=3,backgroundColor=gold})
    card:AddChild(head)
    for r=1,length do
        local line=UI.Row{width=math.min(5,#rows)*183,height=lineHeight,pointerEvents="box-none",gap=3}
        for i=(r-1)*5+1,math.min(r*5,#rows) do line:AddChild(cell(rows[i],i,inspect)) end
        card:AddChild(line)
    end
    overlay:AddChild(card)
    overlay.actionHint=bottomHint(overlay,"hero_reward_hint",more and "点击继续" or "点击关闭")
    root:AddChild(overlay)
    return overlay
end

-- 队列只消费展示页，点击、关闭、查看详情不会再次发奖。
local function display(root,queue)
    local page=queue[1]
    local overlay,detail
    local function advance()
        if detail or not overlay then return end
        overlay:Destroy()
        overlay=nil
        table.remove(queue,1)
        if queue[1] then display(root,queue) end
    end
    local function inspect(row)
        if detail or not overlay then return end
        overlay.actionHint:SetVisible(false)
        detail=UI.Panel{id="hero_reward_detail",position="absolute",left=0,top=0,width="100%",height="100%",
            alignItems="center",justifyContent="center",backgroundColor={0,0,0,166},zIndex=630,
            onClick=function()
                if detail then
                    detail:Destroy()
                    detail=nil
                    overlay.actionHint:SetVisible(true)
                end
            end}
        local panel=UI.Panel{width=770,padding=40,gap=20,borderWidth=3,borderRadius=18,
            borderColor=row.border,backgroundColor={70,36,19,255},alignItems="center",pointerEvents="none"}
        panel:AddChild(itemIcon(row,156))
        panel:AddChild(label(nil,row.name.." ×"..row.amount,math.min(36,math.floor(610/(utf8.len(row.name)+#row.amount+2))),gold))
        if row.description~="" then
            panel:AddChild(UI.Label{width="100%",text=row.description,fontSize=26,lineHeight=1.35,
                fontColor=white,textAlign="center",whiteSpace="normal",pointerEvents="none"})
        end
        detail:AddChild(panel)
        bottomHint(detail,"hero_reward_back","点击返回")
        root:AddChild(detail)
    end
    overlay=render(root,page.rows,page.preview,advance,inspect,page.more)
    if page.autoClose then
        local elapsed=0
        function overlay:Update(dt)
            if detail then elapsed=0;return end
            elapsed=elapsed+dt
            if elapsed>=2 then advance() end
        end
    end
end

function M.isOpen(root)
    return root.heroRewardQueue~=nil and #root.heroRewardQueue>0
end

function M.enqueue(root,ok,receipt,preview)
    local pages=View.pages(ok,receipt)
    if #pages==0 then return end
    local queue=root.heroRewardQueue or {}
    root.heroRewardQueue=queue
    local start=#queue==0
    for i,rows in ipairs(pages) do
        queue[#queue+1]={rows=rows,preview=preview,more=i<#pages,autoClose=receipt.autoClose}
    end
    if start then display(root,queue) end
end
return M
