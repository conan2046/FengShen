-- 属性汇总、材料消耗和数量框按 720 逻辑宽度绘制，宿主负责遮罩、返回和点击行为。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local D=require("hero_dialog")
local M={}
local jade,red,brown="#186955","#B53020","#85451D"
local function width(s,n)
    return math.ceil(UI.MeasureTextWidth(s,Theme.FontSize(n),Theme.FontFace("sans","normal"))/1.5)+4
end

local function quantityText(p,x,y,w,h,size,color,stroke,id)
    local label=D.put(p,D.label("",size,color,stroke,id),x,y,w-8,h-4)
    return function(value)
        local s=tostring(value)
        local n=size
        local face=Theme.FontFace(nil,"bold")
        while n>12 and UI.MeasureTextWidth(s,Theme.FontSize(n),face)>(w-8)*1.5 do n=n-1 end
        label:SetStyle{fontSize=n}
        label:SetText(s)
    end
end

-- 单份确认和滑条上方的独立计数不带加减键。
function M.quantity(p,x,y,w,h,size,dark,id,background)
    if background then
        require("hero_scroll_skin").art(p,background,x,y,w,h)
    elseif background~=false then
        D.rect(p,x,y,w,h,dark and "#40271D" or "#F6E6CA",dark and "#C9904F" or "#B88853",math.min(11,h*.18))
    end
    return quantityText(p,x,y,w,h,size,dark and "#FFDA88" or D.ink,nil,id)
end

function M.stepKey(p,x,y,plus)
    return require("hero_scroll_skin").art(p,plus and "df_btn_09" or "df_btn_08",x,y,46,46)
end

function M.stepEnabled(key,enabled)
    key:SetStyle{imageTint=enabled and {255,255,255,255} or {115,144,202,255}}
end

-- 灵田同款。两端圆心与按钮中心对齐，宿主沿用原热区、按压反馈和回调。
function M.stepper(p,left,right,y,size,id)
    local mid=(left+right)/2
    require("hero_scroll_skin").art(p,"dtxz_ys_04",mid,y,right-left+36,36)
    local set=quantityText(p,mid,y,right-left-46,38,size,"#FFFFFF","#213F61",id)
    return set,M.stepKey(p,left,y,false),M.stepKey(p,right,y,true)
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
    require("hero_item_access_ui").hit(p,id,x,y,math.min(w,tw+size+32),math.max(size,42),need)
    D.word(p,s,x+(size+10)/2,y,tw,math.max(34,size),font,color)
    return icon
end

-- 每组含标题、{名称, 数值} 列表和可选空态。按实际字宽配对，长项单独占一行。
function M.attributes(opt,groups,makeCard,style)
    style=style or {}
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
            if style.titleBackground then style.titleBackground(body,cx,y,536,41)
            else D.rect(body,cx,y,536,41,"#F3E4C9",nil,9) end
            D.word(body,line.title,cx,y,512,40,23,style.titleColor or brown)
        elseif line.empty then
            D.word(body,line.empty,cx,y,520,46,22,"#79604B")
        else
            if i>1 and lines[i-1][1] then D.rect(body,cx,y-26,516,1,style.divider or "#EBD7B6") end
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
