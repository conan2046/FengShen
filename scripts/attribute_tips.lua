-- 通用属性提升提示；调用方提供属性定义、显示格式及 Tips 输出。
local M={}

function M.ShowIncreases(previous,current,attributes,format,show)
    for _,attr in ipairs(attributes) do
        local value=current[attr.id] or 0
        local old=previous[attr.id] or 0
        if value>old+0.000001 then
            local before,after=format(attr,old),format(attr,value)
            local prefix=attr.name..'提升 '..before..' -> '
            local highlight=after
            if before==after then
                prefix=attr.name..'属性值 +'
                highlight=string.format('%.4g',value-old)
            end
            show(prefix..highlight,prefix,highlight)
        end
    end
end

return M
