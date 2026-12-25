-- 属性汇总、材料消耗和数量框按 720 逻辑宽度绘制，宿主负责遮罩、返回和点击行为。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local D=require("hero_dialog")
local M={}
local jade,red,brown="#186955","#B53020","#85451D"
local function width(s,n)
    return math.ceil(UI.MeasureTextWidth(s,Theme.FontSize(n),Theme.FontFace("sans","normal"))/1.5)+4
end

-- 只创建一次底框。增减、滑条和最大值共用同一个文字节点，不拦截旁边的触摸。
function M.quantity(p,x,y,w,h,size,dark,id)
    local bg=dark and "#40271D" or "#F6E6CA"
    local edge=dark and "#C9904F" or "#B88853"
    D.rect(p,x,y,w,h,bg,edge,math.min(11,h*.18))
    local label=D.put(p,D.label("",size,dark and "#FFDA88" or D.ink,nil,id),x,y,w-8,h-4)
    return function(value)
        local s=tostring(value)
        local n=size
        local face=Theme.FontFace(nil,"bold")
        while n>12 and UI.MeasureTextWidth(s,Theme.FontSize(n),face)>(w-8)*1.5 do n=n-1 end
        label:SetStyle{fontSize=n}
        label:SetText(s)
    end
end

function M.amountColor(need,have)
    return have>=need and jade or red
end

function M.amount(need,have,fmt)
    fmt=fmt or require("gamedata").fmtNum
    return fmt(need).." / "..fmt(have),M.amountColor(need,have)
end

function M.cost(p,id,need,have,x,y,w,size,font)
    size,font=size or 42,font or 24
    local s,color=M.amount(need,have)
    local tw=math.min(w-size-10,width(s,font))
    local icon=D.icon(p,id,x-(tw+10)/2,y,size)
    D.word(p,s,x+(size+10)/2,y,tw,math.max(34,size),font,color)
    return icon
end

-- 每组含标题、{名称, 数值} 列表和可选空态。按实际字宽配对，长项单独占一行。
function M.attributes(opt,groups,makeCard)
    local lines={}
    local function add(line) lines[#lines+1]=line end
    for _,g in ipairs(groups) do
        if g.title then add({title=g.title}) end
        local left
        if #g.rows==0 then add({empty=g.empty or "暂无属性加成"}) end
        for _,row in ipairs(g.rows) do
            local cell={name=row[1],value=row[2],muted=row.muted,nw=width(row[1],23),vw=width(row[2],24)}
            if cell.nw+cell.vw+12>234 then
                add({cell,wide=true})
                left=nil
            elseif left then
                left[2]=cell
                left=nil
            else
                left={cell}
                add(left)
            end
        end
    end
    local visible=math.min(#lines,14)*52
    local card=makeCard(visible+112)
    local cx=card.props.width/3
    local body=card
    local top=68
    if #lines>14 then
        local list=D.put(card,UI.ScrollView{scrollY=true,showScrollbar=false,scrollbarInteractive=false},
            cx,top+visible/2,540,visible)
        if opt.setupScroll then opt.setupScroll(list) end
        body=UI.Panel{width=810,height=#lines*78,flexShrink=0}
        list:AddChild(body)
        cx,top=270,0
    end
    for i,line in ipairs(lines) do
        local y=top+(i-.5)*52
        if line.title then
            D.rect(body,cx,y,536,41,"#F3E4C9",nil,9)
            D.word(body,line.title,cx,y,512,40,23,brown)
        elseif line.empty then
            D.word(body,line.empty,cx,y,520,46,22,"#79604B")
        else
            if i>1 and lines[i-1][1] then D.rect(body,cx,y-26,516,1,"#EBD7B6") end
            for j,cell in ipairs(line) do
                local x=cx-260+(j-1)*286
                local w=line.wide and 520 or 234
                local nameW=math.min(cell.nw,w-12-math.min(cell.vw,w*.54))
                local valueW=w-nameW-12
                D.word(body,cell.name,x+nameW/2,y,nameW,46,23,D.ink,nil,"left")
                D.word(body,cell.value,x+w-valueW/2,y,valueW,46,24,cell.muted and "#796C60" or jade,nil,"right")
            end
        end
    end
    return card
end
return M
