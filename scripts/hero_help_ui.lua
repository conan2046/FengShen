-- 玩法说明用 720 宽逻辑坐标。宿主仍负责遮罩、标题、关闭与可选的底部操作。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local D=require("hero_dialog")
local Text=require("hero_skill_text")
local M={}
local numerals={"一","二","三","四","五","六","七","八","九","十"}
local ink,accent="#233F55","#A35319"
local size,lineH,indent=34,44,42

-- 每节首项为标题，简短提示传 false。先按实显字宽换行，再确定窗口和内容高度。
local function layout(sections,width)
    local face=Theme.FontFace(nil,"normal")
    local rows,y={},0
    for i,section in ipairs(sections) do
        if i>1 then y=y+15 end
        if section[1] then
            local heading=section[1]
            if #sections>1 and #sections<=#numerals then heading=numerals[i].."、"..heading end
            rows[#rows+1]={title=heading,y=y}
            y=y+54
        end
        for n=2,#section do
            if n>2 then y=y+9 end
            local numbered=#section>2
            local x=numbered and indent or 0
            local maxWidth=(width-x)*1.5
            local lines=Text.layout(section[n],maxWidth,size,true,face)
            -- 末行仅剩几个字时略收前行，在不增加行数的前提下留出完整短语。
            if #lines>1 then
                local last=lines[#lines]
                local tail=last[#last]
                if tail and tail.x+UI.MeasureTextWidth(tail.text,Theme.FontSize(size),face)<4*Theme.FontSize(size) then
                    local balanced=Text.layout(section[n],maxWidth-3*Theme.FontSize(size),size,true,face)
                    if #balanced==#lines then lines=balanced end
                end
            end
            for j,runs in ipairs(lines) do
                local parts={}
                for _,run in ipairs(runs) do parts[#parts+1]=run.text end
                rows[#rows+1]={text=table.concat(parts),number=numbered and j==1 and (n-1)..".",x=x,y=y}
                y=y+lineH
            end
        end
    end
    return rows,y
end

local function label(parent,str,x,y,w,h,heading)
    D.put(parent,UI.Label{text=str,fontSize=heading and 37 or size,fontWeight=heading and "bold" or "normal",
        fontColor=heading and accent or ink,textAlign="left",verticalAlign="middle",whiteSpace="nowrap",
        pointerEvents="none",lineHeight=1},x+w/2,y+h/2,w,h)
end

-- 多页指南切换时只替换内容，保留原来的页签、滚动容器和确认回调。
function M.content(width,sections,id,view)
    local rows,length=layout(sections,width)
    local full=length+4
    -- 指南各页的行数不同。首屏停在完整正文行，末屏从完整行开始。
    if view and full>view then
        for i=#rows,1,-1 do
            local row=rows[i]
            if not row.title and row.y+lineH<=view then
                view=row.y+lineH
                break
            end
        end
        for _,row in ipairs(rows) do
            if row.y>=full-view then full=row.y+view;break end
        end
    end
    local body=UI.Panel{id=id,width=width*1.5,height=full*1.5,flexShrink=0,pointerEvents="box-none"}
    for _,row in ipairs(rows) do
        if row.title then
            label(body,row.title,0,row.y,width,42,true)
        else
            if row.number then label(body,row.number,0,row.y,indent,lineH) end
            label(body,row.text,row.x,row.y,width-row.x,lineH)
        end
    end
    return body,full,view
end

function M.show(opt,cardWidth,makeCard,sections,style)
    style=style or {}
    local width=math.min(cardWidth-76,560)
    local top,bottom=style.floating and 68 or 92,style.footer or 36
    local body,full=M.content(width,sections)
    local height=math.min(style.maxHeight or 853,math.max(248,top+full+bottom))
    local view=height-top-bottom
    local card,close=makeCard(height)
    local scroll=D.put(card,UI.ScrollView{id=style.id or "help_text",scrollY=true,showScrollbar=false,
        scrollbarInteractive=false},cardWidth/2,top+view/2,width,view)
    if opt and opt.setupScroll then opt.setupScroll(scroll) end
    if view>full then body:SetStyle{height=view*1.5} end
    scroll:AddChild(body)
    return card,height,close
end
return M
