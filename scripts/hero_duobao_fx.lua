-- 多宝殿动效只读页面时钟。场景销毁时宿主连同绘制回调一起回收。
local ornament=require("hero_realm_skin").ornament
local M={}
local pi=math.pi
local function ring(c,x,y,w,h,color,line)
    nvgBeginPath(c)
    nvgEllipse(c,x,y,w,h)
    nvgStrokeWidth(c,line)
    nvgStrokeColor(c,color)
    nvgStroke(c)
end
local function star(path,x,y,r)
    path({x,y-r,x+r*.24,y-r*.24,x+r*.72,y,x+r*.24,y+r*.24,x,y+r,x-r*.24,y+r*.24,
        x-r*.72,y,x-r*.24,y-r*.24},0xe9a338,0xffefbf,1)
end
-- 前后景各播一次入场，随后玉环和星芒循环。主殿和修炼页共用同一个物件。
function M.relic(p,v,x,y,size,art)
    local side=size*1.44
    local mid=side/2
    ornament(p,x,y,side,side,function(_,_,c)
        local t=v.clock
        local a=math.min(1,t/.55)
        local radius=size*(.36+.18*a+.013*math.sin(t*2.5))
        ring(c,mid,mid,radius,radius,nvgRGBA(203,144,57,math.floor(40+120*(1-a))),2)
        ring(c,mid,mid,radius*.945,radius*.945,nvgRGBA(65,145,109,48),1.5)
        ring(c,mid,mid+size*.49,size*.32,size*.028,nvgRGBA(110,69,30,45),size*.035)
    end,"duobao_behind")
    local item=art()
    local render=item.Render
    function item:Render(c)
        local t=v.clock
        local k=math.max(0,1-t/.48)
        local l=self:GetAbsoluteLayout()
        local cx,cy=l.x+l.w/2,l.y+l.h/2
        local scale=1-.23*k*k+.07*math.sin(t*10)*k
        nvgSave(c)
        nvgTranslate(c,cx,cy+l.h*(.11*k*k-.018*math.sin(2.5*t)))
        nvgScale(c,scale,scale)
        nvgTranslate(c,-cx,-cy)
        render(self,c)
        nvgRestore(c)
    end
    ornament(p,x,y,side,side,function(path)
        local t=v.clock
        for i=1,6 do
            local a=i*pi/3+t*.24
            local r=size*(.54-.23*math.max(0,1-t/.55))
            local w=size*(.018+.013*math.sin(t*3+i*5))
            if w>2 then star(path,mid+r*math.cos(a),mid+.82*r*math.sin(a),w) end
        end
    end,"duobao_front")
end
function M.point(i)
    local a=pi*(.5+i/5)
    return 360+math.cos(a)*211,367+math.sin(a)*211
end
function M.dial(p,steps,labels)
    local line={360,578}
    for n=1,steps*8 do
        local x,y=M.point(n/8)
        line[#line+1]=x
        line[#line+1]=y
    end
    ornament(p,360,324,720,648,function(path)
        if steps>0 then path(line,nil,0x3c8d78,6) end
        for i,pos in ipairs(labels) do
            local x,y=M.point(i)
            path({x,y,pos[1],pos[2]},nil,0xad854f,1.6)
        end
    end)
end
-- 整阶沿旧盘每 60ms 点亮一格，第十格播放大节点，1.2s 后翻盘。
function M.burst(p,v,x,y,r,delay,duration,id)
    ornament(p,x,y,4*r,4*r,function(path,_,c)
        if not v.up then return end
        local k=(v.up-delay)/duration
        if k<0 or k>=1 then return end
        local a=r*(.6+k*.95)
        ring(c,2*r,2*r,a,a,nvgRGBA(230,145,40,math.floor((1-k)*252)),5*(1-k)+1)
        for i=1,8 do
            local b=pi*i/4+.5*k
            star(path,2*r+math.cos(b)*a,2*r+math.sin(b)*a,(1-k)*r*.35+1)
        end
    end,id)
end
function M.row(p,v,w,h)
    ornament(p,w/2,h/2,w,h,function(_,box)
        if not v.up then return end
        local t=v.up/1.1
        if t<1 then
            box(3,3,w-6,h-6,7,nil,0xe6a036,3*math.sin(pi*t))
            box(7+(w-46)*t,7,31,h-14,5,nil,0xfff4bb,3)
        end
    end,"duobao_row_fx")
end
function M.fly(p,v,x,y,tx,ty)
    ornament(p,x,(y+ty)/2,270,ty-y+70,function(path)
        if not v.up then return end
        for i=-1,1 do
            local t=(v.up-.05*math.abs(i))/.54
            if t>=0 and t<1 then
                star(path,135+(tx-x)*t+i*72*math.sin(math.pi*t),35+(ty-y)*t*t,11)
            end
        end
    end,"duobao_fly")
end
return M
