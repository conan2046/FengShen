local UI = require('urhox-libs/UI')
local Theme=require('urhox-libs/UI/Core/Theme')
local M = {}

-- 装备与宝石共用右上角的白字黑描边等级角标。
function M.Create(text, id)
    return UI.Label {id=id, position='absolute', right=10, top=9,
        width=60, height=28, zIndex=10, text=text,
        fontSize=22, textAlign='right', fontColor={255,255,255,255}, fontWeight='bold',
        textStroke={width=2,color='#000000'}, pointerEvents='none'}
end

-- 装备等级与右上角的强化值分开。旧实例的等级与背包一致，使用境界序号。
function M.Equipment(id,width)
    local label=UI.Label{id=id,position="absolute",right=7,bottom=6,width=width-9,height=27,
        fontSize=22,text="",textAlign="right",fontWeight="bold",verticalAlign="middle",lineHeight=1,
        fontColor={255,255,255,255},textStroke={width=2,color="#2B190F"},pointerEvents="none",visible=false}
    local function update(item,gemRow)
        local level=item and (item.level or item.realm)
        label:SetVisible(level~=nil)
        if not level then return end
        local value=tostring(level).."级"
        local size=24/Theme.FontSize(1)
        while size>8 and UI.MeasureTextWidth(value,Theme.FontSize(size),Theme.FontFace(nil,"bold"))>width-13 do
            size=size-1
        end
        label:SetStyle{fontSize=size,bottom=gemRow and 39 or 6}
        label:SetText(value)
    end
    return label,update
end

return M
