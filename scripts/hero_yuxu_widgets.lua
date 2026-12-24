-- 玉虚宫三页共用的 720 坐标控件，图标始终等比绘制。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local Skin=require("hero_realm_skin")
local Y=require("hero_yuxu")
local put=D.put
local W={jade="#1D6558",ink="#442918",red="#A44021",paper="#FFF5DA",gold="#915622"}
function W.text(p,s,x,y,w,n,color,stroke)
    return D.word(p,tostring(s),x,y,w,n*1.8,n*1.24,color or W.ink,stroke)
end
function W.tap(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="yx_"..id,onClick=fn},x,y,w,h)
end
function W.art(p,key,x,y,w,h)
    return put(p,UI.Panel{backgroundImage="image/hero_yuxu/"..key..".png",backgroundFit="contain",
        pointerEvents="none"},x,y,w,h or w)
end
function W.dot(p,x,y)
    put(p,UI.Panel{backgroundImage=require("gamedata").cfg.assets.ui_red_dot,backgroundFit="contain",pointerEvents="none"},x,y,20,20)
end
function W.button(p,id,label,x,y,w,h,fn,style)
    local b=W.tap(p,id,x,y,w,h,fn)
    local colors=style=="gold" and {"#F3C16F","#985425","#FFE6A4","#552C12"}
        or style=="pale" and {"#F9E7C5","#A07645","#FFF7DF","#6E4323"}
        or style=="off" and {"#D9D0C1","#8C8170","#EEE7DA","#746556"}
        or {"#287365","#49301D","#7CB49B","#FFF5DA"}
    D.rect(b,w/2,h/2,w,h,colors[1],colors[2],15)
    D.rect(b,w/2,h/2,w-7,h-7,nil,colors[3],12):SetStyle{borderWidth=1.2}
    W.text(b,label,w/2,h/2-1,w-16,math.min(26,h*.43),colors[4])
    return b
end
function W.bar(p,x,y,w,h,f)
    D.rect(p,x,y,w,h,"#DFCEB1","#A0794C",h*.75)
    local a=math.min(1,f)*(w-4)
    if a>1 then D.rect(p,x-w/2+2+a/2,y,a,h-4,W.jade,nil,h*.7) end
end
function W.check(p,id,label,x,y,on,fn,dark)
    local w=34+utf8.len(label)*21
    W.tap(p,id,x+w/2-12,y,w,39,fn)
    D.rect(p,x,y,24,24,on and W.jade or W.paper,"#724B28",5)
    if on then
        Skin.ornament(p,x,y,24,24,function(path)path({4,11,10,17,20,5},nil,0xfff6ce,3)end)
    end
    W.text(p,label,x+w/2+5,y,w-24,19,dark and W.paper or W.ink,dark and W.ink)
end
function W.grid(p,b,x,y,selected)
    local color=b and ({"#B8B5A4","#89B990","#70A9CF","#A582BD","#D89C46","#D76C4F"})[math.min(6,b.q//3+1)] or "#F0DFC3"
    D.rect(p,x,y,101,101,color,"#795538",12)
    D.rect(p,x,y,94,94,nil,"#FFF0CE",9)
    if b then
        W.art(p,Y.icon(b),x,y-7,79,74)
        D.rect(p,x,y+33,80,25,W.jade,nil,7)
        W.text(p,b.other and (b.plus==1 and "特殊" or "秘卷") or b.id<200 and "上卷" or "下卷",x,y+33,73,16,W.paper)
    end
    if selected then D.selection(p,x,y,118) end
end
function W.list(v,p,id,x,y,w,h)
    local l=put(p,UI.ScrollView{id="yx_"..id,scrollY=true,showScrollbar=false,scrollbarInteractive=false},x,y,w,h)
    v.opt.setupScroll(l)
    return l
end
function W.row(list,w,h)
    local p=UI.Panel{width=w*1.5,height=h*1.5,flexShrink=0,pointerEvents="box-none"}
    list:AddChild(p)
    return p
end
function W.dialog(v,title,height)
    if v.mask then v.mask:Destroy() end
    local mask=W.tap(v.page,"mask",360,v.height/2,720,v.height,function()end)
    mask:SetStyle{backgroundColor={24,13,7,158}}
    v.mask=mask
    local function close()
        if v.mask==mask then v.mask=nil;mask:Destroy() end
    end
    mask.props.onClick=close
    local card=D.card(mask,360,v.height/2,612,height,v.opt,"yx_card")
    if height+90>v.height then card:SetStyle{scale=v.height/(height+90)} end
    Skin.heading(card,title,"yx_close",close,v.opt.bindPressFeedback)
    return card,close
end
function W.info(v,title,lines)
    local h=193+#lines*48
    local card,close=W.dialog(v,title,math.min(1090,h))
    local list=W.list(v,card,"info",306,68+math.min(897,h-193)/2,552,math.min(897,h-193))
    for i,s in ipairs(lines) do
        W.text(W.row(list,552,48),s,276,24,535,21,i==1 and W.jade or W.ink)
    end
    W.button(card,"ok","知道了",306,math.min(1090,h)-64,180,62,close)
end
function W.percent(n) return string.format("%.2f%%",n/100) end
function W.stat(a) return Y.attr(a[1]).." +"..W.percent(a[2]) end
-- 只有空间小于下部控件最小高度时才滚动，不缩放场景或整个页面。
function W.body(v,top)
    if v.extra>=0 then return v.page end
    local visible=v.height-92-top
    local scroll=W.list(v,v.page,"body",360,top+visible/2,720,visible)
    local row=W.row(scroll,720,1188-top)
    v.body=put(row,UI.Panel{pointerEvents="box-none"},360,640-top,720,1280)
    return v.body
end
function W.bottom(v)
    local p=put(v.page,UI.Panel{backgroundColor="#FCF3E7"},360,v.height-46,720,92)
    D.rect(p,360,1,720,2,"#986837")
    F.back(p,v.opt,"yx_back",v.back,46)
    for i,s in ipairs({"研读","拼合","供奉"}) do
        local x=199+174*(i-1)
        F.tab(p,x,45,s,v.tab==i)
        W.tap(p,"tab"..i,x,45,160,76,function()v.switch(i)end)
    end
    if v.data.pending>0 or v.unclaimed then W.dot(p,444,17) end
end
return W
