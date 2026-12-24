-- 七档共用一套法阵。背景、莲座与旋转轮直接绘制，光环不能越过内景顶部。
local Skin=require("hero_realm_skin")
local W=require("hero_library_widgets")
local grades={
    [0]={0x34495a,0x78979f,0xdfe8e0,0xfff9e7},
    {0x163864,0x236ca3,0x60c6f4,0xd7fbff},
    {0x392966,0x7253aa,0xc699ff,0xf4e2ff},
    {0x623c24,0xbd7925,0xf9c348,0xfff4aa},
    {0x59262c,0xb54a23,0xff8639,0xffdb88},
    {0x45142c,0x98283a,0xfa4d48,0xffc59d},
    {0x36225d,0x775cbe,0x6ef5db,0xfff5b5}
}
local rainbow={0xfd7c70,0xffbd55,0xffe78c,0x69ddaf,0x70d6ff,0xb99aff,0xff96c4}
local function rgb(n,a) return nvgRGBA(n>>16,(n>>8)&255,n&255,a or 255) end
local tau=math.pi*2
return function(p,lv,animated,pulse)
    local night,mid,accent,pale=table.unpack(grades[lv])
    local r=146+lv*4
    local t=0
    local function hue(i,c) return lv==6 and rainbow[i%7+1] or c end
    Skin.ornament(p,360,425,600,420,function(path,box,g)
        box(0,0,600,420,5,night,nil,nil,mid)
        for _,side in ipairs({-1,1}) do
            nvgSave(g);nvgTranslate(g,300,0);nvgScale(g,side,1)
            path({70,420,176,198,207,219,252,135,300,223,300,420},night)
            path({143,420,225,231,255,275,300,200,300,420},mid)
            nvgRestore(g)
        end
        for i=1,35 do
            local x=(i*157+64)%568+16
            if math.abs(x-300)>165 then
                local y=(i*61)%274+19
                local d=2+math.sin(i+t*2)
                path({x,y-2*d,x+d,y,x,y+2*d,x-d,y},hue(i,pale))
            end
        end
    end)
    for _,s in ipairs({-1,1}) do
        W.cloud(p,360+219*s,421,158,80,s==1):SetStyle{opacity=.58}
        W.cloud(p,360+199*s,493,196,91,s==1):SetStyle{opacity=.75}
    end
    local ring=Skin.ornament(p,360,425,600,420,function(path,box,g)
        nvgIntersectScissor(g,0,0,600,420)
        nvgTranslate(g,300,191)
        local function paint(fill,edge,width,alpha)
            if fill then nvgFillColor(g,rgb(fill));nvgFill(g) end
            if edge then nvgStrokeColor(g,rgb(edge,alpha));nvgStrokeWidth(g,width or 2);nvgStroke(g) end
        end
        local function circle(rad,fill,edge,width,alpha)
            nvgBeginPath(g);nvgCircle(g,0,0,rad);paint(fill,edge,width,alpha)
        end
        local function petal(d,len,w,c,stroke)
            nvgBeginPath(g);nvgMoveTo(g,-w,-d)
            nvgQuadTo(g,-w*1.25,-d-len*.52,0,-d-len)
            nvgQuadTo(g,w*1.25,-d-len*.52,w,-d)
            nvgClosePath(g);paint(c,stroke)
        end
        if lv>=3 then
            nvgSave(g);nvgRotate(g,t*.037)
            for i=1,32 do
                nvgRotate(g,tau/32)
                local len=r+(i%2==1 and 30 or lv>=5 and 77 or 49)
                path({-5,-r,0,-len,5,-r},hue(i,pale))
            end
            nvgRestore(g)
        end
        if lv>=2 then
            local count=lv<4 and 16 or 24
            nvgSave(g);nvgRotate(g,-t*.048)
            for i=1,count do
                nvgRotate(g,tau/count)
                petal(r-13,(lv>=4 and 57 or 40)+i%2*10,r*3/count,hue(i,accent),pale)
                if lv>=4 then petal(r-12,36,11,mid,pale) end
            end
            nvgRestore(g)
        end
        circle(r,mid,pale,3);circle(r-7,nil,accent)
        if lv>=1 then
            nvgSave(g);nvgRotate(g,t*.087)
            for i=1,24 do
                nvgRotate(g,tau/24)
                if i%3==0 then path({0,8-r,6,18-r,0,28-r,-6,18-r},hue(i,pale))
                else box(-8,17-r,16,3,1,hue(i,pale)) end
            end
            nvgRestore(g)
        end
        circle(r-(lv==0 and 15 or 29),accent,pale)
        if pulse and t<.68 then
            local u=t/.68
            circle(r-22+u*122,nil,pale,7-5*u,math.floor(255*(1-u)))
        end
        nvgSave(g);nvgTranslate(g,0,171);nvgScale(g,1,.245)
        circle(197,mid,0x603625,10);circle(188,accent,pale,8);nvgRestore(g)
        for _,s in ipairs({-1,1}) do
            nvgSave(g);nvgScale(g,s,1)
            if lv>=5 then
                for j=0,2 do
                    nvgSave(g);nvgTranslate(g,r+33+21*j,72+j*25+4*math.sin(t*2+j))
                    nvgBeginPath(g);nvgMoveTo(g,-45,102);nvgBezierTo(g,-12,70,-53,29,12,-25)
                    nvgBezierTo(g,-5,7,9,16,17,28);nvgQuadTo(g,23,14,32,12)
                    nvgQuadTo(g,27,81,-45,102);paint(hue(j*2+s,pale));nvgRestore(g)
                end
            end
            for j=0,2+lv//2 do
                nvgSave(g);nvgTranslate(g,132+j*9,175);nvgRotate(g,.3+j*.235)
                petal(0,67+lv*4,18,hue(j+s,j%2==1 and pale or accent),mid)
                nvgRestore(g)
            end
            nvgRestore(g)
        end
    end)
    if lv>=3 then W.art(p,"fx_ring",360,406,r*1.58):SetStyle{opacity=.65} end
    local statue=W.image(p,"immortal",360,410,374)
    for _,s in ipairs({-1,1}) do W.cloud(p,360+196*s,585,207,98,s==1) end
    if animated then
        function ring:Update(dt)
            t=t+dt
            if pulse then
                local u=math.min(1,t/.68)
                statue:SetStyle{scale=1+math.sin(u*math.pi)*.04}
                if u==1 then pulse=false end
            end
        end
    end
end
