-- 与灵田库存条共用外观。720 逻辑坐标，文字与点击由调用方保留。
local ornament=require("hero_realm_skin").ornament
return function(parent,x,y,w,h,initial,direction,fillColor)
    local vertical=direction=="down"
    local thickness=vertical and w or h
    local inset=thickness<12 and 1 or 2
    local radius=math.min(8,thickness/2)
    local width,height=w-inset*2,h-inset*2
    local color=fillColor and tonumber(fillColor:sub(2),16) or 0x258CA8
    local value
    local function update(ratio)
        value=math.min(1,math.max(0,ratio))
    end
    update(initial or 0)
    -- 底框和填充共用一次布局，避免子节点重复计算边框或分别取整而偏向右下。
    ornament(parent,x,y,w,h,function(_,box)
        box(0,0,w,h,radius,0x112F52,0x80B4D6,1)
        if value<=0 then return end
        local fw=vertical and width or math.max(1,width*value)
        local fh=vertical and math.max(1,height*value) or height
        box(inset,inset,fw,fh,math.min(radius-inset,fw/2,fh/2),color)
    end)
    return update
end
