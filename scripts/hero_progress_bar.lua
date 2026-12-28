-- 与灵田库存条共用外观。720 逻辑坐标，文字与点击由调用方保留。
local UI=require("urhox-libs/UI")
return function(parent,x,y,w,h,initial,direction,fillColor)
    local vertical=direction=="down"
    local thickness=vertical and w or h
    local inset=thickness<12 and 1 or 2
    local radius=math.min(8,thickness/2)
    local track=UI.Panel{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,
        width=w*1.5,height=h*1.5,backgroundColor="#112F52",borderRadius=radius*1.5,
        borderWidth=1.5,borderColor="#80B4D6",pointerEvents="none"}
    local width,height=(w-inset*2)*1.5,(h-inset*2)*1.5
    local axis=vertical and "height" or "width"
    local length=vertical and height or width
    local fill=UI.Panel{position="absolute",left=inset*1.5,top=inset*1.5,width=width,height=height,
        backgroundColor=fillColor or "#258CA8",borderRadius=(radius-inset)*1.5,pointerEvents="none"}
    track:AddChild(fill)
    parent:AddChild(track)
    local last
    local function update(ratio)
        local value=math.min(1,math.max(0,ratio))
        if value==last then return end
        last=value
        fill:SetVisible(value>0)
        fill:SetStyle{[axis]=math.max(1.5,length*value)}
    end
    update(initial or 0)
    return update
end
