-- 洞府与主城的建筑交互。图标和牌匾共享选择、按压、移出和取消状态。
local UI=require("urhox-libs/UI")
local skin=require("hero_realm_skin")
local function sign(root,name,x,y,id,map,scale)
    local extra=math.max(0,utf8.len(name)-3)*24
    local signScale=1.36*scale
    local w,h=(186+extra)*signScale,56*signScale
    skin.ornament(root,x,y,w,h,function(path,_,ctx)
        nvgScale(ctx,signScale,signScale)
        local shape={8,28,23,21,30,12,38,10,42,7,78,7,93,2,108,7,144,7,148,10,
            156,12,163,21,178,28,163,35,156,44,148,46,144,49,108,49,93,54,
            78,49,42,49,38,46,30,44,23,35}
        -- 四字名称只延长中段，左右云纹与描边保持原尺寸。
        for i=1,#shape,2 do
            if shape[i]>93 then shape[i]=shape[i]+extra
            elseif shape[i]==93 then shape[i]=93+extra/2 end
        end
        local locked=not map.open[id]
        local edge=locked and 0x24282c or 0x102132
        local fill=locked and 0x3d444b or 0x10374a
        path(shape,fill,edge,6)
        path(shape,fill,locked and 0xd2d6d8 or 0xffdc83,2)
        for _,side in ipairs({1,-1}) do
            local cloud={2,33,8,26,15,25,19,20,25,20,30,25,35,19,42,18,46,22,
                45,27,40,28,39,25,42,24,39,22,35,26,38,30,44,31,34,35,22,34,14,31}
            for i=1,#cloud,2 do cloud[i]=side==1 and cloud[i] or 186+extra-cloud[i] end
            path(cloud,locked and 0xe8e9eb or 0xffedb0,edge,1.6)
        end
    end)
    root:AddChild(UI.Label{position="absolute",left=(x-w/2)*1.5,top=(y-33*scale)*1.5,width=w*1.5,height=96*scale,
        text=name,fontSize=39*scale,fontWeight="bold",fontColor="#fff8d9",textAlign="center",
        verticalAlign="middle",lineHeight=1.05,textStroke={width=3*scale,color="#241609"},pointerEvents="none"})
    return w,h
end

return function(opt,unlocked,onOpen,onLocked,bindPressFeedback)
    local art,prefix,entries,scene,sh=opt.art,opt.prefix,opt.entries,opt.scene,opt.height
    local map={icons={},open={},dots={}}
    local selected,pressed
    local function paint()
        for id,node in pairs(map.icons) do
            local state="locked"
            if map.open[id] then
                state=(pressed or selected)==id and "selected" or "unlocked"
            end
            local path=art..id.."_"..state..".png"
            if node.props.backgroundImage~=path then node:SetStyle{backgroundImage=path} end
        end
    end
    function map.select(id)
        if id and not map.open[id] then return false end
        pressed,selected=nil,id
        paint()
        return true
    end
    function map.setUnlocked(id,enabled)
        assert(map.icons[id],"未知建筑入口")
        map.open[id]=enabled==true
        if not map.open[id] then
            if pressed==id then pressed=nil end
            if selected==id then selected=nil end
        end
        paint()
    end
    local root,begin,finish,lift=scene(map)
    for _,row in ipairs(entries) do
        local id,title,x,y,w,h,sx,sy=table.unpack(row)
        -- 仅差少量高度时把最下方的遗物和牌匾一起上移，保留地图与图标原比例。
        if lift and id=="relic" then y,sy=y-lift,sy-lift end
        local function down(ev)
            begin(ev)
            if map.open[id] and ev and ev:IsPrimaryAction() then pressed=id;paint() end
        end
        local function release()
            finish()
            if pressed==id then pressed=nil;paint() end
        end
        local function activate()
            if not map.select(id) then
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
        map.icons[id]=target(prefix.."_icon_"..id,x,y,w,h)
        map.open[id]=unlocked and unlocked[id]==true or false
        local labelW,labelH=sign(root,title,sx,sy,id,map,opt.signScale or 1)
        local label=target(prefix.."_label_"..id,sx-labelW/2,sy-labelH/2,labelW,labelH)
        -- 牌匾与建筑共用同一个视觉目标，牌匾和红点保持原位。
        local icon=map.icons[id]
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
        if opt.dots[id] then
            local dot=require("hero_auto_fx").diamond(root,sx+labelW/2-4,sy-labelH*15/44,prefix.."_dot_"..id)
            dot:SetVisible(false)
            map.dots[id]=dot
        end
    end
    paint()
    -- 真实纹理到达前遮住零散牌匾；底栏仍可离开，弱网超时也不会锁住入口。
    local images=require("urhox-libs/UI/Core/ImageCache")
    local cover=UI.Panel{id=prefix.."_loading",position="absolute",left=0,top=0,width=opt.width or 1080,height=sh,
        backgroundColor="#B9EAF5",justifyContent="center",alignItems="center",onClick=function()end}
    cover:AddChild(UI.Label{text="正在进入"..opt.title.."…",fontSize=30,fontColor="#375F70"})
    map.root:AddChild(cover)
    local elapsed=0
    local function ready(path,width)
        images.Get(path)
        return images.GetSize(path)>=width
    end
    function cover:Update(dt)
        elapsed=elapsed+dt
        if elapsed<8 then
            for _,file in ipairs(opt.backgrounds) do if not ready(art..file,720) then return end end
            for _,row in ipairs(entries) do
                local texture=opt.textures and opt.textures[row[1]] or map.icons[row[1]].props.backgroundImage
                if not ready(texture,row[9] or row[5]) then return end
            end
        end
        self:SetVisible(false)
        self.Update=nil
    end
    return map
end
