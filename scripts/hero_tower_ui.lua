-- 主城 · 玲珑塔。显示的篇章与可挑战楼层分开，所有修改走资源事务。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local T=require("hero_tower")
local C=T.cfg
local S=require("hero_skill")
local D=require("hero_dialog")
local Skin=require("hero_rift_skin")
local Realm=require("hero_realm_skin")
local Blue=require("hero_scroll_skin")
local Combat=require("hero_rift_combat_ui")
local Reward=require("hero_reward_ui")
local M={}
local c,draw,start,openSlots,prizes,talents
local put=D.put
local green={38,108,73,255}
local rules={
    shield={"连击破盾","每次命中削去一层护盾，破盾后伤害提高","回天剑舞可连续命中，普通飞剑也能破盾"},
    charge={"蓄力重击","震地诀可打断蓄力，也可以用护盾抵挡","重击或打断后，抓住破绽全力进攻"},
    heal={"生生不息","创伤可阻止回血，也可以集中爆发抢攻","断脉斩和截脉式都能施加创伤"},
    expose={"攻后破绽","守将重击后易伤，适合用番天印爆发","震地诀打断也能让守将露出破绽"},
    storm={"破盾迎击","先用连击破盾，再用震地诀打断重击","也可用玄罡罩抵挡，趁破绽反攻"},
    mirror={"护盾回春","先连击破盾，再用创伤压制回血","可搭配回天剑舞和断脉斩，或直接爆发"}
}
local function text(p,s,x,y,w,n,col,stroke)
    return D.word(p,s,x,y,w,n*1.6,n*1.25,col or D.ink,stroke)
end
local function light(p,s,x,y,w,n,col)
    return text(p,s,x,y,w,n,col or D.white,"#342126")
end
local function bind(p,id,x,y,w,h,fn,face)
    local owner,root,mask=c,c.root,c.mask
    local b=put(p,UI.Panel{id="tower_"..id,onClick=function()
        if c==owner and c.root==root and c.mask==mask and not c.busy and not c.fighting
            and not Reward.isOpen(c.opt.root) then fn() end
    end},x,y,w,h)
    return Skin.press(c.opt,b,face)
end
local function plate(p,id,title,x,y,w,h,style,fn)
    local face=Skin.face(p,x,y,w,h)
    if id:match("^chapter") then
        Blue.tab(face,w/2,h/2,title,style=="red",style=="locked",w,h)
    else
        local caption=text(face,title,w/2,h/2,w-16,h*.4)
        Blue.paint(face,style=="normal",style=="locked",caption)
    end
    if fn then bind(p,id,x,y,w,h+8,fn,face) end
end
local function dot(p,x,y)
    put(p,UI.Panel{backgroundImage=GD.cfg.assets.ui_red_dot,backgroundFit="contain",pointerEvents="none"},x,y,23,23)
end
local function dismiss()
    if c and c.mask then c.mask:Destroy();c.mask=nil end
end
local function modal(title,h)
    dismiss()
    c.mask=put(c.root,UI.Panel{id="tower_mask",backgroundColor={10,9,15,165},onClick=dismiss},
        c.width/2,c.height/2,c.width,c.height)
    local p=Blue.floatingCard(c.mask,c.width/2,c.centerY,646,h,nil,title,"tower_cancel",dismiss,c.opt.bindPressFeedback)
    return p
end
function M.active() return c~=nil end
function M.close()
    if not c then return end
    local old=c
    c=nil
    old.root:Destroy()
    if old.opt.onClose then old.opt.onClose() end
    old.game.RefreshHeroHome()
end
local function fail(reason)
    draw()
    c.opt.notify((tostring(reason):gsub("^.-:%d+: ","")),"warning")
end
local function commit(req,reopen)
    c.busy=true
    local ok,receipt=require("hero_gear_battle").change(req)
    if not ok or receipt.duplicate then fail(ok and "请求已处理" or receipt);return end
    if req.op=="fight" then c.selected=nil end
    draw()
    c.game.RefreshTasks()
    c.game.RefreshHeroHome()
    if reopen then reopen() end
    if receipt.grants then
        local heading=req.op=="claim" and "登塔奖励" or ("第 "..c.v.p.cleared.." 层首通 · 塔印 +1")
        Reward.enqueue(c.opt.root,true,receipt,false,heading)
    end
end
local function help()
    local p,h=require("hero_help_ui").show(c.opt,646,function(height)return modal("玲珑塔说明",height)end,{
        {"登塔挑战","独自登塔，三篇共 "..#C.floors.." 层。每层限时 "..C.seconds.." 秒。",
            "沿用当前装备、符文和灵宠，可单独调整神通。","挑战不消耗封神石，战败或退出可再次挑战。",
            "可回看其他篇章，挑战进度始终以最高层为准。"},
        {"塔印与奖励","每层首通自动获得物品和一枚塔印。","塔印只在塔内生效，免费重置可全额返还。",
            "每篇通关后，在「登塔礼」领取篇章奖励。"}
    },{floating=true,footer=110})
    plate(p,"ok","知道了",323,h-60,174,60,"red",dismiss)
end
prizes=function()
    local p=modal("登塔礼",585)
    local v=c.v
    text(p,"个人最高通关  "..v.p.cleared.." / "..#C.floors.." 层",323,77,480,26)
    for i,ch in ipairs(C.chapters) do
        local y=179+(i-1)*143
        Blue.art(p,"js_bg_02",323,y,574,127)
        text(p,ch.name.."篇",130,y-20,144,25)
        text(p,"通关第 "..ch.last.." 层",130,y+20,150,20)
        for j,row in ipairs(T.rows(ch.bonus)) do D.reward(c.opt.root,p,row,174+90*j,y,76) end
        local got=v.p.claimed[tostring(i)]
        if got or v.p.cleared<ch.last then
            text(p,got and "已领取" or "未达成",505,y,142,25,got and green or D.ink)
        else
            plate(p,"claim"..i,"领取",505,y,144,58,"red",function()
                local req=T.request(v,"claim")
                req.chapter=i
                commit(req,prizes)
            end)
        end
    end
end
talents=function()
    local p=modal("塔印",605)
    local v=c.v
    text(p,"可用塔印  "..v.free.." / "..v.p.cleared.."   ·   仅在玲珑塔生效",323,82,500,24)
    local function source()
        require("hero_item_access_ui").show({name="塔印",amount=v.free,quality=3,
            description="每层首次通关可得一枚。重置塔印可返还已分配的点数。",
            drawIcon=function(parent,x,y,size)
                put(parent,UI.Panel{backgroundImage="atlas:hero_town:tower_unlocked",
                    backgroundFit="contain",pointerEvents="none"},x,y,size,size)
            end,routes={{name="玲珑塔",action="挑战下一层",run=dismiss}}},1)
    end
    bind(p,"point_source",323,82,500,46,source)
    for i,t in ipairs(C.talents) do
        local y=171+(i-1)*110
        local n=v.p.points[tostring(i)] or 0
        Blue.art(p,"js_bg_02",323,y,570,97)
        text(p,t.name.."  "..n.."/"..t.cap,139,y,163,25)
        local attr=({[4]="攻击",[5]="防御",[6]="生命"})[t.attr]
        text(p,attr.." +"..(n*t.gainBP/100).."%",310,y,174,24,green)
        local active=n<t.cap and v.free>0
        plate(p,"up"..i,n==t.cap and "已满级" or string.format("+%g%%",t.gainBP/100),498,y,148,58,
            active and "red" or "locked",active and function()
                local req=T.request(v,"upgrade")
                req.index,req.level=i,n
                commit(req,talents)
            end or n<t.cap and source or nil)
    end
    text(p,"每次提升消耗 1 枚塔印，重置后全部返还",323,478,540,22)
    local used=v.free<v.p.cleared
    plate(p,"reset","免费重置",323,542,205,62,used and "normal" or "locked",used and function()
        commit(T.request(v,"reset"),talents)
    end)
end
openSlots=function(draft)
    local p=modal("出战神通",858)
    local v=c.v
    if not draft then
        draft={}
        for k,id in pairs(v.slots) do draft[k]=id end
    end
    local rule=rules[v.f.rule]
    text(p,rule[1].." · "..rule[2],323,79,540,23,green)
    text(p,rule[3],323,115,544,21)
    for i,group in ipairs(S.cfg.groups) do
        local y=191+(i-1)*119
        local key=tostring(i)
        Blue.art(p,"js_bg_02",323,y,600,111)
        text(p,group.name,91,y,85,23)
        local j=0
        for _,s in ipairs(S.cfg.active) do
            if s.slot==i then
                local x=203+153*j
                j=j+1
                local on=draft[key]==s.id
                local open=s.level<=c.st.actor.level
                Skin.glyph(p,40+group.quality,x,y-14,72)
                Skin.glyph(p,s.icon,x,y-14,57,not open and {105,105,105,255} or nil)
                -- 与神通页共用图集第 45 帧，角标不拦截技能点击。
                if on then Skin.glyph(p,45,x+31,y-45,28) end
                text(p,s.name..(open and "" or " "..s.level.."级"),x,y+38,148,19,on and green or D.ink)
                bind(p,"skill"..s.id,x,y,140,110,function()
                    if not open then c.opt.notify("玩家达到 "..s.level.." 级解锁");return end
                    if on and i~=1 then draft[key]=nil else draft[key]=s.id end
                    openSlots(draft)
                end)
            end
        end
    end
    text(p,"点选神通再保存，关闭取消。跟随主线会清除塔内方案。",323,743,552,20)
    plate(p,"follow","跟随主线",210,799,189,60,"normal",function()commit(T.request(v,"follow")) end)
    plate(p,"save","保存方案",437,799,189,60,"red",function()
        local req=T.request(v,"slots")
        req.slots=draft
        commit(req)
    end)
end

local function defeat(r)
    draw()
    local p=modal(r.reason=="超时" and "挑战超时" or "挑战失败",390)
    local f=c.v.f
    local result=r.shields>0 and ("剩余护盾 "..r.shields.." 层")
        or r.heals+r.prevented>0 and ("守将回血 "..r.heals.." 次，阻止 "..r.prevented.." 次")
        or r.heavy+r.interrupts>0 and ("守将重击 "..r.heavy.." 次，打断 "..r.interrupts.." 次")
        or "已击破 "..r.broken.." 层护盾"
    text(p,"第 "..f.id.." 层 · "..f.name,323,83,480,27)
    text(p,result,323,139,540,24)
    text(p,rules[f.rule][2],323,191,540,23,green)
    text(p,rules[f.rule][3],323,229,540,22)
    plate(p,"adjust","调整神通",211,313,188,64,"normal",function()openSlots()end)
    plate(p,"retry","再战",435,313,188,64,"red",function()dismiss();start()end)
end
start=function()
    local owner,v=c,c.v
    if not v.playable then c.selected=nil;draw();return end
    local f=v.f
    Combat.runWaves(c,T.request(v,"fight"),{
        prefix="tower",title="玲珑塔 · 第 "..f.id.." 层",label=v.ch.name.."篇",
        guard=f.name,objective=f.name,actor={skills={active=v.slots}},
        modal=modal,dismiss=dismiss,abandon=draw,fail=fail,commit=commit,defeat=defeat,
        valid=function()return c==owner and c.v==v end,
        fight=function(play)return T.fight(owner.st,GD.main.pets,play)end,
    })
end

draw=function()
    if c.root then c.root:Destroy() end
    c.mask,c.fighting,c.busy=nil,false,false
    c.st=require("hero_resource_save").read(GD.main)
    c.v=T.view(c.st,c.selected)
    local v,w,h=c.v,c.width,c.height
    local f=v.f
    local root=put(c.opt.root,UI.Panel{id="tower_page",zIndex=580,coversScreen=true,onClick=function()end,
        backgroundColor={31,101,109,255},overflow="hidden"},w/2,h/2,w,h)
    c.root=root
    local p=put(root,UI.Panel{pointerEvents="box-none"},w/2,h/2,720,h)
    local artW=math.max(w,h*9/16)
    put(p,UI.Panel{backgroundImage=T.art,backgroundFit="fill",pointerEvents="none"},360,h/2,artW,artW*16/9)
    local safe=Combat.safeTop(c)
    local y=math.max(57,safe+36)
    Realm.titlePlate(p,"玲珑塔",360,y)
    local info=Skin.face(p,654,y,54,56)
    D.symbol(info,"help",27,28,48)
    bind(p,"help",654,y,75,75,help,info)
    for i,ch in ipairs(C.chapters) do
        local x=360+(i-2)*213
        local style=i==v.ch.id and "red" or i>v.current and "locked" or "normal"
        plate(p,"chapter"..i,ch.name.."篇",x,y+79,193,65,style,function()
            c.selected=i
            draw()
        end)
    end
    local last=v.ch.last
    local preview=f.id<=v.p.cleared and "已首通" or v.playable and "首通奖励" or "奖励预览"
    Blue.art(p,"jb_bg_01",121,y+217,184,145)
    text(p,preview,121,y+177,168,22,"#244D79")
    for j,row in ipairs(T.rows(f.drops)) do
        D.reward(c.opt.root,p,row,83+76*(j-1),y+236,66,nil,"tower_reward"..j)
    end
    Blue.art(p,"jb_bg_01",599,y+194,184,99)
    text(p,"个人最高",599,y+174,164,21,"#244D79")
    text(p,v.p.cleared.." 层",599,y+212,160,25,"#99501D")
    local bottom=h-c.bottom
    local feet=math.min(bottom-335,h*.72)
    local function model(tier,spine,x,size)
        local m=c.game.CreateCombatPreview(tier,1,1,1,spine)
        put(p,m,x,feet-size/2,size,size)
    end
    model("player",nil,159,206)
    model("boss",f.spine,553,253)
    light(p,"金吒",159,feet+13,227,23)
    light(p,f.name,553,feet+13,244,23)
    local base=bottom-273
    Blue.art(p,"qc_bg_02",360,base+(h-base)/2,720,h-base)
    Blue.art(p,"js_bg_02",360,bottom-46,692,78)
    local rule=rules[f.rule]
    text(p,"第 "..f.id.." 层  ·  "..rule[1],360,base+37,532,28,"#244D79")
    local tip=v.playable and rule[2] or v.p.cleared>=last and "本篇已通关，可在登塔礼查看篇章奖励"
        or "通关第 "..(v.first-1).." 层后开放本篇"
    text(p,tip,360,base+78,647,22,"#324D69")
    local title=v.done and "登塔完成" or v.playable and "挑战第 "..f.id.." 层" or "返回当前层"
    plate(p,"start",title,360,base+146,281,78,v.done and "locked" or "red",not v.done and start)
    plate(p,"points","塔印 "..v.free,117,base+147,152,60,"normal",talents)
    plate(p,"prizes","登塔礼",603,base+147,152,60,"normal",prizes)
    if T.pending(c.st) then dot(p,666,base+121) end
    local rowY=bottom-46
    require("hero_fullscreen").back(p,c.opt,"tower_back",M.close,rowY)
    text(p,"出战神通",162,rowY,108,21,"#244D79")
    for i=1,5 do
        local x=251+64*(i-1)
        local s=S.byId[v.slots[tostring(i)]]
        Skin.glyph(p,40+S.cfg.groups[i].quality,x,rowY,56)
        if s then Skin.glyph(p,s.icon,x,rowY,45)
        else light(p,"空",x,rowY,50,19) end
    end
    text(p,v.p.slots and "调整神通 >" or "跟随主线 >",621,rowY,150,21,"#96521C")
    bind(p,"slots",400,rowY,592,75,function()openSlots()end)
    local elapsed=0
    function root:Update(dt)
        elapsed=elapsed+dt
        if elapsed>=1 and c and c.root==root and not c.fighting and not c.mask then
            elapsed=0
            if safe~=Combat.safeTop(c) then draw() end
        end
    end
end
function M.open(opt,game)
    if c then return end
    if not T.unlocked(GD.main.heroResources) then opt.notify(T.hint());return end
    Skin.prefetch()
    local w,h=opt.sw/1.5,opt.sh/1.5
    local bottom=(opt.bottomInset or 0)/1.5
    c={game=game,opt=opt,width=w,height=h,bottom=bottom,centerY=(h-bottom+(opt.topInset or 0)/1.5)/2}
    draw()
end
return M
