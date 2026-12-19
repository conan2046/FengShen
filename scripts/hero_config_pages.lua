-- 生成器按编号排序。调用方只读，分片内的相同数组可能共享引用。
return function(index)
    local pages={}
    return function(id)
        local lo,hi=1,#index
        while lo<=hi do
            local mid=(lo+hi)//2
            local page=index[mid]
            if id<page.first then hi=mid-1
            elseif id>page.last then lo=mid+1
            else
                pages[mid]=pages[mid] or require(page.module)
                return pages[mid][id]
            end
        end
        return nil
    end
end
