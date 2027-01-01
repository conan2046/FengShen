-- 编写和服务端共用边界。UID 保留原始字符串，空值与格式错误分别处理。
local M={titleLimit=30,bodyLimit=500,days=30,item=103,count=1}
function M.textOK(title,body)
    local function valid(s,n)
        if type(s)~="string" or #s>n*4 or s:find("[%z\1-\9\11-\31\127]") then return false end
        local len=utf8.len(s)
        return len and len<=n and s:gsub("　",""):find("%S")~=nil
    end
    return valid(title,M.titleLimit) and not title:find("\n") and valid(body,M.bodyLimit)
end
function M.audience(to)
    if to=="" then return "all" end
    if type(to)=="string" and #to<=19 and to:match("^[1-9]%d*$") then return "one" end
    return "invalid"
end
function M.authorized(to,uid,item,count)
    return M.audience(to)=="one" and to==tostring(uid) and item==M.item and count==M.count
end
return M
