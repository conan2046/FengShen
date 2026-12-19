-- 通用物品途径浮层。只展示和导航，不处理消耗或发奖。
local UI=require("urhox-libs/UI")
local tile=require("hero_icon")
local routes=require("hero_item_access")
local save=require("hero_resource_save")
local GD=require("gamedata")
local M={}
local ivory={255,240,206,255}
local gold={255,206,104,255}
local muted={224,191,146,255}

local function label(value,w,h,size,color,align)
    return UI.Label{text=value,width=w,height=h,fontSize=size,fontColor=color or ivory,
        lineHeight=1.15,whiteSpace="nowrap",verticalAlign="middle",textAlign=align or "left",
        flexShrink=0,pointerEvents="none"}
end

local function viewport(opt,parent,body,w,h)
    local scroll=UI.ScrollView{width=w,height=h,scrollY=true,showScrollbar=false,flexShrink=0}
    if opt.setupScroll then opt.setupScroll(scroll) end
    scroll:AddChild(body)
    parent:AddChild(scroll)
end

function M.close(root)
    local overlay=root.heroItemAccess
    if overlay then
        root.heroItemAccess=nil
        overlay:Destroy()
    end
end

function M.open(opt,id,selectRoute,extraRoutes)
    local root=opt.root
    local state=save.read(GD.main)
    if not state then return end
    local item=routes.get(state,id)
    for i,route in ipairs(extraRoutes or {}) do table.insert(item.routes,i,route) end
    M.close(root)
    local overlay
    local function close()
        if root.heroItemAccess==overlay then M.close(root) end
    end
    overlay=UI.Panel{id="hero_item_access",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        backgroundColor={0,0,0,166},zIndex=650,alignItems="center",justifyContent="center",onClick=close}
    local listHeight=math.min(547,math.max(1,#item.routes)*138-12)
    local box=UI.Panel{id="hero_item_access_panel",width=732,height=354+listHeight,
        borderWidth=4,borderRadius=11,borderColor={169,116,53,255},backgroundColor={51,32,18,255},
        alignItems="center",paddingTop=31,onClick=function() end}
    local head=UI.Row{width=642,height=224,gap=23}
    local frame=UI.Panel{width=147,height=147,borderWidth=5,borderRadius=7,borderColor=item.border,
        backgroundColor={66,37,23,255},alignItems="center",justifyContent="center"}
    frame:AddChild(tile("rewards",item.icon,134))
    head:AddChild(frame)
    local info=UI.Panel{width=472,height=217}
    info:AddChild(label(item.name,472,49,math.min(31,math.floor(397/utf8.len(item.name)))))
    local amount=UI.Row{width=472,height=43,gap=12}
    amount:AddChild(label("拥有",65,42,26))
    amount:AddChild(label(tostring(item.amount),390,42,26,gold))
    info:AddChild(amount)
    local desc=UI.Label{width=468,text=item.description,fontSize=23,lineHeight=1.28,
        fontColor=ivory,whiteSpace="normal",pointerEvents="none",flexShrink=0}
    viewport(opt,info,desc,472,121)
    head:AddChild(info)
    box:AddChild(head)
    box:AddChild(UI.Panel{width=670,height=3,backgroundColor={191,155,107,141}})
    local title=UI.Row{width=670,height=71,alignItems="center",justifyContent="center",gap=16}
    local function rule()
        return UI.Panel{width=64,height=2,backgroundColor={207,165,109,180}}
    end
    title:AddChild(rule())
    title:AddChild(label("获得途径",148,60,26,muted,"center"))
    title:AddChild(rule())
    box:AddChild(title)
    local body=UI.Panel{width=669,gap=12,flexShrink=0}
    for i,route in ipairs(item.routes) do
        local row=UI.Row{id="hero_item_route_"..i,width=669,height=126,flexShrink=0,
            backgroundColor={92,61,32,255},borderRadius=5,paddingHorizontal=37,alignItems="center",
            onClick=function()
                if root.heroItemAccess~=overlay then return end
                local go=selectRoute or opt.go
                if not go then return end
                close()
                go(route,id)
            end}
        row:AddChild(label(route.name,255,85,26))
        row:AddChild(label(route.action,286,85,25,ivory,"right"))
        row:AddChild(label("›",51,85,42,muted,"right"))
        body:AddChild(row)
    end
    if #item.routes==0 then body:AddChild(label("暂无可用的获取途径",669,126,24,muted,"center")) end
    if #item.routes>4 then viewport(opt,box,body,669,listHeight) else box:AddChild(body) end
    overlay:AddChild(box)
    root.heroItemAccess=overlay
    root:AddChild(overlay)
end
return M
