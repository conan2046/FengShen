-- 随召唤窗口创建和销毁。视觉只消费已经入账的回执，不访问随机流。
local ornament=require("hero_realm_skin").ornament
local M={}
-- 玉符用折肩、穿绳和双鱼尾与神通及装备图标区分。内底只用一块纯色。
local jade={
    [0]={0xc9b9a6,0x89725d,0xeadfce},
    {0xa8e2f1,0x397d99,0xdffaff},
    {0xd5baf3,0x8453a6,0xf5e6ff},
    {0xffdd86,0xb77327,0xfff5c0},
    {0xffb07b,0xb14d2e,0xffebbd}
}
local stone={12,27,27,12,39,12,50,5,61,12,73,12,88,27,88,70,79,82,50,95,21,82,12,70}
-- 在图标上方沿玉符原轮廓压暗，避免阵图连线透过符文。
function M.dimSeal(host,x,y,size)
    local side=size/1.5
    return ornament(host,x/1.5,y/1.5,side,side,function(path,_,c)
        nvgScale(c,side/100,side/100)
        nvgGlobalAlpha(c,0.38)
        path(stone,0x241813)
    end)
end
-- 神通列表的小玉符沿用详情的轮廓与品质色，小尺寸只保留深色外沿和内底。
function M.badge(host,x,y,size,q,id)
    local side=size/1.5
    local tone=jade[q]
    return ornament(host,x/1.5,y/1.5,side,side,function(path,_,c)
        nvgScale(c,side/100,side/100)
        path(stone,0x45332c,0x291b15,4)
        path({19,31,31,19,69,19,81,31,81,67,73,76,50,86,27,76,19,67},tone[1],tone[2],4)
    end,id)
end
function M.seal(host,x,y,size,q,selected)
    local side=size/1.5
    local tone=jade[q]
    local edge=0x532c1c
    return ornament(host,x/1.5,y/1.5,side,side,function(path,_,c)
        nvgScale(c,side/100,side/100)
        if selected then
            nvgSave(c)
            local t=time:GetElapsedTime()*3.8
            local pulse=(1+math.sin(t))*.5
            nvgTranslate(c,-6,-6);nvgScale(c,1.12,1.12)
            path(stone,0xffed84,0xad4c17,5)
            path(stone,nil,0xffbb28,3.6)
            nvgGlobalAlpha(c,.42+.58*pulse)
            path(stone,nil,0xffffcc,2.7)
            nvgRestore(c)
        end
        path(stone,tone[2],edge,3.1)
        path({14,28,28,14,40,14,50,8,60,14,72,14,86,28,86,64,76,76,50,87,24,76,14,64},tone[3])
        path({18,31,30,19,70,19,82,31,82,65,74,74,50,84,26,74,18,65},tone[1],tone[2],1.8)
        for sideIndex=0,1 do
            nvgSave(c)
            if sideIndex==1 then nvgTranslate(c,100,0);nvgScale(c,-1,1) end
            path({10,40,10,25,26,10,36,10,32,16,27,16,16,28,16,35},0xf6bd61,edge,2.3)
            path({13,28,27,13,32,13},nil,0xffedbc,2.1)
            path({10,60,17,66,25,75,37,80,30,84,19,79,10,69},0xf5bd63,edge,2.2)
            path({15,70,22,76,29,79},nil,0xffefbe,2)
            path({20,30,31,20,37,20,29,24},tone[3])
            nvgRestore(c)
        end
        path({37,12,44,6,50,4,56,6,63,12,56,17,44,17},0xffcd74,edge,2.3)
        path({44,11,50,6,56,11,50,16},selected and 0xd95026 or tone[2],edge,1.4)
        path({39,85,50,78,61,85,50,96},0xffd58b,edge,2)
        path({45,86,50,82,55,86,50,91},tone[2])
        if selected then
            for i=0,1 do
                nvgSave(c)
                local t=time:GetElapsedTime()*3.8+i*math.pi
                nvgTranslate(c,i==0 and 1 or 99,50+17*math.sin(t))
                local k=.9+.2*math.cos(t)
                nvgScale(c,k,k)
                path({0,-9,2,-2,8,0,2,2,0,9,-2,2,-8,0,-2,-2},0xfff7ab,0xe08517,1.4)
                nvgRestore(c)
            end
        end
    end)
end
function M.pointer(host,x,y)
    return ornament(host,x/1.5,y/1.5,32,21,function(path)
        path({1,3,16,8,31,3,16,19},0xe79530,0x98431a,1.7)
        path({9,7,16,9,23,7,16,13},0xffed90)
    end,"rune_pointer")
end
function M.upgrade(host,x,y)
    return ornament(host,x/1.5,y/1.5,24,26,function(path)
        path({12,1,23,13,17,13,17,24,7,24,7,13,1,13},0xffb631,0x963b14,1.8)
        path({6,11,12,4,18,11,12,8},0xfff3af)
    end,"rune_upgrade_mark")
end
local function ring(c,x,y,w,h,color,line)
    nvgBeginPath(c)
    nvgEllipse(c,x,y,w,h)
    nvgStrokeColor(c,color)
    nvgStrokeWidth(c,line)
    nvgStroke(c)
end
local function dais(path,_,c)
    local gold=nvgRGBA(255,225,152,255)
    local ink=nvgRGBA(105,61,40,255)
    for i=2,0,-1 do
        nvgBeginPath(c)
        nvgEllipse(c,271,362+i*11,195+i*11,52+i*5)
        nvgFillColor(c,i==0 and nvgRGBA(112,166,156,255) or nvgRGBA(175,106,57,255))
        nvgFill(c)
        nvgStrokeColor(c,ink)
        nvgStrokeWidth(c,3)
        nvgStroke(c)
    end
    ring(c,271,362,187,49,gold,4)
    ring(c,271,362,119,31,gold,2)
    for i=1,8 do
        local angle=i*math.pi/4
        local x,y=271+151*math.cos(angle),362+40*math.sin(angle)
        path({x-12,y,x,y-5,x+12,y,x,y+5},0xffdea2,0x8f552f,1.5)
    end
end
function M.altar(host)
    ornament(host,271,236,542,472,dais)
end
local function glow(c,x,y,r,red,green,blue,opacity)
    nvgBeginPath(c)
    nvgCircle(c,x,y,r)
    nvgFillPaint(c,nvgRadialGradient(c,x,y,1,r,nvgRGBA(red,green,blue,math.floor(opacity)),nvgRGBA(red,green,blue,0)))
    nvgFill(c)
end
function M.available(host,x,y)
    return ornament(host,x/1.5,y/1.5,134,134,function(_,_,c)
        glow(c,67,67,66,249,167,46,210)
    end)
end
function M.choose(host,x,y)
    return ornament(host,x/1.5,y/1.5,40,44,function(path)
        path({4,17,20,1,36,17,20,9},0xfbd798,0xe5b365,1.6)
        path({4,38,20,22,36,38,20,30},0xffc450,0xb46219,1.8)
    end)
end
function M.play(host,rows,finish)
    local elapsed,done=0,false
    local n=math.min(10,#rows)
    local function draw(path,rect,c)
        for i=1,n do
            local t=math.min(1,(elapsed-(i-1)*.028)/.84)
            if t>0 then
                local tx=n==1 and 271 or 58+(i-1)%5*106.65
                local ty=n==1 and 171 or 75+(i-1)//5*184
                local function point(f)
                    local k=math.max(0,math.min(1,f/.66))
                    return 271+(tx-271)*k+math.sin(k*math.pi)*(i%2==0 and 32 or -32),390+(ty-390)*k*k
                end
                if t<.76 then
                    for j=1,3 do
                        nvgBeginPath(c)
                        for z=0,13 do
                            local x,y=point(t-z*.015)
                            x=x+(j-2)*4
                            if z==0 then nvgMoveTo(c,x,y) else nvgLineTo(c,x,y) end
                        end
                        nvgStrokeWidth(c,5-j)
                        nvgStrokeColor(c,nvgRGBA(86,157,255,155))
                        nvgStroke(c)
                    end
                    local x,y=point(t)
                    glow(c,x,y,38,92,148,255,222)
                    path({x-12,y+8,x,y-12,x+12,y+8,x,y+2,x-12,y+8},0x94efff,0xe1faff,2)
                end
                if t>=.63 then
                    local u=(t-.63)/.37
                    local r=(n==1 and 94 or 52)*math.sin(u*math.pi*.82)
                    local q=rows[i].q
                    glow(c,tx,ty,r+10,q>=3 and 255 or 111,147,q>=3 and 59 or 255,233)
                    glow(c,tx,ty,r*.54+2,255,255,241,254)
                    ring(c,tx,ty,r*.82,r*.82,nvgRGBA(192,219,255,math.floor(220*(1-u))),2)
                    for j=1,8 do
                        local k=j*math.pi/4+i
                        local x,y=tx+u*r*1.3*math.cos(k),ty+u*r*1.3*math.sin(k)
                        path({x-2,y,x,y-5,x+2,y,x,y+5},0xfff5c5)
                    end
                end
            end
        end
    end
    local fx=ornament(host,271,236,542,472,draw,"rune_trail")
    function fx:Update(dt)
        if done then return end
        elapsed=elapsed+dt
        if elapsed>=.84+(n-1)*.028 then done=true;finish() end
    end
end
return M
