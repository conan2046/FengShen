-- 先按回执顺序分页，再在页内排序。展示层不更改原始回执。
local Resources=require("hero_resources")
local lookup=require("hero_config_pages")(require("hero_presentation_config"))
local M={pageSize=15}
local colors={{175,169,155,255},{112,217,103,255},{91,169,255,255},{200,114,255,255},
    {255,189,43,255},{249,84,66,255},{255,122,196,255}}
-- 灵宠物种 q 独立于物品 quality。大卡、小卡、招募名牌和奖励格按同一档取色。
local petColors={
    [1]={fill={220,237,251,255},edge={63,111,161,255},line="#84AED2",ink="#275080"},
    [2]={fill={240,226,246,255},edge={130,76,155,255},line="#B68FC4",ink="#6A3580"},
    [3]={fill={255,242,178,255},edge={173,132,28,255},line="#D6B441",ink="#735016"},
    [4]={fill={255,219,172,255},edge={197,94,27,255},line="#E79246",ink="#843D0C"},
    [5]={fill={255,214,207,255},edge={180,53,43,255},line="#E68170",ink="#92291D"},
}
function M.petPalette(species)
    return assert(petColors[species.q],"灵宠品质未配置 "..tostring(species.item))
end
local function before(a,b)
    for _,key in ipairs({"quality","ordination","spineBox","count","id"}) do
        if a[key]~=b[key] then return a[key]>b[key] end
    end
    return (a.order or 0)<(b.order or 0)
end

M.before=before

-- ItemTouch.Details 的入口分派。物品类型与卡片实例分开，持有碎片或自选箱不算已获得仙侍。
local details={[3]="gift",[32]="gift",[5]="equipment",[9]="power",[12]="relic",
    [18]="fashion",[24]="wing",[25]="mark",[28]="attendantSkin",[30]="card",[35]="mountTrinket"}
function M.detailKind(id,ownedCard)
    local kind=Resources.item(id).type
    if kind==7 then return ownedCard and "attendantOwned" or "attendant" end
    if kind==22 then return lookup(id).confirmType==11 and "card" or "gift" end
    return details[kind] or "item"
end

function M.huntArt(hunt)
    local art=({19,28,23,38,45,27,20,22,32,39,42,40,24,17,26,37,44,31})[hunt]
    return string.format("image/monster_atlas_spine/icon/%03d.png",art)
end
function M.describe(id)
    local item=Resources.item(id)
    local data=id==require("hero_coupon_config").id and {ordination=0,spineBox=0} or assert(lookup(item.gemSource or id))
    local name=item.nameCN
    if not name or name=="" then name="物品 "..id end
    local q=item.quality
    local card=item.type==22 and require("hero_rift_config").huntCards[id] or nil
    local desc=item.displayDesc or data.desc
    if id==2009002 then
        name="蚀梦太虚残片包"
        desc="第49天起可在仓库打开，获得蚀梦太虚残片。"
    end
    if card then
        desc="秘境狩猎图鉴 · "..require("hero_rift_config").hunts[card.huntId].title..
            "\n"..card.star.."星绘章。提交战利品和钥匙获得，在狩猎绘章或藏经楼绘卷中激活。"
    end
    local pet=item.pet and M.petPalette(item.pet)
    local color=pet and pet.edge or colors[math.min(#colors,math.max(1,q))]
    return {id=id,pet=item.pet,spirit=item.spirit,name=name:gsub("侍从","灵宠"):gsub("仙侍","灵宠"):gsub("暗能","器灵"):gsub("威能","器灵"),rune=item.rune,runeGrade=item.runeGrade,
        huntCard=card,description=desc:gsub("<.->",""):gsub("侍从","灵宠"):gsub("仙侍","灵宠"):gsub("祝福等级","天命等级"):gsub("世界等级","天命等级")
            :gsub("暗能","器灵"):gsub("威能","器灵"),
        mark=item.type==25 and require("hero_marks_config").book[id] or nil,mount=item.mount,
        equipment=item.type==5 and require("hero_gear").item(id) or nil,
        icon=item.icon or 15,quality=q,ordination=data.ordination,spineBox=data.spineBox,hideCount=data.hideCount,
        border=color,base=pet and pet.fill or {color[1]//2,color[2]//3,color[3]//2,255}}
end

-- 秘境按实例展示器灵和铭印，同类普通材料合并。展示顺序不回写结算回执。
function M.riftRows(receipt)
    local cfg=require("hero_rift_config")
    local rows,merged,uidIndex={},{},0
    for _,g in ipairs(receipt.grants) do
        local id=g.itemId
        local power,mark=g.kind=="power",cfg.marks[id]
        local single=power or mark
        for index=1,single and g.count or 1 do
            local row=not single and not g.gift and not g.privilege and merged[id]
            if not row then
                row=M.describe(id)
                row.count,row.order=0,#rows+1
                row.priority=cfg.order[id] and cfg.order[id].priority or 0
                row.section=(Resources.item(id).type==22 and 0 or 3)+(g.gift and 0 or g.privilege and 1 or 2)
                row.markUid=g.markIds and g.markIds[index]
                rows[#rows+1]=row
                if not single and not g.gift and not g.privilege then merged[id]=row end
            end
            row.count=row.count+(single and 1 or g.count)
            row.amount=mark and "" or tostring(row.count)
            if power then
                uidIndex=uidIndex+1
                row.powerUid=receipt.powerIds[uidIndex]
                if receipt.starred and receipt.starred[row.powerUid] then row.name="星辉·"..row.name end
                local level=g.level or receipt.riftLevel
                if level then row.amount=level.."级" end
            end
        end
    end
    table.sort(rows,function(a,b)
        if a.section~=b.section then return a.section<b.section end
        if a.priority~=b.priority then return a.priority>b.priority end
        if a.id~=b.id then return a.id>b.id end
        return a.order<b.order
    end)
    return rows
end

local function riftPages(receipt)
    local pages={}
    for i,row in ipairs(M.riftRows(receipt)) do
        if (i-1)%M.pageSize==0 then pages[#pages+1]={} end
        table.insert(pages[#pages],row)
    end
    return pages
end

function M.pages(ok,receipt)
    if not ok or not receipt or receipt.duplicate or not receipt.grants then return {} end
    -- 主线首件器灵等非秘境奖励也要在排序前逐件绑定 UID。
    if receipt.riftLevel or (receipt.powerIds and receipt.powerIds[1]) then return riftPages(receipt) end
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
    if not receipt.gemMerge then
        for _,page in ipairs(pages) do table.sort(page,before) end
    end
    return pages
end
return M
