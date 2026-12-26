-- 灵宠、器灵、神通共用。图片与布局参数均以 720 宽为基准。
local UI=require("urhox-libs/UI")
local put=require("hero_dialog").put
local slices=require("evolution_image_slices")
local M={}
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
function M.bottomTab(p,x,y,name,selected,locked)
    require("hero_scroll_skin").tab(p,x,y,name,selected,locked,144,60,locked)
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
