local UI = require('urhox-libs/UI')
local M = {}

-- 装备与宝石共用右上角的白字黑描边等级角标。
function M.Create(text, id)
    return UI.Label {id=id, position='absolute', right=10, top=9,
        width=60, height=28, zIndex=10, text=text,
        fontSize=22, textAlign='right', fontColor={255,255,255,255}, fontWeight='bold',
        textStroke={width=2,color='#000000'}, pointerEvents='none'}
end

return M
