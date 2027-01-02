-- 720 宽下的字号取整。先按用途定档，再按控件实际预留空间测宽。
-- 保留业务指定的大字、已排版的多行说明及没有固定边界的富文本片段。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local unit=1.5/Theme.FontSize(1)
local badge,small,normal,body=math.ceil(18*unit),math.ceil(22*unit),math.ceil(26*unit),math.ceil(30*unit)

local function fit(value,size,available,face,spacing,floor)
    floor=floor or 8
    local width=UI.MeasureTextWidth(value,Theme.FontSize(size),face,spacing)
    if width<=available-2 or width<=0 then return size end
    size=math.max(floor,math.floor(size*(available-2)/width))
    while size>floor and UI.MeasureTextWidth(value,Theme.FontSize(size),face,spacing)>available-2 do
        size=math.max(floor,size-1)
    end
    return size
end

local function sizeFor(p,source,text,w,h,weight)
    if not source or source>=body or type(w)~="number" or type(h)~="number"
        or w<=0 or h<=0 or p.whiteSpace=="normal" then return source end
    local value=tostring(text or "")
    if value:find("\n",1,true) then return source end
    local available=w-(p.paddingLeft or 0)-(p.paddingRight or 0)
    local height=h-(p.paddingTop or 0)-(p.paddingBottom or 0)
    local goal
    if height<41 or available<60 then
        goal=badge
    elseif height<51 or available<125 or source<=21 then
        goal=small
    elseif height>=60 and available>=450 and (utf8.len(value) or 0)>=14 then
        goal=body
    else
        goal=normal
    end
    local size=math.max(source,goal)
    if size==source or value=="" then return size end
    local face=Theme.FontFace(p.fontFamily,weight or p.fontWeight)
    -- 已按字宽适配过的组件保留其原始下限。不要把上次短文案的放大结果当作下限。
    return fit(value,size,available,face,p.letterSpacing,source)
end
return {sizeFor=sizeFor,fit=fit}
