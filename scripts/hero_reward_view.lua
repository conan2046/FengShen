-- 先按回执顺序分页，再在页内排序。展示层不更改原始回执。
local Resources=require("hero_resources")
local lookup=require("hero_config_pages")(require("hero_presentation_config"))
local M={pageSize=15}
local colors={{175,169,155,255},{112,217,103,255},{91,169,255,255},{200,114,255,255},
    {255,189,43,255},{249,84,66,255},{255,122,196,255}}
local function before(a,b)
    for _,key in ipairs({"quality","ordination","spineBox","count","id"}) do
        if a[key]~=b[key] then return a[key]>b[key] end
    end
    return (a.order or 0)<(b.order or 0)
end

M.before=before

function M.describe(id)
    local item=Resources.item(id)
    local data=id==require("hero_coupon_config").id and {ordination=0,spineBox=0} or assert(lookup(id))
    local name=item.nameCN
    if not name or name=="" then name="物品 "..id end
    local q=item.quality
    local color=colors[math.min(#colors,math.max(1,q))]
    return {id=id,name=name:gsub("侍从","仙侍"),rune=item.rune,runeGrade=item.runeGrade,
        description=(item.displayDesc or data.desc):gsub("<.->",""):gsub("侍从","仙侍"):gsub("祝福等级","世界等级"),
        icon=item.icon or 15,quality=q,ordination=data.ordination,spineBox=data.spineBox,
        border=color,base={color[1]//2,color[2]//3,color[3]//2,255}}
end

function M.pages(ok,receipt)
    if not ok or not receipt or receipt.duplicate or not receipt.grants then return {} end
    local pages={}
    for i,grant in ipairs(receipt.grants) do
        if (i-1)%M.pageSize==0 then pages[#pages+1]={} end
        local row=M.describe(grant.itemId)
        row.order=i
        row.count=assert(math.tointeger(grant.count))
        row.amount=tostring(row.count)
        local page=pages[#pages]
        page[#page+1]=row
    end
    for _,page in ipairs(pages) do table.sort(page,before) end
    return pages
end
return M
