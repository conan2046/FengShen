-- 本地 GM 只读核对。模板与登录样本分开显示，切换不触碰当前角色或存档。
local UI = require("urhox-libs/UI")
local Attr = require("hero_attributes")
local Power = require("hero_power")
local config = require("hero_stats_config")
local M = {}

function M.show(root, panel, colors, createScroll, preview)
    if root:FindById("hero_stats_sheet") then return end
    local overlay = UI.Panel {id="hero_stats_sheet", position="absolute", left=0, top=0,
        -- 高于后台战力横幅（550），仍低于新手引导和离线结算。
        width="100%", height="100%", zIndex=600, backgroundColor={0,0,0,165},
        justifyContent="center", alignItems="center", onClick=function() end}
    local card = UI.Panel {width="88%", height="72%", padding=30, gap=16,
        backgroundColor={243,233,210,255}, borderRadius=22, borderWidth=6, borderColor={201,183,138,255}}
    local header = UI.Row {height=64, alignItems="center", justifyContent="space-between"}
    header:AddChild(UI.Label {text="属性核对  ·  职业 "..panel.professionId, fontSize=34, fontColor=colors.ink})
    local nextJob
    if not panel.level then
        nextJob=panel.professionId
    else
        local jobs={}
        for job in pairs(require("hero_origin_config").origins) do jobs[#jobs+1]=job end
        table.sort(jobs)
        for i,job in ipairs(jobs) do
            if job==panel.professionId then nextJob=jobs[i+1]; break end
        end
    end
    header:AddChild(UI.Button {id="hero_stats_next", text=nextJob and ("新号 "..nextJob) or "裸模板",
        width=160, height=58, fontSize=26, backgroundColor=colors.navy, fontColor=colors.white,
        onClick=function()
            local nextPanel=nextJob and require("hero_origin").verify(nextJob) or Attr.profession(2)
            overlay:Destroy()
            M.show(root,nextPanel,colors,createScroll,preview)
        end})
    if preview and panel.level then
        header:AddChild(UI.Button {id="hero_stats_preview",text="看效果",width=146,height=58,fontSize=26,
            backgroundColor=colors.navy,fontColor=colors.white,onClick=function()
                overlay:Destroy()
                preview(panel)
            end})
    end
    header:AddChild(UI.Button {id="hero_stats_close", text="返回", width=138, height=58, fontSize=26,
        backgroundColor=colors.navy, fontColor=colors.white, onClick=function() overlay:Destroy() end})
    card:AddChild(header)
    local caption=panel.level and string.format("角色 %d    等级 %d    称号 %d    ·    含初始装备",
        panel.roleId,panel.level,panel.title) or string.format("角色 %d    属性模板 %d    ·    原始点数", panel.roleId, panel.propId)
    card:AddChild(UI.Label {text=caption,
        fontSize=24, fontColor=colors.ink})
    card:AddChild(UI.Label {id="hero_stats_power", text="战力    "..Power.calculate(panel),
        width="100%", height=76, textAlign="center", fontSize=36, fontColor=colors.white,
        backgroundColor=colors.navy, borderRadius=10})
    local scroll = createScroll("hero_stats_list")
    local list = UI.Panel {gap=5}
    local defs = {}
    for _, def in ipairs(config.attributes) do
        if def.isView == 1 and def.skillAtrType == 0 then defs[#defs+1] = def end
    end
    table.sort(defs, function(a,b) return a.atrType < b.atrType end)
    for i, def in ipairs(defs) do
        local row = UI.Row {height=54, paddingHorizontal=18, alignItems="center",
            backgroundColor=i%2 == 1 and {255,250,236,240} or {232,218,187,150}, borderRadius=6}
        row:AddChild(UI.Label {text=def.nameCN, fontSize=25, fontColor=colors.ink, flexGrow=1})
        row:AddChild(UI.Label {id="hero_stats_"..def.key, text=string.format("%.0f", Attr.get(panel, def.key)),
            fontSize=27, fontColor={145,82,15,255}})
        list:AddChild(row)
    end
    scroll:AddChild(list)
    card:AddChild(scroll)
    overlay:AddChild(card)
    root:AddChild(overlay)
end

return M
