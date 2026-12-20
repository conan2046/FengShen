-- 洞府场景及入口显示。宿主传入开放状态和业务回调，组件不读写玩家数据。
local UI=require("urhox-libs/UI")
local skin=require("hero_realm_skin")
local M={}
local art="image/hero_camp/"

-- 720×1280 坐标。三态同尺寸同锚点，透明留白和选框已包含在尺寸内。
-- 入口、名称、左上、宽高、牌匾中心
local entries={
    {"power","威能",156,68,256,222,284,48},
    {"mail","邮件",468,204,221,190,567,185},
    {"warehouse","仓库",51,434,256,173,180,411},
    {"gem","宝石",424,516,256,173,550,491},
    {"pet","灵宠",97,853,185,151,165,782},
    {"herb","灵脉采集",508,842,208,253,579,815},
}

local function sign(root,name,x,y)
    local w=47+utf8.len(name)*23
    skin.ornament(root,x,y,w,36,function(path,box)
        local function frame(i,fill,edge,width)
            path({9,1+i,w-9,1+i,w-8,6+i,w-3-i,9+i,w-3-i,27-i,w-8,30-i,w-9,35-i,
                9,35-i,8,30-i,3+i,27-i,3+i,9+i,8,6+i,9,1+i},fill,edge,width)
        end
        frame(0,0x532F24,0x321D1B,2)
        frame(2,0x542E22,0xF3BF77,1)
        for _,a in ipairs({11,w-11}) do
            path({a,14,a+2.7,18,a,22,a-2.7,18},0xFAD68F)
        end
    end)
    root:AddChild(UI.Label{position="absolute",left=(x-w/2)*1.5,top=(y-18.5)*1.5,
        text=name,fontSize=24,width=w*1.5,height=54,fontWeight="bold",
        fontColor={255,243,212,255},textStroke={width=1.3,color="#361912"},lineHeight=1.08,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none"})
end
-- unlocked 为入口名到布尔值的映射。选中与按压分别保存，取消按压时恢复之前的选择。
function M.create(unlocked,onOpen,onLocked,bindPressFeedback)
    local camp={icons={},open={},dots={}}
    local selected,pressed
    local function paint()
        for id,node in pairs(camp.icons) do
            local state="locked"
            if camp.open[id] then
                state=(pressed or selected)==id and "selected" or "unlocked"
            end
            local path=art..id.."_"..state..".png"
            if node.props.backgroundImage~=path then node:SetStyle{backgroundImage=path} end
        end
    end
    function camp.select(id)
        if id and not camp.open[id] then return false end
        pressed,selected=nil,id
        paint()
        return true
    end
    function camp.setUnlocked(id,enabled)
        assert(camp.icons[id],"未知洞府入口")
        camp.open[id]=enabled==true
        if not camp.open[id] then
            if pressed==id then pressed=nil end
            if selected==id then selected=nil end
        end
        paint()
    end
    local root=UI.Panel{id="hero_camp",width=1080,height=1920,backgroundImage=art.."islands.png",
        backgroundFit="cover"}
    root:AddChild(UI.Panel{id="camp_clear",position="absolute",left=0,top=0,width="100%",height="100%",
        onClick=function()camp.select(nil)end})
    camp.root=root
    for _,row in ipairs(entries) do
        local id,title,x,y,w,h,sx,sy=table.unpack(row)
        local function down(ev)
            if camp.open[id] and ev and ev:IsPrimaryAction() then pressed=id;paint() end
        end
        local function release()
            if pressed==id then pressed=nil;paint() end
        end
        local function activate()
            if not camp.select(id) then
                if onLocked then onLocked(id) end
                return
            end
            if onOpen then onOpen(id) end
        end
        local function target(key,left,top,width,height)
            local node=UI.Panel{id=key,position="absolute",left=left*1.5,top=top*1.5,
                width=width*1.5,height=height*1.5,backgroundFit="contain",
                onPointerDown=down,onPointerUp=release,onPointerCancel=release,onPointerLeave=release,
                onClick=activate}
            root:AddChild(node)
            return node
        end
        camp.icons[id]=target("camp_icon_"..id,x,y,w,h)
        camp.open[id]=unlocked and unlocked[id]==true or false
        local labelW=47+utf8.len(title)*23
        local label=target("camp_label_"..id,sx-labelW/2,sy-22,labelW,44)
        -- 牌匾与建筑共用同一个视觉目标，牌匾和红点保持原位。
        local icon=camp.icons[id]
        for _,button in ipairs({icon,label}) do
            local resetScale=bindPressFeedback(button,icon,1.05)
            -- 触屏滑出只有 Move，鼠标才会触发 Leave。
            button.props.onPointerMove=function(ev,node)
                local r=node:GetAbsoluteLayoutForHitTest()
                if ev.x<r.x or ev.x>r.x+r.w or ev.y<r.y or ev.y>r.y+r.h then
                    release()
                    resetScale()
                end
            end
        end
        sign(root,title,sx,sy)
        if id=="warehouse" or id=="pet" then
            local dot=require("hero_auto_fx").diamond(root,sx+labelW/2-4,sy-15,"camp_dot_"..id)
            dot:SetVisible(false)
            camp.dots[id]=dot
        end
    end
    paint()
    return camp
end

return M
