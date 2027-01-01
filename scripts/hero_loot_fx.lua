-- 战场掉落和功能开启使用 Spine。装备比较的回纹与游光由卡面独立绘制。
local UI=require("urhox-libs/UI")
local M={}
local base="image/effects/hero_loot/"
local ready={}
local function request(name)
    if ready[name] then return end
    if cache and cache.DownloadResource then
        ready[name]="loading"
        cache:DownloadResource(base..name..".png",function(ok) ready[name]=ok end)
    else ready[name]=true end
end

function M.play(host,name,anim,loop,sx,sy,dy)
    request(name)
    local fx=UI.Spine{position="absolute",left=0,top=0,width="100%",height="100%",
        animation=anim,loop=loop,pma=false,defaultMix=0,pointerEvents="none"}
    local update=fx.Update
    function fx:Update(dt)
        if not self.spineInstance_ then
            if ready[name]~=true or self.failed then return end
            if not self:LoadSpine(base..name..".skel") then self.failed=true;return end
        end
        update(self,dt)
    end
    function fx:Render(nvg)
        local inst=self.spineInstance_
        if not inst then return end
        local l=self:GetAbsoluteLayout()
        if l.w<=0 or l.h<=0 then return end
        inst:SetScale(sx,-sy)
        inst:SetPosition(l.x+l.w/2,l.y+l.h/2+(dy or 0))
        inst:UpdateWorldTransform()
        nvgSpineRender(nvg,inst)
    end
    host:AddChild(fx)
    return fx
end

-- 以纸底为原点。饰线中心落在外框的品质色带之内，卡高随词条变化。
function M.edge(host,q,width,height,inset)
    local w,h=width/1.5,height/1.5
    local t,d=0,4.8
    local r,g,b=table.unpack(q.fill)
    local ink=(q.rim[1]//2<<16)|(q.rim[2]//2<<8)|(q.rim[3]//2)
    local jade=(r<<16)|(g<<8)|b
    local corner={d,37,d,17,11,17,11,11,17,11,17,d,37,d}
    local gem={d,d+4,d+4,d,d+8,d+4,d+4,d+8}
    local ornament=require("hero_realm_skin").ornament
    local fx=ornament(host,(width-2*inset)/3,(height-2*inset)/3,w,h,function(path,_,c)
        local pulse=.5+.5*math.cos(t*2.8)
        local flash=math.max(0,1-t/.52)
        local function rim(size,color)
            nvgBeginPath(c)
            nvgRoundedRect(c,d,d,w-2*d,h-2*d,3)
            nvgStrokeWidth(c,size)
            nvgStrokeColor(c,color)
            nvgStroke(c)
        end
        rim(7,nvgRGBA(r,g,b,math.floor(48+32*pulse+80*flash)))
        rim(3.4,nvgRGBA(r,g,b,238))
        rim(1.3,nvgRGBA(255,253,221,math.floor(96+62*pulse+83*flash)))
        for i=0,3 do
            local right,bottom=i%2==1,i>=2
            nvgSave(c)
            nvgTranslate(c,right and w or 0,bottom and h or 0)
            nvgScale(c,right and -1 or 1,bottom and -1 or 1)
            path(corner,nil,ink,4)
            path(corner,nil,0xffedbe,2)
            path(gem,jade,ink,1.6)
            nvgRestore(c)
        end
        -- 两束相对的光沿框移动，拖尾渐隐。经过拐角时尾迹分段，避免斜穿正文。
        local a,bh=w-2*d,h-2*d
        local span=a+bh
        local pos=(t*222+a*.22)%span
        for i=1,2 do
            nvgSave(c)
            if i==2 then nvgTranslate(c,w,h);nvgScale(c,-1,-1) end
            local function trail(lo,hi,x,y,dx,dy)
                local head,tail=math.min(pos,hi),math.max(pos-78,lo)
                if head<=tail then return end
                local function point(s) return x+(s-lo)*dx,y+(s-lo)*dy end
                local x0,y0=point(pos-78)
                local x1,y1=point(pos)
                nvgBeginPath(c)
                nvgMoveTo(c,point(tail))
                nvgLineTo(c,point(head))
                nvgStrokeWidth(c,3.2)
                nvgStrokePaint(c,nvgLinearGradient(c,x0,y0,x1,y1,nvgRGBA(r,g,b,0),nvgRGBA(255,255,232,255)))
                nvgStroke(c)
            end
            if pos<78 then trail(-bh,0,d,h-d,0,-1) end
            trail(0,a,d,d,1,0)
            if pos>a then trail(a,span,w-d,d,0,1) end
            local x,y=d+math.min(pos,a),d+math.max(0,pos-a)
            nvgTranslate(c,x,y)
            local s=3.3+pulse
            path({0,-s,1,-1,s,0,1,1,0,s,-1,1,-s,0,-1,-1},0xffffed)
            nvgRestore(c)
        end
    end)
    function fx:Update(dt) t=t+dt end
end

local colors={[3]="blue",[4]="purple",[5]="yellow",[6]="red",[7]="pink",[8]="blue",[9]="orange"}
-- 元祖起每五个星级共用一种柱色，比较卡仍按每档配置精确染色。
local stars={"yellow","red","purple","pink","blue","blue","red","yellow","yellow","blue",
    "purple","red","orange","yellow","red","purple","blue","purple","yellow"}
local function ground(q)
    if q<=1 then return "efx_box_background_white" end
    if q==2 then return "efx_box_background_green" end
    return "efx_box_main_"..(colors[q] or stars[math.floor(q/5)-1] or "yellow")
end
local function remove(list,i)
    local entry=table.remove(list,i)
    if entry.node.parent then entry.node:Destroy() end
end
function M.clear(view)
    local list=view.groundLoot
    if not list then return end
    for i=#list,1,-1 do remove(list,i) end
    view.groundLoot=nil
end

function M.drop(view,rt,items,origin)
    local geo=require("gameui_layout")
    local list=view.groundLoot or {}
    view.groundLoot=list
    local sx=origin.x-geo.OX
    local floor=geo.sceneTop+geo.groundFront+28
    for i,item in ipairs(items) do
        if #list>=8 then remove(list,1) end
        local q=item.quality
        local offset=(i-(#items+1)/2)*104
        local x=math.max(112,math.min(978,sx+offset+(sx>820 and -50 or 50)))
        for _,v in ipairs(list) do
            if math.abs(x-v.x)<88 then x=v.x>820 and v.x-100 or v.x+100 end
        end
        local node=UI.Panel{id="ground_loot_"..item.id,position="absolute",width=96,height=96,
            left=sx-48,top=floor-148,pointerEvents="none"}
        view.stage:AddChild(node)
        local scale=q<=1 and 1.85 or 1.5
        M.play(node,ground(q),"animation",true,scale,scale,0)
        node:AddChild(UI.Panel{position="absolute",left=10,top=6,width=76,height=76,
            backgroundImage=require("equipment_icons").Item(item),backgroundFit="contain",pointerEvents="none"})
        list[#list+1]={node=node,id=item.id,rt=rt,start=sx,x=x,y=floor,age=0,distance=rt.distance or 0}
    end
end

-- 开启低战力分解时仍可能要手选。先播完落地，再让结算层决定展示或自动处理。
function M.update(view,rt,dt,visible)
    local list=view.groundLoot
    if not list then return end
    if not visible then M.clear(view);return end
    local wait=false
    for i=#list,1,-1 do
        local v=list[i]
        local t=v.age+dt
        v.age=t
        local u=math.min(1,t/.5)
        local bounce=math.max(0,math.min(1,(t-.5)/.2))
        local height=100*(1-u)^2+800*u*(1-u)+100*bounce*(1-bounce)+20*bounce^2
        local x=v.start+(v.x-v.start)*u-math.max(0,(rt.distance or 0)-v.distance)
        -- 入队后按实际拾取结果退场。只开启自动分解时，仍待手选的装备不能定时消失。
        if v.rt~=rt or x<110 or rt.state=="dead" or t>=.83 and not require("hero_compare").queued(v.id) then
            remove(list,i)
        else
            v.node:SetStyle{left=x-48,top=v.y-height-48}
            if t<.83 then wait=true end
        end
    end
    if #list==0 then view.groundLoot=nil end
    return wait
end
return M
