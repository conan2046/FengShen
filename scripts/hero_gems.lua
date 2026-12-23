-- 常规宝石在掉落、背包和物品详情中的属性描述。
local icons=require("equipment_icons")
local G={}
function G.format(s,value)
    if s.attr>6 then
        local tenths=(value+5)//10
        return string.format("%d",tenths//10)..(tenths%10>0 and "."..(tenths%10) or "").."%"
    end
    local n=tostring(value)
    return (n:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
function G.effect(id)
    local s,l=icons.GemInfo(id)
    return s.label.." +"..G.format(s,s.values[l])
end
return G
