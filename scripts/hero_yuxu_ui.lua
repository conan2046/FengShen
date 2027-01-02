local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Y=require("hero_yuxu")
local W=require("hero_yuxu_widgets")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local FX=require("hero_yuxu_fx_view")
local B=require("hero_gear_battle")
local Save=require("hero_resource_save")
local Collection=require("hero_yuxu_collection")
local pages={require("hero_yuxu_read"),Collection.combine,Collection.team}
local M={}
local current
local function cleanup(v)
    for _,key in ipairs({"fx","feedback","overlay"}) do
        if v[key] then v[key]:close();v[key]=nil end
    end
end
function M.active()return current~=nil end
function M.guideAction()
    local v=current
    if not v or v.tab~=1 then return end
    if v.overlay then
        if v.overlay.list and v.overlay:ready() then return "yx_goto" end
        return
    end
    local s=v.data.grid[v.slot]
    if s and s.book and s.book.read<s.book.need and s.energy>=Y.rule.cost then return "yx_read" end
    if v.data.empty>0 then return v.data.candles>0 and "yx_visit" or "yx_source" end
end
function M.close()
    local v=current
    if not v then return end
    current=nil
    cleanup(v)
    v.layer:Destroy()
end
local function timers(v)
    local t=B.now()//1000
    local data=Y.view(v.st,t)
    for i,label in pairs(v.timers) do
        local row=data.grid[i]
        local msg=row.energy==0 and string.format("%02d:%02d",row.wait//60,row.wait%60) or row.energy.."/"..data.exp.localMaxEnergy
        if msg~=label.props.text then label:SetText(msg) end
    end
    v.data=data
end
local function initialSlot(grid)
    local slot,best=1,-1
    for i,s in ipairs(grid) do
        if s.open and s.book then
            if s.book.read>=s.book.need then return i end
            if s.energy>best then slot,best=i,s.energy end
        end
    end
    return slot
end
local function draw(v,mode,seat)
    cleanup(v)
    v.layer:ClearChildren()
    v.mask,v.timers,v.select,v.enter,v.step=nil,{},mode=="select",seat,nil
    local h=(v.h-v.bottom-v.top)/1.5
    v.height,v.extra,v.body=h,h-1280,nil
    local p=D.put(v.layer,UI.Panel{id="yx_page",pointerEvents="box-none"},v.w/3,v.top/1.5+h/2,720,h)
    v.page=p
    v.st=Save.read(GD.main)
    v.data=Y.view(v.st,B.now()//1000)
    v.slot=v.slot or initialSlot(v.data.grid)
    v.unclaimed=false
    for _,b in pairs(v.data.p.books) do if (b.reward or 0)>0 then v.unclaimed=true;break end end
    F.title(p,"yuxu")
    W.text(p,({"古籍研读","古籍拼合","古籍供奉"})[v.tab],360,49,278,24,W.gold)
    D.symbol(p,"help",657,34,42)
    W.text(p,"说明",657,71,80,16)
    W.tap(p,"help",657,44,96,86,function()
        W.help(v,"玉虚宫",{
            {"祈愿与研读","长明烛可在藏宝阁兑换，每次祈愿消耗 1 根。","每格精力独立恢复，每 5 分钟恢复 1 点。",
                "每 5 次和最后一次研读增长基础属性。","完成研读后入库，基础属性常驻生效。",
                "累计研读本数提升宫殿等级与研读等级。"},
            {"拼合与供奉","单机版由封神书友提供另一卷。","拼合获得额外基础属性，可领取封神石。",
                "残卷和秘卷均可供奉，取下后高级词条失效。"}
        })
    end)
    D.rect(p,360,89,720,2,"#91B8DE")
    -- 同层控件依赖插入顺序。避免单个 zIndex 触发同级的不稳定排序。
    local host=UI.Panel{pointerEvents="none"}
    v.fx=FX.attach(host,"yx_fx",v.tab==3 and "front" or nil)
    v.feedback=FX.attach(host,"yx_feedback")
    pages[v.tab](v)
    D.put(v.body or p,host,360,math.max(640,h/2),720,math.max(1280,h))
    W.bottom(v)
    timers(v)
    if v.auto then
        W.tap(p,"stop",360,h/2,720,h,function()v.auto=false;v.draw()end)
    end
end
local function play(v,mode,o,seq)
    v.fx:close();v.feedback:close()
    local mask=W.tap(v.page,"result",360,v.height/2,720,v.height,function()end)
    local fx=FX.attach(mask,"yx_result_fx")
    fx.height=v.height
    v.overlay=fx
    local function confirm(goRead)
        if v.overlay~=fx then return end
        local action,entry=fx:confirm(goRead)
        if action=="close" or action=="read" then
            if entry and entry.slot then v.slot=entry.slot end
            v.draw(action=="read" and "select" or nil)
            if seq and #seq>0 then
                local nextClip=table.remove(seq,1)
                play(v,nextClip[1],nextClip[2],seq)
            end
        end
    end
    if mode=="visit" then
        fx:visit(o.draws,o.skip)
        W.tap(mask,"sure",242,980+v.extra/2,199,64,function()confirm(false)end)
        W.tap(mask,"goto",478,980+v.extra/2,199,64,function()confirm(true)end)
    else
        fx:play(mode,o)
        mask.props.onClick=function()confirm(false)end
    end
end
function M.open(opt,game,back)
    if not Y.unlocked(GD.main.heroResources) then opt.notify("玉虚宫尚未开放");return end
    M.close()
    local layer=UI.Panel{id="yuxu",position="absolute",left=0,top=0,zIndex=170,backgroundColor="#DDEEFF",onClick=function()end}
    opt.root:AddChild(layer)
    F.mount(layer,"js_bg_01")
    local v={opt=opt,game=game,layer=layer,tab=1,completed=false,elapsed=0}
    current=v
    v.alive=function()return current==v end
    v.warn=function(msg)opt.notify(msg,"warning")end
    v.draw=function(mode,seat)draw(v,mode,seat)end
    require("hero_item_access_ui").bindShopReturn(layer,function() draw(v,v.select and "select" or nil) end)
    v.play=function(mode,o,seq)play(v,mode,o,seq)end
    v.switch=function(i)v.tab=i;v.auto=false;draw(v)end
    v.back=function()
        if not v.alive() or v.busy then return end
        M.close()
        back(v.changed)
    end
    v.source=function(id)
        local extra
        if id==Y.rule.potionItem then
            extra={{name="玉虚宫",action="每日免费领取",video=true,page="palace"}}
        end
        require("hero_item_access_ui").open(opt,id,function(route)
            if route.page=="palace" then v.warn("点研读页右下角的免费领取");return end
            v.back()
            opt.go(route)
        end,extra)
    end
    v.commit=function(req,after)
        if v.busy or not v.alive() or v.overlay then return end
        v.busy=true
        req.action="yuxu"
        local ok,r=B.change(req)
        v.busy=false
        if not ok or r.duplicate then
            v.auto=false
            draw(v)
            v.warn(ok and "操作已处理" or (tostring(r):gsub("^.-:%d+: ","")))
            return
        end
        if req.op=="finish" or req.op=="combine" or req.op=="seat" then v.changed=true end
        draw(v)
        if after then after(r) end
        if r.grants then require("hero_reward_ui").enqueue(opt.root,true,r,false,req.op=="reward" and "拼合奖励" or "领取成功") end
    end
    local watch=require("gameui_layout").watchViewport(function(w,h,area)
        v.w,v.h,v.top,v.bottom=w,h,math.max(area.sysTopInset,area.menuBottomInset),area.bottomInset
        layer:SetStyle{width=w,height=h}
        draw(v)
    end)
    watch(true)
    function layer:Update(dt)
        if current~=v then return end
        watch()
        if v.overlay or v.busy or v.mask then return end
        if v.auto then
            v.delay=(v.delay or 0)-dt
            if v.delay<=0 then v.step() end
        elseif v.tab==1 then
            v.elapsed=v.elapsed+dt
            if v.elapsed>=1 then v.elapsed=0;timers(v) end
        end
    end
end
return M
