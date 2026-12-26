-- 修仙 fx_ui_JuLingZhen：原粒子贴图合并为灰度透明帧，按预制体的染色与角速度绘制。
local Sheet=require("urhox-libs/Sprite/SpriteSheet")
local Images=require("urhox-libs/UI/Core/ImageCache")
local ornament=require("hero_realm_skin").ornament
local colors={
    {0xff9600,0xffc75c,0xffa400,0xffd13b},
    {0x009003,0x51a80d,0x51be03,0x29c00a},
    {0x0091b0,0x1fc3d9,0x12c3cc,0x14b3c8},
    {0xff2f00,0xffa05c,0xff6400,0xff8842},
    {0x785c43,0xa48f6e,0x907b59,0x8c7752},
}

return function(root,points)
    local sheet=assert(Sheet.Load("image/ui_atlases/hero_juling.json"))
    local page,w,h=sheet:GetPageForFrame(1)
    local frames={}
    for _,name in ipairs({"core","halo","ring","mist","swirl","flame","flow","wave","yin","star",
        "df_ys_37","df_ys_38","df_ys_39","df_ys_40","df_ys_41"}) do
        frames[name]=sheet:GetFrameByKey(name).frame
    end
    local elapsed=0
    local vg,image
    local function layer(key,x,y,size,color,opacity,angle)
        local f=frames[key]
        local s=size/f.w
        local a=-size/2
        nvgSave(vg)
        nvgTranslate(vg,x,y)
        if angle then nvgRotate(vg,angle) end
        local paint=nvgImagePatternTinted(vg,a-f.x*s,a-f.y*s,w*s,h*s,0,image,
            nvgRGBA(color>>16,(color>>8)&255,color&255,math.floor(opacity*255)))
        nvgBeginPath(vg)
        nvgRect(vg,a,a,size,size)
        nvgFillPaint(vg,paint)
        nvgFill(vg)
        nvgRestore(vg)
    end
    local pressed
    local node=ornament(root,360,480,720,960,function(_,_,ctx)
        vg,image=ctx,Images.Get(page)
        if image<=0 then return end
        local x,y,t=360,478,elapsed
        layer("core",x,y,302,0x00266a,1)
        layer("core",x,y,238,0x00266a,.9)
        nvgGlobalCompositeOperation(vg,NVG_LIGHTER)
        layer("mist",x,y,288,0x00c4ff,.27,-t*.63)
        layer("swirl",x,y,280,0x50cbff,.19,-t*.2617994)
        layer("flame",x,y,211,0x61e6ff,.28,t*.94)
        layer("flow",x,y,185,0x85e3ff,.18,-t*.64)
        layer("yin",x,y,171,0x99e6ff,.91,t*.10471975)
        layer("wave",x,y,155,0x77c1ff,.44,-t*1.6580628)
        for i=0,7 do
            local u=(t/2+i/8)%1
            local dir,dist=i*2.4+u*1.3,65+40*u
            layer("star",x+math.cos(dir)*dist,y+math.sin(dir)*dist-u*72,22+i%3*9,0x8fe3ff,math.sin(u*math.pi))
        end
        for i,p in ipairs(points) do
            local cx,cy,c,k=p[1],p[2],colors[i],pressed==i and .92 or 1
            nvgGlobalCompositeOperation(vg,NVG_SOURCE_OVER)
            layer("halo",cx,cy,193*k,c[1],.9)
            layer(p[3],cx,cy,100*k,0xffffff,1)
            nvgGlobalCompositeOperation(vg,NVG_LIGHTER)
            layer("flame",cx,cy,145*k,c[2],.38,t*.95+i)
            layer("flow",cx,cy,121*k,c[3],.33,-t*.7853982+i)
            layer("ring",cx,cy-1,93*k,c[4],.44+.13*math.sin(t*3+i),-t*1.6580628)
        end
    end,"juling_fx")
    function node:Update(dt) elapsed=(elapsed+dt)%3600 end
    return function(index) pressed=index end
end
