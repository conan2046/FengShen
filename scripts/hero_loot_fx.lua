-- 征战掉落、装备比较和功能开启共用原版 Spine。骨架原点由宿主决定，不对透明边做自动裁切。
local UI=require("urhox-libs/UI")
local M={}
local base="image/effects/hero_loot/"
local edge="efx_main_zhuangbeipinji_xiyou"
local ready={}
local function request(name)
    if ready[name] then return end
    if cache and cache.DownloadResource then
        ready[name]="loading"
        cache:DownloadResource(base..name..".png",function(ok) ready[name]=ok end)
    else ready[name]=true end
end

function M.play(host,name,anim,loop,sx,sy,dy,tint)
    request(name)
    local fx=UI.Spine{position="absolute",left=0,top=0,width="100%",height="100%",
        animation=anim,loop=loop,pma=false,defaultMix=0,pointerEvents="none"}
    local update=fx.Update
    function fx:Update(dt)
        if not self.spineInstance_ then
            if ready[name]~=true or self.failed then return end
            if not self:LoadSpine(base..name..".skel") then self.failed=true;return end
            if tint then
                self.tinted={}
                for _,key in ipairs(self:GetSlotNames()) do
                    self.tinted[#self.tinted+1]=self:FindSlot(key)
                end
            end
        end
        update(self,dt)
    end
    function fx:Render(nvg)
        local inst=self.spineInstance_
        if not inst then return end
        local l=self:GetAbsoluteLayout()
        if l.w<=0 or l.h<=0 then return end
        if tint then
            for _,slot in ipairs(self.tinted) do
                local _,_,_,alpha=slot:GetColor()
                self.tinted[slot]=alpha
                slot:SetColor(tint[1]/255,tint[2]/255,tint[3]/255,alpha*.68)
            end
        end
        inst:SetScale(sx,-sy)
        inst:SetPosition(l.x+l.w/2,l.y+l.h/2+(dy or 0))
        inst:UpdateWorldTransform()
        nvgSpineRender(nvg,inst)
        if tint then
            for _,slot in ipairs(self.tinted) do slot:SetColor(1,1,1,self.tinted[slot]) end
        end
    end
    host:AddChild(fx)
    return fx
end

function M.edge(host,q,h)
    -- 按原骨架的 540 基准高度贴合卡框，中心下移 6 个原图像素。
    M.play(host,edge,edge,true,1.5,h/540,9,q.fill)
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

function M.drop(view,rt,items,origin,auto)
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
        if q>=2 then request(edge) end
        list[#list+1]={node=node,rt=rt,start=sx,x=x,y=floor,age=0,distance=rt.distance or 0,auto=auto}
    end
end

-- 只在波间等到落地，不改战斗时间、掉落回执或自动换装结果。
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
        if v.rt~=rt or v.auto and t>=3 or x<110 or rt.state=="dead" then
            remove(list,i)
        else
            v.node:SetStyle{left=x-48,top=v.y-height-48,opacity=v.auto and math.min(1,(3-t)*4) or 1}
            if not v.auto and t<.83 then wait=true end
        end
    end
    if #list==0 then view.groundLoot=nil end
    return wait
end
return M
