local UI=require("urhox-libs/UI")
local frames=require("hero_rift_frames")
local put=require("hero_dialog").put
local M={}
local zero={0,0,0,0}

-- 图案、文字一起缩放，独立热区始终保持原尺寸。
function M.face(p,x,y,w,h)
    return put(p,UI.Panel{pointerEvents="none"},x,y,w,h)
end

function M.press(opt,node,visual)
    if opt.bindPressFeedback then opt.bindPressFeedback(node,visual,1.05) end
    return node
end

-- 器灵、秘境及战斗共用同一对图集帧。底栏高度不同，热区保持在栏内。
function M.back(parent,opt,id,x,y,onClick)
    local node=put(parent,UI.Panel{id=id,onClick=onClick},x,y,84,78)
    local face=M.face(node,42,39,64,66)
    M.part(face,"cinnabar",32,33)
    M.part(face,"back",32,33)
    return M.press(opt,node,face)
end

-- 图集带 2px 扩边。源切线为纹理像素，目标保留 1080 / 720 的边角比例。
local function render(self,c,handle,iw,ih,l,edge,radius,tint,opacity)
    local f=self.riftFrame
    local x,y,w,h=f[1],f[2],f[3],f[4]
    local t,r,b,a=table.unpack(edge)
    local sx,sy={x,x+a,x+w-r,x+w},{y,y+t,y+h-b,y+h}
    local dx,dy={0,a*1.5,l.w-r*1.5,l.w},{0,t*1.5,l.h-b*1.5,l.h}
    nvgSave(c)
    nvgTranslate(c,l.x,l.y)
    nvgIntersectScissor(c,0,0,l.w,l.h)
    for j=1,3 do for i=1,3 do
        local sw,sh=sx[i+1]-sx[i],sy[j+1]-sy[j]
        local dw,dh=dx[i+1]-dx[i],dy[j+1]-dy[j]
        if sw>0 and sh>0 and dw>0 and dh>0 then
            local u,v=dw/sw,dh/sh
            local paint=nvgImagePattern(c,dx[i]-sx[i]*u,dy[j]-sy[j]*v,iw*u,ih*v,0,handle,opacity or 1)
            nvgBeginPath(c)
            nvgRect(c,dx[i]-.65,dy[j]-.65,dw+1.3,dh+1.3)
            nvgFillPaint(c,paint)
            nvgFill(c)
        end
    end end
    nvgRestore(c)
end

function M.part(parent,key,x,y,w,h)
    local f=assert(frames[key],key)
    local pad=f.pad or 0
    local node=UI.Panel{backgroundImage="image/ui_atlases/hero_rift.png",backgroundFit="sliced",
        backgroundSlice=f.border or zero,pointerEvents="none"}
    node.riftFrame=f
    node.RenderSlicedImage=render
    return put(parent,node,x,y,(w or f[3])+2*pad,(h or f[4])+2*pad)
end
function M.gate(p)
    for _,id in ipairs({"gate","upper","center","post","lower","sill","steps"}) do
        local f=frames[id]
        M.part(p,id,360,f.y+f[4]/2,720,f[4])
    end
end
function M.plate(p,id,x,y,w,h)
    if id=="gold" or id=="red" then M.part(p,"halo",x,y,w,h) end
    M.part(p,id,x,y,w,h)
    for _,dir in ipairs({-1,1}) do
        M.part(p,id=="red" and "pin_gold" or "pin_"..id,x+dir*(w/2-7),y)
    end
end
return M
