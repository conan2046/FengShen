-- 玉虚宫表现层。由既有 gameui_update 推进 LuaTween，业务层传入已结算的数据。
local Tween=require('LuaTween')
local M={}
local tau=2*math.pi
local sin,cos=math.sin,math.cos
local function unit(x) return math.max(0,math.min(1,x)) end
local function rise(x,length) return unit(x/length) end
local function pulse(t,period) return (1-cos(t*tau/period))*.5 end
local function span(t,length) return t>=0 and t<length and sin(math.pi*t/length) or 0 end
local ends={visit=250,skip=35,next=48,select=20,read=112,finish=136,combine=210,plus=210,team=60,bonus=120,level=115,store=85,idle=0}
local seats={{360,246},{167,492},{553,492},{174,814},{546,814}}
local function duration(k)
    if k=='book_d2' then return 450,420 end
    if k=='book_d3' then return 270,240 end
    if k:match('^book_[cd]') then return 390,360 end
    return 48,240
end
M.bookDuration=duration
local Fx={};Fx.__index=Fx
function M.new()
    return setmetatable({handles={}},Fx)
end
function Fx:close()
    for _,v in ipairs(self.handles) do v:Kill(false) end
    self.handles={};self.mode=nil;self.list=nil;self.index=nil
end
function Fx:play(mode,opt)
    self:close()
    local o=opt or {}
    self.mode,self.opt,self.last=mode,o,assert(ends[mode],'unknown Yuxu effect')
    self.clock={frame=0}; self.forced=false
    local function track(obj,to,d,e,delay)
        local h=Tween.To(obj,to,d/60,e)
        if delay and delay>0 then h=Tween.Sequence(obj):AppendInterval(delay/60):Append(h) end
        table.insert(self.handles,h)
        return h
    end
    -- 长周期时钟供法阵、书页、莲台各自取相位。结果窗等待确认时仍运行。
    track(self.clock,{frame=86400*60},86400*60,'linear'):SetLoops(-1,'restart')
    self.bookAt=mode=='visit' and 160 or (mode=='combine' or mode=='plus') and 30 or 0
    self.pose={scale=.18,dy=56,turn=-.36}
    track(self.pose,{scale=1,dy=0,turn=0},mode=='select' and 15 or 26,'outBack',self.bookAt)
    self.merge={dx=141,y=640}
    if mode=='combine' or mode=='plus' then
        track(self.merge,{dx=0,y=440},44,'inOutCubic')
    end
    self.fly={k=0}
    if mode=='read' then track(self.fly,{k=1},12,'inQuad',24) end
    if mode=='team' and not o.fromEmpty then self.last=0 end
    if mode=='bonus' and o.alreadyActive then self.last=0 end
    return self
end
function Fx:frame() return math.floor(self.clock.frame+.00001) end
function Fx:ready() return self.mode~=nil and self:frame()>=self.last end
function Fx:confirm(goRead)
    if self.mode=='finish' and not self:ready() then
        self.forced=true
        self.clock.frame=196
        for _,v in ipairs(self.handles) do v:Kill(false) end
        return 'skip'
    end
    if not self:ready() then return 'wait' end
    local o=self.opt
    if goRead and self.list then self:close();return 'read',o end
    if self.list and self.index<#self.list then
        self.index=self.index+1
        local list,i=self.list,self.index
        self:play('next',list[i]);self.list,self.index=list,i
        return 'next',list[i]
    end
    self:close()
    return 'close',o
end
function Fx:visit(list,skip)
    assert(list[1],'empty visit')
    self:play(skip and 'skip' or 'visit',list[1])
    self.list,self.index=list,1
    return self
end
-- emit(key, centerX, centerY, maxWidth, maxHeight, opacity, radians, text, RGB)
function Fx:draw(emit,layer)
    if not self.mode then return end
    local t,o,m=self:frame(),self.opt,self.mode
    local function put(k,x,y,w,h,a,r,s,color)
        if a and a<=0 or w<=0 then return end
        emit(k,x,y,w,h or w,unit(a or 1),r or 0,s or '',color or 0xffedba)
    end
    local function pic(k,x,y,size,a,r) put('fx_'..k,x,y,size,size,a,r) end
    local function panel(x,y,w,h,color,a,r) put('@panel',x,y,w,h,a,r or 12,'',color) end
    local function label(s,x,y,n,a,color) if s and s~='' then put('@text',x,y,n,n,a,0,s,color) end end
    local function shade(a) panel(360,640,720,1280,0x0a1922,a,0) end
    local function title(s,y,a)
        panel(360,y,350,66,0x5f361b,a,31)
        panel(360,y,344,60,0xffdb88,a,30)
        panel(360,y,338,54,0x1c534b,a,28)
        pic('star',222,y,27,a);pic('star',498,y,27,a)
        label(s,360,y,33,a)
    end
    local function spark(x,y,r,age,len,n)
        local k=age/len
        if k<0 or k>=1 then return end
        for i=1,n do
            local angle=i*tau/n+.52*k
            local rad=r*(.34+.76*(2*k-k*k))*(.85+i%3*.07)
            pic(i%3==0 and 'petal' or 'star',x+cos(angle)*rad,y+sin(angle)*rad+42*k*k,
                (22+7*(i%3))*sin(k*math.pi),1-k*k,angle+k*3)
        end
    end
    local function gleam(x,y,r,age,period)
        local a=age*tau/period
        for i=0,2 do
            local z=a+i*tau/3
            pic('star',x+r*cos(z),y+.86*r*sin(z),15+10*pulse(age+i*29,60),.95,z*.3)
        end
    end
    local function book(k,x,y,w,h,age,appear)
        if age<0 then return end
        local start,loop=duration(k)
        local p=appear and self.pose or nil
        local a=appear and rise(age+1,8) or 1
        local phase=age
        if appear then phase=age<start and age/start*loop or age-start end
        local sc=p and p.scale or 1
        y=y+(p and p.dy or 0)-6*pulse(phase,loop)
        put(k,x,y,w*sc,h*sc,a,(p and p.turn or 0)+.026*sin(phase*tau/loop))
        if k:match('^book_d') or o.high then gleam(x,y,w*.54,age,w<100 and 120 or 480) end
    end
    local function wave(x,y,r,age,len)
        if age<0 or age>=len then return end
        local a=span(age,len)
        pic('rays',x,y,r*(.6+.4*a),a*.85,age*.015)
        spark(x,y,r*.46,age,len,11)
    end
    local function hint()
        if self:ready() then label('点击返回',360,1100,24,.85+.15*pulse(t,90)) end
    end
    if m=='visit' or m=='skip' or m=='next' then
        local age=t-self.bookAt
        local k=m=='visit' and rise(t,75) or 1
        local fade=rise(age+18,36)
        shade(.82*k)
        local y=385+139*k*k
        local a=t<210 and t/210 or 1+(t-210)/258
        if m~='visit' then a=1+t/258 end
        if m=='visit' then
            pic('rays',360,379,230+90*rise(t,56),span(t,56),-t*.014)
            pic('star',360,379,44+14*pulse(t-56,120),rise(t,20)*(1-fade))
            for i=1,5 do
                local z=i*tau/5+t*.046
                local d=(1-rise(t-55,105))*(275-60*rise(t,100))
                pic('comet',360+d*cos(z),y+d*.76*sin(z),90,rise(t-20,45)*(1-fade),z+2.18)
            end
            pic('fire',360,y,55+76*rise(t,136),rise(t,30)*(1-fade),t*.028)
        end
        pic('ring',360,y,350*(.34+.66*k),k*(.74+.22*pulse(t,120)),a*tau)
        pic('rays',360,y,297+20*pulse(t,86),.7*fade,-a*tau)
        for i=-1,1,2 do
            pic(i==-1 and 'cloud' or 'mist',360+i*(171+18*pulse(t,128)),y+112,166,.88*k)
        end
        pic('lotus',360,y+125,180,fade)
        if age>=0 then
            spark(360,524,282,age,70,18)
            book(o.book,360,524,135,133,age,true)
            title('祈愿得卷',340,rise(age+1,14))
            panel(360,860,344,61,0x153a39,fade)
            label(o.name,360,860,29,fade)
            if self:ready() then
                panel(242,980,199,64,0xf3b74c,1,22);label('确定',242,980,27,1,0x4a2c14)
                panel(478,980,199,64,0x287769,1,22);label('前往研读',478,980,27)
            end
        end
    elseif m=='read' or m=='select' or m=='idle' then
        if m=='select' then
            wave(o.slotX or 100,698,126,t,20)
            book(o.book,360,940,135,133,t,true)
        elseif m=='read' then
            wave(360,940,188,t,40)
            local k=self.fly.k
            for i,v in ipairs(o.gains or {}) do
                local y=844+i*48
                if v>0 then
                    pic('comet',360-203*k,940+(y-940)*k-66*sin(math.pi*k),71,span(t-23,16),-2.55)
                    pic('star',157,y,28,span(t-35,32))
                    pic('star',124,y,36,span(t-66,40))
                    label('+'..v,254,y-16*rise(t-66,40),20,span(t-66,40),0x9f3c14)
                end
            end
            label('+1',406,1026-51*rise(t,60),34,span(t,60),0xb76014)
        else
            if o.book then book(o.book,360,940,135,133,t,false) end
            pic('star',360,379,30+24*pulse(t,120),.4+.55*pulse(t,120))
            if o.high then gleam(o.slotX or 100,698,47,t,120) end
        end
    elseif m=='combine' or m=='plus' or m=='finish' then
        local reading=m=='finish'
        local age=t-self.bookAt
        local y=reading and 355 or 440
        local nameY=reading and 536 or 597
        local high=m=='plus' or (reading and o.high)
        local badge=reading and 110 or 190
        local visible=rise(age,20)
        shade(.86*rise(t,15))
        pic('ring',360,y,330,.83*visible,t*tau/360)
        if not reading and t<44 then
            local v=self.merge
            for i=-1,1,2 do
                local x=v.dx*i+360
                local alpha=1-rise(t-28,16)
                pic('mist',x,v.y+65,153,alpha)
                put(i==-1 and o.left or o.right,x,v.y,135,133,alpha,i*t*.02)
            end
        end
        if age>=0 then
            wave(360,y,320,age,58)
            if high then wave(360,y,306,t-badge,56) end
            book(o.book,360,y,reading and 135 or 154,reading and 133 or 136,age,not self.forced)
            title(reading and '研读圆满' or '拼合成功',y-188,visible)
            panel(360,nameY,292,49,0x1a4541,visible)
            label(o.name,360,nameY,30,visible)
            if high and t>=badge then
                label(reading and '上品' or '特殊秘卷',360,nameY+44,23,rise(t-badge+1,9),0xffb649)
            end
            local base=reading and 682 or 745
            local alpha=rise(age-20,20)
            panel(360,base+52,438,206,0xffeecf,alpha,20)
            local roll=math.floor(math.max(0,t-self.last)/1.2+.00001)
            for i,row in ipairs(o.rows or {}) do
                local y0=base+52*(i-1)
                label(row[1],250,y0,23,alpha,0x553820)
                local value=reading and row[3] or row[2]+math.floor((row[3]-row[2])*unit(roll/25))
                label('+'..value..(row[4] or ''),466,y0,25,alpha,0x156452)
            end
            if reading and o.stat then
                local v=o.bonus and o.before+(o.after-o.before)*unit(roll/50) or o.after
                panel(360,895,438,60,0x194841,alpha)
                label(o.stat..'  +'..string.format('%.2f%%',v),360,895,24,alpha)
                if o.bonus then
                    for _,x in ipairs({181,539}) do wave(x,895,80,t-136,56) end
                end
            end
            hint()
        end
    elseif m=='team' or m=='bonus' then
        local boosted=m=='bonus'
        local activeAge=o.alreadyActive and t+120 or t
        if boosted then
            local x,y=table.unpack(seats[o.seat])
            if activeAge<120 then wave(x,y-30,248,activeAge,120) end
            pic('ring',x,y-13,166,rise(activeAge,40)*(.7+.2*pulse(activeAge,120)),activeAge*tau/120)
            pic('lotus',x,y+23,172,rise(activeAge,32))
        end
        for i=1,5 do
            local k=o.slots[i]
            local x,y=table.unpack(seats[i])
            local entering=m=='team' and o.fromEmpty and i==o.seat
            if layer~="front" and i<=3 and (k or o.unlocked and o.unlocked[i]) then
                pic('ring',x,y-17,158,.34+.45*pulse(t,118),t*tau/118)
            end
            if layer~="back" then
                if entering then wave(x,y-30,217,t,60) end
                if k then book(k,x,y-(i==1 and 22 or 32),i==1 and 154 or 124,i==1 and 136 or 112,t,entering) end
            end
        end
        if boosted then
            local x,y=table.unpack(seats[o.seat])
            local n=math.min(40,math.floor(activeAge/.6+.00001))
            local v=math.floor((o.before+(o.after-o.before)*n/40)/100)
            panel(x,y+65,184,32,0x154a40,1,9)
            label('额外加成 +'..v..'%',x,y+64,19,1,n==40 and 0xff85ed or 0xffcc39)
        end
    elseif m=='level' or m=='store' then
        local y=m=='level' and 632 or 654
        local a=rise(t,16)
        shade(.83*a)
        title(m=='level' and '研读等级提升' or '宫殿等级提升',y-225,a)
        pic('ring',360,y,350,a*.86,t*tau/240)
        wave(360,y,313,t,self.last)
        pic('lotus',360,y+57,165,a)
        put(m=='level' and 'book_c1' or 'palace',360,y-24,m=='level' and 154 or 59,m=='level' and 136 or 55,a)
        panel(360,y+172,357,58,0x174e47,a)
        label(o.name,360,y+172,28,rise(t-18,20))
        hint()
    end
end
return M
