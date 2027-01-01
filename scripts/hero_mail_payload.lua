-- 编写和服务端共用边界。UID 保留原始字符串，空值与格式错误分别处理。
local M={titleLimit=30,bodyLimit=500,days=30,item=103,items={103,100,102,101,105,require("hero_coupon_rules").id},protocol=4}
-- 与 hero_resources 的安全整数范围相同。数量、账号经网络传递时始终是十进制字符串。
local allowed={}
for _,id in ipairs(M.items) do allowed[id]=true end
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
    if type(to)=="string" and #to<=19 and to:match("^[1-9]%d*$")
        and tostring(math.tointeger(to))==to then return "one" end
    return "invalid"
end
function M.quantity(value)
    if type(value)~="string" or #value>16 or not value:match("^[1-9]%d*$") then return end
    local n=math.tointeger(value)
    if n and n<=9007199254740991 then return n end
end
function M.pack(grants)
    local out,seen={},{}
    for _,g in ipairs(grants) do
        if not allowed[g.itemId] or seen[g.itemId] or not M.quantity(tostring(g.count)) then return end
        seen[g.itemId]=true
        out[#out+1]=g.itemId.."="..g.count
    end
    if #out>0 then return table.concat(out,",") end
end
function M.unpack(s)
    if type(s)~="string" or #s>160 or s=="" then return end
    local result={}
    for item,n in s:gmatch("(%d+)=(%d+)") do
        result[#result+1]={itemId=math.tointeger(item),count=M.quantity(n)}
    end
    if M.pack(result)==s then return result end
end
function M.validId(s)
    return type(s)=="string" and #s==25 and s:match("^m%x+$")~=nil
end
function M.ids(s)
    if type(s)~="string" or #s>2600 then return end
    local ids,seen={},{}
    for id in s:gmatch("[^,]+") do
        if not M.validId(id) or seen[id] then return end
        ids[#ids+1],seen[id]=id,true
    end
    if #ids<=100 and table.concat(ids,",")==s then return ids end
end
return M
