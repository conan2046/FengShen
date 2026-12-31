-- 灵宠、器灵、神通共用。图片与布局参数均以 720 宽为基准。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local put=require("hero_dialog").put
local slices=require("evolution_image_slices")
local M={}
-- 仅装在游戏根和主舞台。Panel 绘制与点击共用此列表，Update 和查找仍遍历原树。
local function covers(layer)
    return layer and layer.props.coversScreen and layer:IsVisible() and (layer.props.opacity or 1)>=1
end

function M.bindLayers(parent)
    local ordered=parent.GetRenderChildren
    local front={}
    function parent:GetRenderChildren()
        local all=ordered(self)
        for i=#all,2,-1 do
            if covers(all[i]) then
                -- 复用数组，关闭一层后不再持有它或它的弹窗。
                table.move(all,i,#all,1,front)
                for k=#front,#all-i+2,-1 do front[k]=nil end
                return front
            end
        end
        for k=#front,1,-1 do front[k]=nil end
        return all
    end
end

function M.hasCover(parent)
    return parent and covers(parent:GetRenderChildren()[1])
end

local titles={pet="灵宠",spirit="器灵",shentong="神通",treasure="藏宝阁",duobao="多宝殿",
    yuxu="玉虚宫",library="藏经楼",kaitian="神器修炼",guard="护法金身",array="太虚阵",gem="宝石",mount="坐骑"}
local function image(p,path,x,y,w,h)
    return put(p,UI.Panel{backgroundImage=path,backgroundFit="contain",pointerEvents="none"},x,y,w,h)
end

-- 源贴图 720×720，只拉伸中段 8px 的纯纸色。目标端固定边换算为设计坐标。
local function drawPaper(self,vg,handle,iw,ih,l,edges,radius,tint,opacity)
    local t,r,b,a=table.unpack(edges)
    local dx=slices.axis(l.x,l.w,a*1.5,r*1.5)
    local dy=slices.axis(l.y,l.h,t*1.5,b*1.5)
    slices.Draw(vg,handle,iw,ih,{0,a,iw-r,iw},{0,t,ih-b,ih},dx,dy,tint,opacity)
end

function M.mount(root,background)
    root.props.coversScreen=true
    if background=="js_bg_01" then
        root:SetStyle{backgroundImage="image/ui_bg/js_bg_01.jpg",
            backgroundFit="sliced",backgroundSlice={585,1,1,1}}
    else
        root:SetStyle{backgroundImage="image/ui_bg/mist_terrace.jpg",
            backgroundFit="sliced",backgroundSlice={600,16,112,16}}
    end
    root.RenderSlicedImage=drawPaper
    return root
end

-- 背景和遮罩占满窗口。内容以 720 宽居中，先扣掉原生菜单和安全区，
-- 再把剩余高度交给页面分配。只有达不到该页最小高度时才等比缩小。
function M.watchPage(layer,minHeight,layout)
    layer:SetStyle{position="absolute",left=0,top=0,overflow="hidden"}
    local content=UI.Panel{position="absolute",width=1080,pointerEvents="box-none"}
    layer:AddChild(content)
    local width,height,inset,foot
    local watch=require("gameui_layout").watchViewport(function(w,h,area)
        local top,bottom=math.max(area.sysTopInset,area.menuBottomInset),area.bottomInset
        if width==w and height==h and inset==top and foot==bottom then return end
        width,height,inset,foot=w,h,top,bottom
        local usable=math.max(1,h-top-bottom)
        local size=math.max(minHeight*1.5,usable)
        layer:SetStyle{width=w,height=h}
        content:SetStyle{left=(w-1080)/2,top=top+(usable-size)/2,height=size,scale=usable/size}
        layout(content,size/1.5,area)
    end,true)
    watch(true)
    local elapsed=0
    function layer:Update(dt)
        elapsed=elapsed+dt
        watch(elapsed>=.5)
        if elapsed>=.5 then elapsed=0 end
    end
    return content
end

-- 弹窗仍用本地 720 坐标，遮罩独立于页内缩放，改变窗口大小时不重建弹窗。
function M.centerPage(layer)
    local center=UI.Panel{position="absolute",left=0,width=1080,height=1920,pointerEvents="box-none"}
    local content=M.watchPage(layer,1160,function(_,h)
        center:SetStyle{top=(h-1280)*.75}
    end)
    content:AddChild(center)
    return center
end

function M.pageMask(layer,id,color,dismiss)
    local mask=UI.Panel{id=id,backgroundColor=color,onClick=dismiss,zIndex=10}
    layer:AddChild(mask)
    return mask,M.centerPage(mask)
end

-- 无角色展示的页面只取云山和页脚。沿用原图中段纸色，云雾在石台上沿前淡出。
function M.mountMist(root)
    M.mount(root)
    local paper={252,243,233,255}
    root:AddChild(UI.Panel{position="absolute",left=0,top=330*1.5,width="100%",height=96*1.5,
        pointerEvents="none",backgroundGradient={type="linear",direction="to-bottom",
            from={252,243,233,0},to=paper}})
    root:AddChild(UI.Panel{position="absolute",left=0,top=425*1.5,width="100%",height=175*1.5,
        pointerEvents="none",backgroundColor=paper})
    return root
end

function M.text(p,text,x,y,w,h,size,color)
    return put(p,UI.Label{text=text,fontSize=size,fontWeight="bold",fontColor=color or "#3D3026",
        textAlign="center",verticalAlign="middle",lineHeight=1.1,whiteSpace="nowrap",pointerEvents="none"},x,y,w,h)
end

function M.plate(p,x,y,w,h,bg,edge)
    return put(p,UI.Panel{backgroundColor=bg,borderColor=edge,borderWidth=2.4,
        borderRadius=math.min(8,math.floor(h*.12+.5))*1.5,pointerEvents="none"},x,y,w,h)
end

function M.title(p,key,top)
    local name=titles[key]
    local width=78+32*utf8.len(name)
    return require("hero_realm_skin").titlePlate(p,name,11+width/2,(top or 0)+48,width,34,51)
end

function M.glyph(p,index,x,y,size)
    if index==45 then return put(p,require("ui_atlas_images").checkmark(),x,y,size,size) end
    local clip=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},x,y,size,size)
    image(clip,"image/ui_atlases/hero_skills.png",(4-(index-1)%8)*size,(4-(index-1)//8)*size,size*8,size*8)
end

function M.action(p,x,y,name,index)
    put(p,UI.Panel{backgroundColor="#FFF1D6",borderRadius=42,borderColor="#735339",
        borderWidth=2,pointerEvents="none"},x,y,50,50)
    M.glyph(p,index,x,y,44)
    M.text(p,name,x,y+36,82,30,17)
end

function M.back(p,opt,id,fn,y,x,w,h)
    w,h=w or 84,h or 78
    local node=put(p,UI.Panel{id=id,onClick=fn},x or 54,y or 1234,w,h)
    local face=image(node,"atlas:common:df_btn_01",w/2,h/2,70,81)
    if opt.bindPressFeedback then opt.bindPressFeedback(node,face,1.05) end
end

-- 底栏按 720 宽坐标右排。弹窗传入自身的右边界，热区与红点使用同一个中心。
function M.tabX(i,count,right)
    return (right or 694)-72-(count-i)*162
end
-- 第 35 帧锁的可见宽度为 98/144。按实际字宽排版，让锁与文字整体居中。
function M.lockedCaption(p,caption,x,y,size)
    local style=caption.props
    local face=Theme.FontFace(style.fontFamily,style.fontWeight)
    local width=UI.MeasureTextWidth(style.text,Theme.FontSize(style.fontSize),face)/1.5
    local gap=7
    caption:SetStyle{left=style.left+(size*98/144+gap)*1.5/2}
    M.glyph(p,35,x-(width+gap)/2,y,size)
end
function M.bottomTab(p,x,y,name,selected,locked)
    local caption=require("hero_scroll_skin").tab(p,x,y,name,selected,locked,144,60)
    if locked then M.lockedCaption(p,caption,x,y,40/1.5) end
end

function M.tab(p,x,y,name,selected,locked)
    local h=selected and 58 or 56
    local wide=utf8.len(name)>=4
    local bg=selected and "#EFC779" or locked and "#E5DDCF" or "#FAF0D9"
    M.plate(p,x,y,150,h,bg,selected and "#6D502D" or "#8B785C")
    M.plate(p,x,y,142,h-8,nil,selected and "#FFF1B8" or "#D9C6A0"):SetStyle{borderWidth=1.5}
    if selected then
        local offset=wide and 60 or 55
        for _,d in ipairs({-offset,offset}) do
            put(p,UI.Panel{backgroundColor="#94602A",rotate=45,pointerEvents="none"},x+d,y,7,7)
        end
    end
    M.text(p,name,x+(locked and not wide and 12 or 0),y-1,108,45,wide and 24 or 26,selected and "#492715" or "#5C5544")
end
return M
