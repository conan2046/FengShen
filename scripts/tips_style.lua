-- 游戏非模态提示的语义配色，调用方应按实际操作结果指定类型。
local M={
    colors={
        info={255,255,255,255},
        success={255,255,255,255},
        warning={255,210,64,255},
        attributeIncrease={115,207,100,255},
    },
}

function M.Color(kind)
    return M.colors[kind] or M.colors.info
end

return M
