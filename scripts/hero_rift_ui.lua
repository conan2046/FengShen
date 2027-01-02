-- 视图统一用 720 坐标，领取、扣费、周结转由角色事务校验。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local B=require("hero_gear_battle")
local R=require("hero_resources")
local Save=require("hero_resource_save")
local Q=require("hero_rift")
local Marks=require("hero_rift_marks")
local D=require("hero_dialog")
local Skin=require("hero_rift_skin")
local FX=require("hero_rift_fx")
local View=require("hero_reward_view")
local Reward=require("hero_reward_ui")
local Access=require("hero_item_access_ui")
local cfg,rule=Q.cfg,Q.rule
local put,rect,part=D.put,D.rect,Skin.part
local white,gold,dark,ink=D.white,{255,211,131,255},{13,28,48,255},D.ink
local rust,green,grey={144,59,26,255},{38,122,75,255},{150,165,183,255}
local M={}
local current,draw,main,vault,hunt,exchange,ranking,markBag
local function text(p,s,x,y,w,n,color,plain,align)
    return D.word(p,tostring(s),x,y,w,n*1.55,n*1.26,color or white,not plain and "#211725" or nil,align)
end
local function action(...)
    return Skin.press(current.opt,D.button(...))
end
local function tap(p,id,x,y,w,h,fn,visual)
    local owner,root=current,current.root
    local button=put(p,UI.Panel{id="rift_"..id,onClick=function(node)
        if current==owner and current.root==root and (not current.busy or id=="back" and current.fighting) then fn(node) end
    end},x,y,w,h)
    return Skin.press(owner.opt,button,visual)
end
local function scroll(p,x,y,w,h,content,wide)
    local sc=put(p,UI.ScrollView{scrollY=not wide,scrollX=wide or false,showScrollbar=false},x,y,w,h)
    current.opt.setupScroll(sc)
    local node=UI.Panel{width=(wide and content or w)*1.5,height=(wide and h or content)*1.5,
        flexShrink=0,pointerEvents="box-none"}
    sc:AddChild(node)
    return node,sc
end
local glyph=Skin.glyph
local function icon(p,id,x,y,size,frameSize)
    return put(p,Reward.itemIcon(View.describe(id),size*1.5,frameSize),x,y,size,size)
end
local function badge(p,frame,x,y,size)
    return put(p,require("hero_icon")("rewards",frame,size*1.5),x,y,size,size)
end
local function item(p,id,x,y,size,count)
    local node=D.reward(current.opt.root,p,{itemId=id,count=count or 1},x,y,size)
    return node
end
local function medal(p,x,y,blue,size)
    size=size or 64
    part(p,blue and "jade" or "cinnabar",x,y,size,size*66/64)
end
local function roundButton(p,x,y,size,blue,label,n)
    local face=Skin.face(p,x,y,size,size)
    local mid=size/2
    if label=="?" or label=="i" then
        D.symbol(face,label=="?" and "help" or "info",mid,mid,size)
    elseif label=="+" or label=="-" then
        D.symbol(face,label=="+" and "plus" or "minus",mid,mid,size)
    else
        medal(face,mid,mid,blue,size)
        text(face,label,mid,mid,size,n)
    end
    return face
end
local function banner(p,s,y)
    Skin.plate(p,"gold",360,y,308,58)
    text(p,s,360,y,274,25)
end
local function notify(s,kind) current.opt.notify(s,kind) end
local function button(p,id,s,x,y,w,h,on,fn)
    local face=Skin.face(p,x,y,w,h)
    local label=text(face,s,w/2,h/2-2,w-26,h>70 and 29 or 22,white,true)
    require("hero_scroll_skin").paint(face,false,not on,label)
    tap(p,id,x,y,w,h,fn,face)
    return label
end
local function dismiss()
    if current and current.mask then current.mask:Destroy();current.mask=nil end
end
local function shade(close)
    dismiss()
    local w,h=current.width,current.height
    local mask=put(current.root,UI.Panel{backgroundColor={9,8,16,180},onClick=close},w/2,h/2,w,h)
    current.mask=mask
    return mask
end
local function modal(title,height,onClose,width,offsetY)
    local close=onClose or dismiss
    local mask=shade(close)
    local w,h=current.width,current.height
    local panel=D.card(mask,w/2,h/2+(offsetY or 0),width or 646,height,current.opt)
    require("hero_realm_skin").heading(panel,title,"rift_close",close,current.opt.bindPressFeedback)
    return panel,mask
end
local function list(title,rows,onClose)
    local h=math.min(970,130+#rows*67)
    local p=modal(title,h,onClose)
    local grid=scroll(p,323,h/2+26,572,h-105,#rows*67)
    for i,r in ipairs(rows) do
        local y=33+(i-1)*67
        if i>1 then rect(grid,286,y-33,530,1,{165,104,48,100}) end
        local label=text(grid,r[1],286,y,540,20,r[3] or ink,true)
        if r[2] then tap(grid,"option"..i,286,y,564,66,function()dismiss();r[2]()end,label) end
    end
end
function M.active() return current~=nil end
function M.close()
    if not current then return end
    local c=current
    current=nil
    c.root:Destroy()
    if c.opt.onClose then c.opt.onClose() end
    c.game.RefreshTasks()
    c.game.RefreshHeroHome()
end
local function back()
    local owner,root=current,current.root
    -- 二级页可能只占屏幕中央。热区跟随根节点底边，避免超出绝对定位父节点。
    local footer=put(root,UI.Panel{pointerEvents="box-none"},owner.width/2,owner.height-owner.bottom-46,720,78)
    require("hero_fullscreen").back(footer,owner.opt,"rift_back",function()
        if current~=owner or owner.root~=root or owner.busy then return end
        if current.page=="main" or (owner.opt.sourceBack and owner.opt.sourcePage==current.page) then M.close() else draw("main") end
    end,39)
end
local function instructions(title,sections,actions,onClose)
    local p,h=require("hero_help_ui").show(current.opt,646,function(height)return modal(title,height,onClose)end,
        sections,{floating=true,footer=actions and 110,maxHeight=actions and 938})
    if actions then actions(p,h-60) end
end
local function heading(p,name,scene,help,actions)
    if scene then part(p,scene,360,259) end
    rect(p,360,39,720,78,{10,25,47,205},nil,0)
    require("hero_realm_skin").titlePlate(p,name,360,39)
    tap(p,"help",44,39,72,72,function()instructions(name.."说明",help,actions)end,roundButton(p,44,39,43,false,"?",24))
end
local Auto=require("hero_rift_auto")
local runAuto
local function commit(req,onSaved)
    local c=current
    if c.busy then return end
    c.busy=true
    req.action="rift"
    req.normal=c.page=="main" and c.v.normal
    local ok,receipt=B.change(req)
    c.busy=false
    if req.play then
        c.fighting,c.hud=nil,nil
        if not ok or receipt.failed or receipt.duplicate then draw("main") end
    end
    local markChange=Marks.isOp(req.op)
    if markChange then
        if ok and not receipt.duplicate then
            if onSaved then onSaved(receipt) end
            if Marks.changesStats(req.op) and c.opt.onMarksChanged then c.opt.onMarksChanged() end
        end
        draw(c.page)
        if c.page=="main" then markBag(c) end
    end
    if not ok then notify(tostring(receipt):gsub("^.-:%d+: ",""));return end
    if receipt.duplicate then return end
    c.game.RefreshTasks()
    c.game.RefreshHeroHome()
    if receipt.season==1 then GD.UploadRank("rift") end
    if receipt.failed then
        local function finish()
            if c.v.guide then M.close() else dismiss() end
        end
        local r=receipt.report
        local panel=modal(r.reason=="超时" and "挑战超时" or "挑战失败",266,finish)
        text(panel,"第 "..#r.rooms.." 房   ·   击败 "..r.kills.."   ·   复活 "..r.revived.." 次",323,125,555,23,ink,true)
        text(panel,"未消耗钥匙、免费次数和赐福，本局掉落未入账",323,191,570,20,rust,true)
        return
    end
    if req.op=="challenge" then c.selected=nil;c.gifts=nil end
    if req.op=="exchange" then c.loot=nil;c.key=nil end
    if req.op=="claim" then c.choice,c.second=nil,nil end
    if req.op=="riftShop" and onSaved then
        -- 只刷新商店，保留底下的普通秘境选层和滚动位置。
        c.st=Save.read(GD.main)
        onSaved()
    elseif not markChange then
        if receipt.season==0 and c.v.guide and not req.autoPlan then M.close() else draw(c.page,req.op) end
    end
    if receipt.sand then notify("置换砂 +"..receipt.sand.."　融合石 +"..receipt.stones,"success") end
    if receipt.vaultSlot then notify("已解锁本周第"..receipt.vaultSlot.."项宝阁任务","success") end
    if receipt.hunted then c.opt.notify("狩猎成功 · "..cfg.hunts[receipt.hunted].name,"success") end
    if req.op=="challenge" then
        local nextRun
        if req.autoPlan and current==c and Auto.advance(req) then
            local nextReq,reason=Auto.prepare(c.st,c.v,req.autoPlan,B.now())
            if nextReq then
                local root=c.root
                nextRun=function()
                    if current==c and c.root==root and not c.busy and not c.mask then runAuto(c,req.autoPlan) end
                end
            else
                notify(reason)
            end
        end
        Reward.enqueueRiftVictory(c.opt.root,receipt,c.opt.setupScroll,nextRun,req.autoPlan~=nil)
    elseif receipt.grants and req.op=="exchange" then
        c.busy=true
        local wait=put(c.root,UI.Panel{pointerEvents="none"},0,0,1,1)
        local elapsed=0
        function wait:Update(dt)
            elapsed=elapsed+dt
            if elapsed<.72 then return end
            self.Update=nil
            c.busy=false
            Reward.enqueue(c.opt.root,true,receipt)
        end
    elseif receipt.grants then
        if req.op=="ticket" and onSaved then onSaved(receipt) end
        Reward.enqueue(c.opt.root,true,receipt)
    end
end
local function abandon(c)
    local ok,msg=B.change{action="rift",op="abandon"}
    if not ok then notify(tostring(msg));return end
    c.busy,c.fighting=false,nil
    draw("main")
end
local function challenge(c,req)
    local journal=require("hero_rift_journey").new(GD,req)
    c.fighting=true
    local function leave()
        local ok,msg=pcall(journal.save,journal)
        if not ok then notify(tostring(msg));return end
        M.close()
    end
    local hud=require("hero_rift_combat_ui").new(c,req,{modal=modal,dismiss=dismiss,scroll=scroll,
        glyph=glyph,leave=leave,abandon=function() abandon(c) end})
    c.hud=hud
    local function show(kind,v)
        if req.autoPlan and (kind=="dead" or kind=="altar" or kind=="chest") then return 1 end
        return coroutine.yield(kind,v)
    end
    req.play=function(kind,v) return journal:play(kind,v,show) end
    local waiting=0
    local thread=coroutine.create(function() commit(req) end)
    c.busy=true
    local budget=0
    function hud.root:Update(dt)
        if current~=c or c.hud~=hud or not c.fighting then self.Update=nil;return end
        if req.autoPlan and Auto.remaining(c.v.r,B.now())==0 then
            hud.stopAuto()
            notify("自动挑战已到期，已切换手动操作")
        end
        if req.autoPlan and not c.mask and not hud.entering and hud.prompt=="door" and hud.answer==nil then
            waiting=waiting+dt
            if waiting>=2 then hud.respond(Auto.door(hud.view,req.autoPlan.road)) end
        else waiting=0 end
        if c.mask or hud.prompt and hud.answer==nil then hud.setSpeed();return end
        budget=math.min(.2,budget+dt*hud:playbackSpeed())
        if hud.view and hud.answer==nil and budget<1/30 then hud.setSpeed();return end
        local ok,kind,v
        repeat
            budget=math.max(0,budget-1/30)
            local reply=hud.answer
            hud.answer,hud.prompt=nil,nil
            c.busy=false
            ok,kind,v=coroutine.resume(thread,reply)
            if not ok or coroutine.status(thread)=="dead" then
                self.Update=nil
                if not ok and current==c then
                    c.busy,c.fighting,c.hud=false,nil,nil
                    draw("main")
                    notify(tostring(kind))
                end
                return
            end
            c.busy=true
        until kind~="frame" or budget<1/30
        if kind~="frame" and kind~="loading" then hud.prompt=kind end
        hud:refresh(kind,v)
    end
end
runAuto=function(c,plan)
    local req,msg=Auto.prepare(c.st,c.v,plan,B.now())
    if not req then notify(msg);return end
    challenge(c,req)
end
local function resume(c,a)
    local p=modal("未完成的挑战",340,M.close)
    D.word(p,cfg.floors[a.floor].name.." · 已战斗 "..(a.frame//30).." 秒",323,141,567,57,30,ink)
    action(p,"rift_abandon","放弃本局",213,243,true,function() abandon(c) end)
    action(p,"rift_resume","继续挑战",433,243,false,function()
        dismiss()
        challenge(c,{op="challenge",floor=a.floor,count=a.count,gift=a.gift,gifts=a.gifts})
    end)
end
local function guarded(feature,fn)
    return function()
        if current.v.seasonHint then
            local _,hint,page=Q.seasonOpen(current.st,B.day(),feature)
            if hint then Access.guide(hint,page);return end
        end
        fn()
    end
end
local function enterSeason(c)
    if current~=c or c.busy then return end
    c.normal,c.selected,c.gifts,c.count,c.floorOffset=false,nil,nil,1,nil
    draw("main")
end
local function side(p,id,title,x,y,fn,blue,video)
    local face=Skin.face(p,x,y+14,120,108)
    if id=="rank" then require("hero_entry_icons").rank(face,60,40,62)
    elseif id=="shop" then D.icon(face,248,60,40,58)
    elseif video then Skin.video(face,60,40,60)
    else medal(face,60,40,blue,62) end
    text(face,title,60,83,115,19)
    tap(p,id,x,y+12,102,93,fn,face)
    return face
end
local function shop(c,offset)
    local F=require("hero_forge")
    if c.v.r.normal<F.rule.floor then
        local p=modal("秘境商店",276)
        D.word(p,"通关器灵秘境普通模式第"..F.rule.floor.."层后开放商店",323,115,580,48,25,ink)
        D.link(p,"rift_shop_go","前往普通模式第"..(c.v.r.normal+1).."层",323,193,405,68,26,function()
            if current~=c or c.busy then return end
            c.selected,c.floorOffset,c.gifts=nil,nil,nil
            draw("main")
        end)
        return
    end
    -- 确认页沿用打开时的周次与报价，跨周返回列表时重新读取。
    local week=Q.view(c.st,B.day(),true).r.current
    local p=modal("秘境商店",940,c.opt.sourceBack and c.opt.sourcePage=="riftShop" and M.close or nil)
    local balance=R.balance(c.st,F.rule.token)
    D.wallet(p,F.rule.token,323,106,balance,"rift_shop_balance")
    local pitch=120
    local grid,sc=scroll(p,323,500,584,6*pitch,#F.offers*pitch)
    sc.id="rift_shop_list"
    local function backToList()
        local _,y=sc:GetScroll()
        return function() if current==c then shop(c,y) end end
    end
    D.button(p,"rift_shop_source","来源",536,104,true,function()
        instructions("太古精华",{{false,"器灵秘境普通模式第"..F.rule.floor.."层起，击败守关首领可获得。","投入多把钥匙时，每把单独结算。"}},nil,backToList())
    end,true)
    for i,id in ipairs(F.offers) do
        local v=F.cfg.shop[id]
        local left=F.remaining(week,id)
        local sold=left==0
        local y=(i-.5)*pitch
        if i>1 then rect(grid,292,y-pitch/2,556,1.5,"#A4C4DC") end
        local gift,random=v.reward==F.rule.box,v.randomSpirit==1
        local name=v.before>v.price and "特惠随机器灵" or View.describe(v.reward).name
        local title=(gift or random) and name or name.." ×"..v.count
        icon(grid,v.reward,63,y,80)
        local function show()
            local reopen=backToList()
            local confirm,mask=modal(title,404,reopen)
            icon(confirm,v.reward,323,123,82)
            local detail=gift and "自选 1 件 50 级器灵，款式可选，词条随机"
                or random and "从 83 件普通太古器灵中随机获得 1 件 · 50 级"
                or "当前持有 "..R.balance(c.st,v.reward).."    本次获得 "..v.count
            D.word(confirm,detail,323,205,590,44,23,ink)
            D.word(confirm,gift and "兑换后前往洞府仓库开匣" or random and "兑换后直接放入器灵背包"
                or "本周剩余  "..left.." / "..v.limit,323,245,570,39,22,rust)
            D.word(confirm,"太古精华  "..balance.." / "..v.price,323,285,568,38,25,balance>=v.price and green or rust)
            action(confirm,"rift_buy",sold and "售罄" or "兑换",323,345,sold,function()
                if current~=c or c.mask~=mask then return end
                if sold then notify("本周已售罄");return end
                if balance<v.price then return Access.show(F.rule.token,v.price) end
                commit({op="riftShop",offer=id,week=week.index,price=v.price},reopen)
            end)
        end
        tap(grid,"offer_"..id,63,y,90,90,show)
        D.word(grid,title,242,y-32,238,40,26,ink,nil,"left")
        D.word(grid,left and "本周剩余  "..left.." / "..v.limit or "不限次数",242,y+3,238,37,22,sold and rust or green,nil,"left")
        D.word(grid,v.before>v.price and "原价 "..v.before or gift and "仓库开匣" or random and "直接入包"
            or "持有 "..R.balance(c.st,v.reward),242,y+35,238,33,20,rust,nil,"left")
        D.icon(grid,F.rule.token,408,y-28,36)
        D.word(grid,v.price,491,y-28,128,38,25,ink)
        action(grid,"rift_offer_buy_"..id,sold and "售罄" or "兑换",470,y+25,sold,function()
            if sold then notify("本周已售罄") else show() end
        end,true)
    end
    if offset and offset>0 then sc:SetScrollDirect(0,offset) end
    D.word(p,"上下滑动查看商品　·　每周一刷新限购次数",323,887,560,40,22,ink)
end
local function floorTip(f)
    if f.tip:find("满属性词条",1,true) then
        local bp=require("hero_special").perfectRule(f)
        if bp then return string.format("仙品至元祖1星出满值词条 %g%%",bp/100) end
    end
    return f.tip
end
local function overview(v)
    local rows={}
    local last
    for i=1,(v.normal and 240 or 800) do
        local f=cfg.floors[v.base+i]
        local label=floorTip(f)
        if not last or f.preview>0 or f.powerLevel~=last.powerLevel or label~=floorTip(last) then
            last=f
            rows[#rows+1]=f
        end
    end
    local p=modal("掉落总览",970)
    rect(p,323,97,576,48,{113,66,35,255})
    text(p,"秘境层数",108,97,139,20,gold,true)
    text(p,"掉落详情",394,97,385,20,gold,true)
    local grid=scroll(p,323,525,576,792,#rows*72)
    for i,f in ipairs(rows) do
        local y=i*72-38
        local done=f.level<=v.cleared
        rect(grid,288,y,575,65,{245,226,192,255},{219,185,139,255},5)
        rect(grid,74,y,145,62,done and {204,224,197,255} or {232,201,153,255})
        local title=text(grid,f.name,74,y,137,20,done and green or rust,true)
        local label=floorTip(f):gsub("^本层开始掉落","掉落")
        local split=utf8.len(label)>17 and utf8.offset(label,math.ceil(utf8.len(label)/2)+1) or nil
        D.word(grid,f.powerLevel.."级",194,y,80,40,23,rust)
        D.word(grid,split and label:sub(1,split-1) or label,401,split and y-13 or y,330,29,23,ink,nil,"left")
        if split then D.word(grid,label:sub(split),401,y+13,330,29,23,ink,nil,"left") end
        if f.preview>0 then
            tap(grid,"preview"..i,288,y,572,65,function(node)Access.detail(current.opt.root,f.preview,node)end,title)
        end
    end
end
local function inventory(c)
    local rows={}
    for _,p in ipairs(c.st.powers and c.st.powers.list or {}) do
        if cfg.spirits[p.id] then
            local desc=View.describe(p.id)
            rows[#rows+1]={desc.name.."   "..p.level.."级   ·   评分 "..require("hero_spirit").score(c.st,p),function()
                Access.detail(c.opt.root,p.id,nil,function()if current==c then inventory(c) end end,p.uid)
            end}
        end
    end
    if #rows==0 then rows[1]={"尚未获得秘境器灵"} end
    list("秘境器灵",rows)
end
markBag=function(c,content)
    if Q.seasonOpen(c.st,B.day()) then require("hero_config_pack").prefetch("abyss") end
    if c.page~="marks" then
        c.markFrom=c.page
        draw("marks")
        return
    end
    c.markUI=c.markUI or {page=c.opt.markPage}
    Access.bindShopReturn(content,function()draw("marks")end)
    local root=c.root
    local function valid() return current==c and c.root==root and not c.busy end
    require("hero_marks_ui").open(c,content,{
        valid=valid,scroll=scroll,tap=tap,notify=notify,
        season=function()
            if valid() then enterSeason(c) end
        end,
        refresh=function() if valid() then draw("marks") end end,
        commit=function(req,done) if valid() then commit(req,done) end end,
        abyss=function()
            require("page_loading").config(c.opt.root,"归墟深渊","abyss",function()
                if not valid() then return end
                c.abyssFrom="marks"
                draw("abyss")
            end)
        end,
        back=function()
            if not valid() then return end
            if c.markFrom then draw(c.markFrom) else M.close() end
        end,
    })
end
local spiritSource="挑战器灵秘境和归墟深渊可获得器灵、铭印。"
local spiritGain="仅已装配的秘境器灵和铭印计入秘境灵韵。"
local spiritUpgrade="升级已装配的铭印可增加秘境灵韵点数。"
local function spiritSummary(v)
    local nextRank=cfg.energy[v.rank+1]
    local progress=nextRank and ("距下一级还差 "..(nextRank.required-v.energy).." 点") or "已满级"
    return "秘境灵韵 "..v.rank.." 级  ·  "..v.energy.." 点  ·  "..progress
end
local function abyss(c,content)
    local mode=require("hero_abyss")
    local root=c.root
    local function valid() return current==c and c.root==root end
    local function leave()
        if not valid() or c.fighting or c.busy or c.mask then return end
        local from=c.abyssFrom
        if not from then M.close();return end
        c.abyssFrom=nil
        draw(from)
        if from=="main" then markBag(c) end
    end
    local function backToScene()
        if not valid() then return end
        c.fighting,c.busy=false,false
        draw("abyss")
    end
    local function fail(message)
        backToScene()
        c.opt.notify(tostring(message):gsub("^.-:%d+: ",""),"warning")
    end
    local function start(id,mask)
        if not valid() or c.mask~=mask or c.fighting or c.busy then return end
        local st=Save.read(GD.main)
        local ok,req=pcall(mode.request,st,id,B.day())
        if not ok then c.opt.notify((tostring(req):gsub("^.-:%d+: ","")));return end
        c.st=st
        local row=mode.cfg.floors[id]
        dismiss()
        require("hero_rift_combat_ui").runWaves(c,req,{
            prefix="abyss",label="归墟",title=mode.cfg.chapters[row.chapter].name.." · 第 "..row.id.." 层",
            objective="限时击败归墟首领",
            modal=modal,dismiss=dismiss,valid=valid,abandon=backToScene,fail=fail,
            fight=function(play)return mode.fight(st,req,play,GD.main.pets)end,
            commit=function(result)
                c.busy=true
                local saved,receipt=B.change(result)
                if not saved then fail(receipt);return end
                backToScene()
                if receipt.duplicate then return end
                c.game.RefreshTasks()
                c.game.RefreshHeroHome()
                if receipt.repeatAbyss then c.opt.notify("归墟重战胜利，太虚阵挑战次数 +1","success");return end
                Reward.enqueueRiftVictory(c.opt.root,receipt,c.opt.setupScroll)
            end,
        })
    end
    local function help()
        if c.greed then
            local r=require("hero_depths").rule
            return instructions("贪婪深渊说明",{
                {"挑战消耗","每天可挑战 "..r.daily.." 次，每次消耗 "..r.cost.." 枚贪念密钥。",
                 "器灵秘境蚀梦模式第80层起可获得贪念密钥。"},
                {"击破宝箱","限时 "..r.seconds.." 秒，按击破的血条数量发奖。战败或超时也计次并扣除密钥，主动退出不结算。",
                 "300 份残片可到仓库合成自选箱。第 49 天可开启残片包和自选箱。",
                 "自选有 20% 概率升华。星辉器灵第四条词条自带 2 星，重置仍保留。"}},function(panel,y)
                button(panel,"greed_key_go","前往器灵秘境·蚀梦",323,y,340,67,true,function()
                    dismiss()
                    enterSeason(c)
                end)
            end)
        end
        local row=mode.current(c.st)
        local target=row and cfg.energy[row.rank]
        local challenge={"挑战与结算"}
        if target then
            challenge[#challenge+1]="第 "..row.id.." 层推荐 "..row.rank.." 级，对应 "..target.required.." 点秘境灵韵。"
        end
        challenge[#challenge+1]="秘境灵韵低于推荐等级也可挑战。"
        challenge[#challenge+1]="施放神通消耗灵韵，不会扣除秘境灵韵。"
        challenge[#challenge+1]="胜利后扣除密钥，战败、超时或退出不扣。"
        local rules=require("hero_depths").rule
        instructions("归墟深渊说明",{{"秘境灵韵",spiritSummary(c.v),spiritSource,spiritGain,spiritUpgrade},challenge,
            {"无尽挑战","每周归墟胜利 "..rules.unlock.." 次开启，重战也计入。本周最多挑战 "..rules.weekly.." 次。",
            "逐波击败首领。战败或超时按实际通过波次结算，主动退出不记录。",
            "每周一重置次数、排行榜和任务，请及时领取奖励。"}})
    end
    local Depths=require("hero_depths")
    local pages=require("hero_depths_ui")
    local a={rank=ranking,modal=modal,help=help,start=start,age=c.v.age,scroll=scroll,
        v=Depths.view(c.st,B.day()),greed=c.greed or false,offset=c.levelOffset}
    c.levelOffset=nil
    local function remember()
        local old=content:FindById("abyss_levels")
        if old then c.levelOffset=select(2,old.scrollView_:GetScroll()) end
    end
    function a.redraw()
        if valid() then remember();draw("abyss") end
    end
    Access.bindShopReturn(content,a.redraw)
    a.resumeFloor=c.resumeFloor
    c.resumeFloor=nil
    function a.returnToFloor(id)
        if not valid() then return end
        c.resumeFloor=id
        a.redraw()
    end
    function a.switch(greed)
        if not valid() or c.mask or c.fighting then return end
        if a.greed==greed then if a.home then a.home() end;return end
        if greed then remember();c.returnLevel=c.levelOffset;c.levelOffset=nil
        else c.levelOffset=c.returnLevel;c.returnLevel=nil end
        c.greed=greed
        draw("abyss")
    end
    function a.compose()
        if not valid() then return end
        M.close()
        c.game.WarehouseUI=require("hero_warehouse_ui")
        c.game.WarehouseUI.open(c.opt,function()
            c.opt.sourcePage="greed"
            M.open(c.opt,c.game,"abyss")
        end,function()c.game.RefreshHeroHome()end,nil,2009001)
    end
    function a.tasks(offset)
        if valid() then pages.tasks(c.opt,c.st,a.v,a,offset) end
    end
    function a.claim(i,week,offset)
        if not valid() or c.busy then return end
        c.busy=true
        local ok,receipt=B.change{action="depths",op="claim",index=i,week=week}
        c.busy=false
        if not ok then c.opt.notify(receipt);return end
        if receipt.duplicate then return end
        c.st=Save.read(GD.main)
        a.v=Depths.view(c.st,B.day())
        local dot=content:FindById("abyss_week_dot")
        if dot and not a.v.ready then dot:SetVisible(false) end
        a.tasks(offset)
        Reward.enqueue(c.opt.root,true,receipt)
        c.game.RefreshTasks()
        c.game.RefreshHeroHome()
    end
    function a.startExtra(op)
        if not valid() or c.busy or c.fighting then return end
        local st=Save.read(GD.main)
        local ok,req=pcall(Depths.request,st,B.day(),op)
        if not ok then c.opt.notify((tostring(req):gsub("^.-:%d+: ","")));return end
        local endless=op=="endless"
        remember()
        dismiss()
        require("hero_rift_combat_ui").runWaves(c,req,{
            prefix=endless and "abyss" or "greed",label="深渊",title=endless and "无尽挑战" or "贪婪深渊",
            objective=endless and "限时击败本波首领" or "限时击破贪念宝箱",
            endless=endless,damageText=not endless and GD.fmtNum or nil,
            modal=modal,dismiss=dismiss,valid=valid,abandon=backToScene,fail=fail,
            fight=function(play)return Depths.fight(st,req,play,GD.main.pets)end,
            commit=function(result)
                c.busy=true
                local saved,receipt=B.change(result)
                if not saved then fail(receipt);return end
                backToScene()
                if receipt.duplicate then return end
                c.game.RefreshTasks()
                c.game.RefreshHeroHome()
                if endless then
                    local v=Depths.view(Save.read(GD.main),B.day())
                    Depths.rank(v).upload(v)
                    c.opt.notify("本次通过 "..receipt.wave.." 波，本周最高 "..receipt.best.." 波")
                elseif receipt.boxes>0 then
                    Reward.enqueueRiftVictory(c.opt.root,receipt,c.opt.setupScroll)
                else c.opt.notify("本次未击破宝箱，已消耗 "..Depths.rule.cost.." 枚贪念密钥") end
            end})
    end
    require("hero_abyss_ui").create(content,c.opt,c.st,leave,text,a)
end
local function watchVideo(c,entry,slot)
    local v=c.v
    local vaultAd=entry=="rift_vault"
    local autoAd=entry=="rift_auto"
    if entry=="rift_ticket" and v.extra<1 then notify("今日免费钥匙已领完");return end
    if not c.opt.playRiftVideo then notify("广告暂不可用");return end
    local finished=false
    c.busy=true
    c.opt.playRiftVideo(function(ok,_,appendCoupon)
        if finished then return end
        finished=true
        if current~=c or c.v~=v then return end
        c.busy=false
        if ok~=true then
            notify(vaultAd and "广告未完整播放，未解锁宝阁任务"
                or autoAd and "广告未完整播放，未激活自动挑战" or "广告未完整播放，未领取钥匙")
            return
        end
        if vaultAd then
            commit{op="unlockVault",videoCompleted=true,week=v.week.index,slot=slot}
        elseif autoAd then
            commit{op="unlockAuto",videoCompleted=true}
            if current==c and Auto.remaining(c.v.r,B.now())>0 then
                notify("已开启 "..rule.autoHours.." 小时自动挑战","success")
            end
        else
            commit({op="ticket",videoCompleted=true,used=v.r.extra,adDay=v.r.day,ticket=v.ticket},appendCoupon)
        end
    end,entry)
end
local function watchTicket(c)
    watchVideo(c,"rift_ticket")
end
local function ticketSources(c,need)
    local v=c.v
    Access.open(c.opt,v.ticket,function(route,id)
        if route.page=="riftTicket" then watchTicket(c)
        elseif c.opt.go then M.close();c.opt.go(route,id) end
    end,{{name="器灵秘境",action=v.extra>0 and "观看广告领"..v.adAmount.."把" or "今日已领完",video=v.extra>0,page="riftTicket"}},need)
end
local function giftPanel(c,rows,floor,count,plan,backToPlan)
    local height=425+#rows*116
    local panel=modal("放入赐福",height,backToPlan)
    local draft,total={},0
    for k,n in pairs(plan and plan.gifts or c.gifts or {}) do draft[k]=n;total=total+n end
    rect(panel,323,162,570,185,{247,230,198,211},{214,173,116,190},6)
    for _,x in ipairs({153,493}) do rect(panel,x,100,116,2,{194,141,73,182}) end
    text(panel,"额外获得",323,100,196,22,rust,true)
    local empty=text(panel,"尚未放入赐福",323,182,476,21,{143,105,75,255},true)
    local caption=text(panel,"",323,height-126,552,22,rust,true)
    local summary={}
    for i=1,#rows do summary[i]=text(panel,"",323,184,528,19,ink,true) end
    local function refresh()
        caption:SetText("已放入  "..total.." / "..count)
        empty:SetVisible(total==0)
        local labels={}
        for _,g in ipairs(rows) do
            local n=draft[tostring(g.id)]
            if n then
                local label=View.describe(g.id).description:match("额外掉落1件([^。（]+)")
                label=(label or View.describe(g.id).name):gsub("幽冥","器灵"):gsub("天品/套装$","天品/套装器灵")
                labels[#labels+1]=label.."  × "..n
            end
        end
        for i,node in ipairs(summary) do
            node:SetText(labels[i] or "")
            node:SetStyle{top=(169+(i-(#labels+1)/2)*31)*1.5}
        end
    end
    refresh()
    for i,g in ipairs(rows) do
        local y=325+(i-1)*116
        local id,key=g.id,tostring(g.id)
        local held=R.balance(c.st,id)
        local locked=floor.level<g.level
        rect(panel,323,y,570,108,{232,199,152,91},{213,171,114,165},7)
        local d=View.describe(id)
        rect(panel,94,y,79,79,d.base,d.border,7)
        local art=icon(panel,id,94,y,68,79)
        tap(panel,"gift_detail"..i,94,y,92,100,function()Access.show(id)end,art)
        D.word(panel,d.name,248,y-19,186,38,26,ink,nil,"left")
        D.word(panel,"拥有 "..held,248,y+19,186,38,23,rust,nil,"left")
        if locked then
            local target=cfg.floors[1000*g.season+g.level]
            rect(panel,477,y,226,39,{186,81,31,28})
            text(panel,(target and target.name or g.level.."层").."起可用",477,y,211,19,rust,true)
        else
            local minusX,plusX=372,486
            local setQuantity,minus,plus=require("hero_detail_ui").stepper(panel,minusX,plusX,y,24)
            setQuantity(draft[key] or 0)
            for j,label in ipairs({"-","+","最大"}) do
                local x=({minusX,plusX,563})[j]
                local face
                if j==3 then
                    face=Skin.face(panel,x,y,76,44)
                    rect(face,38,22,76,44,{140,74,35,255})
                    text(face,label,38,22,60,17)
                else face=j==1 and minus or plus end
                tap(panel,"adjust"..i.."_"..j,x,y,j==3 and 78 or 58,68,function()
                    local n=draft[key] or 0
                    local delta=j==1 and -1 or j==2 and 1 or math.min(held-n,count-total)
                    if n+delta<0 then return end
                    if j>1 and n>=held then return Access.show(id,n+1) end
                    if total+delta>count or delta==0 then notify("已达本次赐福上限");return end
                    total=total+delta
                    draft[key]=n+delta>0 and n+delta or nil
                    setQuantity(n+delta)
                    refresh()
                end,face)
            end
        end
    end
    action(panel,"rift_gifts_ok","放入",323,height-68,false,function()
        if plan then plan.gifts=draft;plan.useGifts=1;backToPlan();return end
        c.gifts=next(draft) and draft or nil
        draw("main")
    end)
end
-- 只按需取楼层展示数据。虚拟列表始终知道总高度，向前补页也不会改变触摸锚点。
local tones={{160,51,35,255},{62,109,47,255},{85,93,109,255},
    {40,87,145,255},{137,85,27,255},{113,63,143,255}}
local function floorDetails(c,f)
    local Affix=require("hero_rift_affix")
    local choices=Affix.candidates(f)
    local rows=math.ceil(#choices/4)
    local y=112+rows*61
    local bp=require("hero_special").perfectRule(f)
    local extra=bp and not f.tip:find("满属性词条",1,true)
    local p=modal(f.name,y+272+(extra and 33 or 0))
    local title="可能出现的妖兽词缀"
    if cfg.difficulty[f.id] then
        local match=Affix.balance(f,c.v.rank)
        title=string.format("妖兽词缀  ·  妖兽灵韵 %d 级  ·  自身 %d 级",match.enemyRank,match.rank)
        if match.outgoing==0 then title="灵韵不足，无法造成伤害  ·  妖兽 "..match.enemyRank.." 级" end
    end
    text(p,title,323,74,540,24,ink,true)
    local selected,buttons=nil,{}
    rect(p,323,y+56,562,115,{242,227,205,255},nil,10)
    local detail={}
    local function select(d)
        if selected==d then return end
        if selected then buttons[selected]:SetStyle{borderWidth=2.5,borderColor={87,51,26,230}} end
        selected=d
        buttons[d]:SetStyle{borderWidth=6,borderColor={255,186,51,255}}
        local s=d.nameCN.."  "..Affix.description(d)
        local lines={}
        while #s>0 do
            local width,cut,stop=0,nil,nil
            for pos,ch in utf8.codes(s) do
                width=width+(ch<128 and .58 or 1)
                if width>23 and ch~=0xff0c and ch~=0x3002 then
                    stop=cut or pos
                    break
                end
                if width>=10 and (ch==0xff0c or ch==0x3002) then cut=pos+3 end
            end
            stop=stop or #s+1
            lines[#lines+1]=s:sub(1,stop-1)
            s=s:sub(stop)
        end
        for _,node in ipairs(detail) do node:Destroy() end
        detail={}
        for i,line in ipairs(lines) do
            detail[i]=text(p,line,323,y+56+(i-(#lines+1)/2)*30,532,20,ink,true)
        end
    end
    for i,d in ipairs(choices) do
        local x,cy=110+142*((i-1)%4),133+61*math.floor((i-1)/4)
        local face=Skin.face(p,x,cy,124,46)
        buttons[d]=rect(face,62,23,124,46,tones[d.tone],{87,51,26,230},7)
        text(face,d.nameCN,62,23,111,22,white)
        tap(p,"affix"..d.id,x,cy,134,56,function()select(d)end,face)
    end
    select(choices[1])
    local power=require("hero_power").calculate(require("hero_gear").panel(c.st))
    text(p,"推荐战力  "..f.fight,179,y+148,278,19,ink,true)
    text(p,"当前战力  "..power,467,y+148,278,19,power>=f.fight and green or rust,true)
    rect(p,323,y+171,548,1,{165,104,48,100})
    text(p,"器灵等级  "..f.powerLevel,179,y+195,278,19,ink,true)
    text(p,"收集魂力  "..f.souls,467,y+195,278,19,ink,true)
    text(p,floorTip(f),323,y+230,550,19,rust,true)
    if extra then text(p,string.format("仙品至元祖1星器灵有 %g%% 概率至少一条满值",bp/100),323,y+263,550,19,rust,true) end
end

local function floorList(c,p,chosen,nextLevel,limit)
    local base,pitch,firstY=c.v.base,86,539
    -- 台沿前留 8 像素，末行按选中底框的半高计算。
    local count=math.min(limit,1+math.floor((953+c.extra-8-36-firstY)/pitch))
    local step=pitch*1.5
    local offset=c.floorOffset or math.max(0,math.min(limit-count,chosen-1-math.floor(count/2)))*step
    c.floorOffset=nil
    local batch=30
    local data=setmetatable({},{__len=function()return limit end})
    local first=math.max(1,math.min(limit-batch+1,math.floor(offset/step)+1-math.floor((batch-count)/2)))
    local function fill(y)
        local lo=math.max(1,math.floor(y/step)+1-5)
        local hi=math.min(limit,math.ceil(y/step)+count+5)
        -- 以首批起点对齐分页，快速跨页也只补当前视口需要的整批。
        for start=first+((lo-first)//batch)*batch,hi,batch do
            local from=math.max(1,start)
            if not data[from] then
                for i=from,math.min(limit,start+batch-1) do data[i]=cfg.floors[base+i] end
            end
        end
    end
    fill(offset)
    local levels
    local function selectFloor(cell)
        local i=cell.index
        if i~=chosen then
            local _,y=levels.scrollView_:GetScroll()
            c.floorOffset=math.max(0,math.min(y,(limit-count)*step))
            c.selected,c.gifts=i,nil
            draw("main")
            return
        end
        floorDetails(c,data[i])
    end
    local function create()
        return UI.Panel{width=536*1.5,height=step,pointerEvents="box-none"}
    end
    local function bind(cell,f,i)
        cell.index=i
        local sel,locked=i==chosen,i>nextLevel
        local state=sel and "gold" or locked and "locked" or "normal"
        if cell.stateKey~=state then
            if cell.face then cell.face:Destroy();cell.button:Destroy() end
            local w,h=sel and 385 or 347,sel and 72 or 65
            local face=Skin.face(cell,310,43,w,h)
            Skin.plate(face,state,w/2,h/2,w,h)
            cell.title=text(face,f.name,w/2,h/2,235,sel and 28 or 25,sel and white or locked and grey or {171,224,244,255})
            if locked and not sel then glyph(face,35,w/2+136,h/2,31) end
            if sel then roundButton(face,w/2+142,h/2,31,false,"i",20) end
            cell.button=tap(cell,"floor"..i,310,43,w,h,function()selectFloor(cell)end,face)
            cell.face,cell.stateKey=face,state
        else
            cell.title:SetText(f.name)
            cell.button.id="rift_floor"..i
        end
        if cell.preview then cell.preview:Destroy();cell.preview=nil end
        if f.preview>0 then cell.preview=item(cell,f.preview,50,43,62,f.powerLevel) end
    end
    levels=UI.VirtualList{id="rift_floors",width=536*1.5,height=count*step,itemHeight=step,
        data=data,createItem=create,bindItem=bind,showScrollbar=false,poolBuffer=1}
    put(p,levels,312,firstY+(count-1)*pitch/2,536,count*pitch)
    local sc=levels.scrollView_
    local onScroll=sc.props.onScroll
    sc.props.onScroll=function(self,x,y)
        fill(y)
        onScroll(self,x,y)
    end
    c.opt.setupScroll(sc)
    if offset>0 then sc:SetScrollDirect(0,offset) end
end
main=function(c,p)
    local v=c.v
    local extra=c.extra
    Skin.gate(p,extra)
    FX.portal(p,extra)
    local title=v.normal and "器灵秘境·普通" or "器灵秘境·蚀梦"
    local target=v.normal and "蚀梦模式" or "普通模式"
    local hint=v.normal and "部分秘境楼层需达到指定的秘境灵韵等级。"
        or "灵韵高的一方增伤减伤，妖兽领先还会提高命中。"
    heading(p,title,nil,{
        {"挑战与结算","御剑击敌，手选传送门，集满魂力挑战首领。",
            "清剿房间后可激活祭坛、泉或开启限时宝箱。",
            "局内背包通关后入账，可暂停并保留进度离开。","战败、超时或中途退出不消耗钥匙和赐福。"},
        {"解锁与切换","参与器灵秘境普通模式后，回征战领取首件器灵。",
            "普通通关第"..Q.seasonFloor.."层，解锁蚀梦和秘境商店。",
            "点右上角或钥匙切换秘境，点加号查看钥匙来源。"},
        {"秘境灵韵",spiritSummary(v),hint,spiritSource,spiritGain,spiritUpgrade}
    },function(panel,y)
        button(panel,"option14","已获秘境器灵",181,y,253,60,true,function()dismiss();inventory(c)end)
        local open=guarded("铭印背包",function()markBag(c)end)
        button(panel,"option15","铭印背包  "..#(v.r.marks or {}).." / "..Marks.limit(v.r),465,y,253,60,true,
            function()dismiss();open()end)
    end)
    local switchMode=guarded("蚀梦模式",function()
        c.normal,c.selected,c.gifts,c.count=not v.normal,nil,nil,1
        draw("main")
    end)
    if not v.seasonHint then
        button(p,"switch_mode","前往"..target,604,39,196,54,true,switchMode)
    end
    part(p,"ticket",88,112,144,42)
    local key=Skin.face(p,63,111,104,54)
    D.icon(key,v.ticket,28,27,37)
    text(key,v.amount,75,27,58,22)
    tap(p,"key_info",139,111,55,56,function()ticketSources(c)end,roundButton(p,139,111,38,false,"+",24))
    tap(p,"key_source",38,111,46,55,function()ticketSources(c)end)
    tap(p,"key_mode",87,111,49,55,function()
        if v.guide then ticketSources(c);return end
        switchMode()
    end,key)
    local limit=v.normal and 240 or 800
    local nextLevel=math.min(limit,v.cleared+1)
    local chosen=c.selected or nextLevel
    local selected=cfg.floors[v.base+chosen]
    rect(p,360,452,720,60,{10,25,43,241},nil,0)
    text(p,"掉落总览",77,452,128,21,gold)
    local info=roundButton(p,148,451,29,false,"i",18)
    text(p,selected.name,236,452,128,20,{213,185,255,255})
    text(p,selected.powerLevel.."级  "..floorTip(selected),492,452,395,20,gold)
    tap(p,"overview",360,452,716,60,function()overview(v)end,info)
    floorList(c,p,chosen,nextLevel,limit)
    side(p,"rank","排行榜",635,536,ranking)
    local chest=side(p,"vault","乾坤宝阁",635,650,guarded("乾坤宝阁",function()draw("vault")end),true)
    badge(chest,121,60,40,51)
    local huntBtn=side(p,"hunt","狩猎",635,763,guarded("狩猎",function()draw("hunt","enter")end),true)
    glyph(huntBtn,13,60,40,46)
    if require("hero_scrolls").huntDot(c.st) then require("hero_auto_fx").diamond(huntBtn,87,17,"rift_album_dot") end
    if v.normal then side(p,"shop","秘境商店",635,876,function()shop(c)end) end
    -- 台阶及其上的按钮、点击区共用同一个纵向位移。
    p=put(p,UI.Panel{id="rift_footer",pointerEvents="box-none"},360,640+extra,720,1280)
    text(p,"赐福",360,998,114,23,gold)
    local gifts={}
    for _,g in pairs(cfg.gifts) do if g.season==selected.season then gifts[#gifts+1]=g end end
    table.sort(gifts,function(a,b)return a.level<b.level or a.level==b.level and a.id<b.id end)
    local tier=1
    for i=1,v.tiers do if rule.costs[i]==c.count then tier=i end end
    local count=rule.costs[tier]
    if c.count and count~=c.count then c.gifts,c.count=nil,count end
    local slots={}
    local emptyBorder={88,110,125,255}
    for i,g in ipairs(gifts) do
        local x=360+90*(i-(#gifts+1)/2)
        local locked=selected.level<g.level
        local n=c.gifts and c.gifts[tostring(g.id)] or 0
        local face=Skin.face(p,x,1054,80,80)
        local frame=rect(face,40,40,68,68,{39,54,74,255},n>0 and gold or emptyBorder,9)
        D.icon(face,g.id,40,40,53)
        if locked then
            rect(face,40,40,65,65,{19,29,46,190})
            glyph(face,35,40,30,29)
            text(face,g.level.."层",40,60,63,15)
        else
            local badge=Skin.face(face,64,60,27,27)
            medal(badge,13.5,13.5,false,27)
            text(badge,n,13.5,13.5,24,16,gold)
            local plus=D.symbol(face,"plus",64,60,27)
            badge:SetVisible(n>0)
            plus:SetVisible(n==0)
            slots[#slots+1]={frame=frame,badge=badge,plus=plus}
        end
        tap(p,"gift"..i,x,1054,79,80,function()giftPanel(c,gifts,selected,count)end,face)
    end
    local active=(not v.reason and chosen==nextLevel) or (v.normal and chosen<=v.cleared)
    local detail=require("hero_detail_ui")
    local minusX,plusX=230,490
    local setMultiplier,minus,plus=detail.stepper(p,minusX,plusX,1125,25)
    setMultiplier(count.."倍掉落")
    local label=active and "挑战" or chosen<nextLevel and "已通关" or "未开放"
    local startBtn,cost=Skin.challengeFace(p,360,1207,active,label,v.ticket,count)
    local function refreshTiers()
        detail.stepEnabled(minus,tier>1)
        detail.stepEnabled(plus,tier<v.tiers)
    end
    local function adjust(delta)
        local target=tier+delta
        if target<1 then notify("已是最低倍率 "..count.." 倍");return end
        if target>v.tiers then
            local lv=rule.levels[target]
            if lv then notify("通关第 "..lv.." 层后解锁 "..rule.costs[target].." 倍掉落")
            elseif target>#rule.costs then notify("已是最高倍率 "..count.." 倍")
            else notify("需要秘境倍率特权") end
            return
        end
        if delta>0 and v.amount<rule.costs[target] then ticketSources(c,rule.costs[target]);return end
        tier,count=target,rule.costs[target]
        c.count=count
        if delta<0 and c.gifts then
            c.gifts=nil
            for _,slot in ipairs(slots) do
                slot.frame:SetStyle{borderColor=emptyBorder}
                slot.badge:SetVisible(false)
                slot.plus:SetVisible(true)
            end
        end
        setMultiplier(count.."倍掉落")
        cost:SetText("×"..count)
        refreshTiers()
    end
    refreshTiers()
    tap(p,"multi1",minusX,1125,61,55,function()adjust(-1)end,minus)
    tap(p,"multi2",plusX,1125,61,55,function()adjust(1)end,plus)
    tap(p,"challenge",360,1207,273,86,function()
        if not active then
            if chosen~=nextLevel then c.selected=nil;c.gifts=nil;draw("main");notify("已定位当前挑战层")
            else notify(v.reason) end
        elseif v.amount<count then ticketSources(c,count)
        else challenge(c,{op="challenge",floor=selected.id,gifts=c.gifts,count=count}) end
    end,startBtn)
    back()
    side(p,"ticket","免费钥匙",630,1042,function()watchTicket(c)end,false,true)
    text(p,v.extra.."/"..rule.adLimit,630,1106,65,17,gold)
    local function remaining() return Auto.remaining(v.r,B.now()) end
    -- 只在读秒变化时更新。切后台回来直接按到期时刻校准。
    local function countdown(label,render)
        local nextTick=0
        local function update()
            local elapsed=time:GetElapsedTime()
            if elapsed<nextTick then return end
            local now=B.now()
            local n=Auto.remaining(v.r,now)
            render(n)
            if n==0 then label.Update=nil;return end
            nextTick=elapsed+((v.r.autoUntil-now-1)%1000+1)/1000
        end
        label.Update=update
        update()
    end
    local function start(plan)
        dismiss()
        local ok,msg=B.change{action="rift",op="autoPlan",settings=plan,normal=v.normal}
        if not ok then notify(tostring(msg):gsub("^.-:%d+: ",""));return end
        draw("main")
        runAuto(c,plan)
    end
    local function autoPanel(draft)
        if remaining()>0 and v.amount<1 then ticketSources(c);return end
        local exit=c.opt.sourceBack and c.opt.sourcePage=="riftAuto" and M.close or dismiss
        require("hero_rift_auto_ui")(c,{modal=modal,action=action,dismiss=exit,notify=notify,
            tap=tap,remaining=remaining,countdown=countdown,start=start,gifts=giftPanel,
            draft=draft,restore=function(plan)
                draw("main")
                c.autoPanel(plan)
            end,
            activate=function()dismiss();watchVideo(c,"rift_auto")end},selected,count,gifts)
    end
    Access.bindShopReturn(p,function()draw("main")end)
    local auto=side(p,"auto","自动挑战",630,1189,function()autoPanel()end,true)
    c.autoPanel=autoPanel
    put(auto,require("hero_icon")("actions",1,67),60,40,44,44)
    local lock=glyph(auto,35,81,57,26)
    local timeLeft=text(p,"24:00:00",630,1252,144,15,gold)
    countdown(timeLeft,function(n)
        lock:SetVisible(n==0)
        timeLeft:SetVisible(n>0)
        if n>0 then timeLeft:SetText(string.format("%02d:%02d:%02d",n//3600,n//60%60,n%60)) end
    end)
end

ranking=function()
    local c=current
    local abyssRank=c.page=="abyss"
    local mask=shade(dismiss)
    local panel,body,status,empty=require("hero_rank_ui").list(mask,c.width/2,c.height/2,c.opt,{
        title=abyssRank and "归墟无尽周榜" or "秘境排行榜",height=985,
        metric=abyssRank and "最高波次" or "通关层数",closeId="rift_close",close=dismiss})
    local depth=abyssRank and require("hero_depths")
    local v=depth and depth.view(c.st,B.day())
    local mine=v and v.best or GD.myRankScore("rift")
    if not abyssRank then GD.UploadRank("rift") end
    local finished=false
    local function show(rows,rank)
        if current~=c or c.mask~=mask or finished then return end
        finished=true
        local offline=not rows
        if offline then rows=mine>0 and {{self=true,layer=mine,name=GD.TXT("me")}} or {} end
        if v then
            for i,row in ipairs(rows) do
                if row.self then rank=i;mine=math.max(mine,row.layer) end
            end
        end
        c.game.RenderRiftRank(body,rows,offline)
        if #rows==0 then empty("暂无通关记录") end
        local label=offline and "离线  ·  —" or rank or "未上榜"
        status:SetText("我的名次  "..label..(v and "     本周最高 "..mine.." 波" or "       通关 "..mine.." 层"))
        if offline then
            button(panel,"retry","刷新",323,809,142,55,true,ranking)
        end
    end
    local elapsed=0
    local clock=put(panel,UI.Panel{pointerEvents="none"},1,1,1,1)
    function clock:Update(dt)
        elapsed=elapsed+dt
        if not finished and elapsed>=6 then show(nil) end
    end
    if v then depth.rank(v).list(v,show) else GD.FetchRank("rift",nil,show) end
end

-- 宝阁未揭晓格与随机奖池详情共用宝箱图标，品质读取该格正式预览物品。
local function randomChest(p,id,x,y,size)
    local d=View.describe(id)
    local frame=rect(p,x,y,size,size,d.base,d.border,8)
    badge(frame,121,size/2-1,size/2-2,size*.82)
    D.symbol(frame,"help",size*.79,size*.77,size*.32)
    return frame
end
local function spiritPreview(c,id,level)
    require("hero_spirit_ui").preview(c.opt,c.root,c.st,id,level,c.width,c.height)
end
local function vaultPreview(c,w,i)
    local rows=Q.vaultPreview(c.st,w,i)
    if not rows or #rows==0 then return end
    local preview=Q.slot(w,i).previewItem
    local power=rows[1].level~=nil
    local panel=modal("道具详情",820)
    randomChest(panel,preview,99,136,90)
    local title=power and "器灵宝箱" or "自选匣宝箱"
    D.word(panel,"随机"..title,374,96,425,46,31,rust,nil,"left")
    local info=power and "开箱时从下列器灵中随机抽取一件" or "开箱时从以下自选匣中随机抽取一个"
    D.word(panel,info,374,141,425,38,24,ink,nil,"left")
    local hint=power and (w.cells[i].level and "任务已完成，等级锁定为 "..rows[1].level.." 级" or "等级随通关层数提升，完成任务时锁定")
        or "完成对应任务后可参与选奖"
    D.word(panel,hint,374,175,425,38,23,ink,nil,"left")
    rect(panel,323,209,564,2,{196,148,87,160})
    local grid=scroll(panel,323,507,568,568,((#rows+3)//4)*142)
    for j,r in ipairs(rows) do
        local x,y=71+(j-1)%4*142,57+(j-1)//4*142
        local d=View.describe(r.id)
        if not r.level then rect(grid,x,y,94,94,d.base,d.border,7) end
        local art=icon(grid,r.id,x,y,r.level and 96 or 78,r.level and 96 or 94)
        if not r.owned then
            rect(grid,x-26,y-40,70,25,{159,52,35,255})
            text(grid,"未拥有",x-26,y-40,66,15)
        end
        if r.level then text(grid,r.level.."级",x-24,y+35,49,16) end
        text(grid,"×"..r.count,x+29,y+35,36,17)
        text(grid,d.name,x,y+68,135,17,ink,true)
        tap(grid,"candidate"..j,x,y+10,137,138,function(node)
            if r.level then spiritPreview(c,r.id,r.level) else Access.detail(c.opt.root,r.id,node) end
        end,art)
    end
end
local function keyBox(c)
    local r,box=c.v.r,cfg.keyBoxes[1]
    local points,level=r.keyPoints or 0,Q.boxLevel(r)
    local spirit=require("hero_spirit")
    local _,_,_,owned=spirit.index(c.st)
    local p=modal("魔钥宝箱",940)
    local slots,seen={},{}
    local V=require("hero_gear_view_config")
    for _,row in ipairs(Q.boxOptions()) do
        if not seen[row.slot] then
            seen[row.slot]=true
            slots[#slots+1]=row.slot
        end
    end
    table.sort(slots)
    local function name(slot) return slot and V.slots[spirit.slots[slot]].suffix or "全部" end
    local area,filter,selected,selection,menu
    local function render(slot)
        if area then area:Destroy() end
        area=put(p,UI.Panel{pointerEvents="box-none"},323,402,610,676)
        filter,selected,selection=slot,nil,nil
        text(area,"选择器灵  ·  点击查看详情",192,32,364,21,ink,true)
        rect(area,505,32,164,49,{105,66,42,255},nil,7)
        text(area,name(slot),490,32,112,20)
        require("hero_realm_skin").ornament(area,558,32,29,18,function(path)
            path({2,3,27,3,14,16},0xFFD196,0xCD9555,1)
        end)
        tap(area,"key_filter",505,32,173,58,function()
            if menu then menu:Destroy();menu=nil;return end
            local h=math.ceil((#slots+1)/3)*68+32
            menu=rect(p,323,129+h/2,574,h,{249,234,206,255},{168,114,62,255},10)
            menu:SetStyle{pointerEvents="auto"}
            for i=0,#slots do
                local k=slots[i]
                local x,y=107+(i%3)*180,50+(i//3)*68
                rect(menu,x,y,168,55,k==filter and {144,79,36,255} or {104,77,56,255})
                text(menu,name(k),x,y,154,21)
                tap(menu,"key_slot"..(k or 0),x,y,170,62,function()
                    menu:Destroy();menu=nil;render(k)
                end)
            end
        end)
        rect(area,305,373,574,612,{241,225,201,255},nil,10)
        local items=Q.boxOptions(slot)
        local grid=scroll(area,305,373,564,580,math.max(580,math.ceil(#items/4)*145))
        for i,row in ipairs(items) do
            local x,y=71+141*((i-1)%4),66+145*((i-1)//4)
            local art=put(grid,Reward.plainIcon(View.describe(row.id),99*1.5),x,y,99,99)
            if not owned[row.id] then
                rect(grid,x-20,y-44,78,26,{155,43,31,255})
                text(grid,"未拥有",x-20,y-44,78,16)
            end
            text(grid,level.."级",x+19,y+35,56,17)
            text(grid,row.nameCN,x,y+64,132,17,ink,true)
            tap(grid,"key_item"..row.id,x,y+6,135,140,function()
                if selection then selection:Destroy() end
                selected=row.id
                selection=D.selection(grid,x,y,108)
                spiritPreview(c,row.id,level)
            end,art)
        end
    end
    render(nil)
    text(p,"每件消耗 "..box.exchangeFee.." 点",323,782,562,21,rust,true)
    button(p,"key_claim","领取器灵",323,865,258,76,points>=box.exchangeFee,function()
        if points<box.exchangeFee then notify("充能不足，还需 "..(box.exchangeFee-points).." 点");return end
        if not selected then notify("请先选择一件器灵");return end
        commit{op="keyBox",item=selected,serial=r.keyClaims or 0}
    end)
end

vault=function(c,p,reason)
    local w=c.v.week
    local ids,total=Q.ready(w)
    if c.choiceWeek~=w.index then c.choice,c.second,c.choiceWeek=nil,nil,w.index end
    local double=w.extra and #ids>=2
    heading(p,"乾坤宝阁","scene_vault",{
        {"开启宝阁","本周完成全部已开放任务，可提前开启。","每完整观看一次广告，解锁本周选中的一项任务。",
            "器灵秘境的蚀梦模式结算时记录任务进度。"},
        {"每周结算","每周一结算，已完成的任务可在下周开箱。","先领取往期奖励，按开箱提示选择器灵。"}})
    FX.chest(p,reason=="open",w.opened,w.claimed)
    local magic=badge(p,203,645,139,53)
    text(p,"魔钥宝箱",645,182,139,19)
    if (c.v.r.keyPoints or 0)>=cfg.keyBoxes[1].exchangeFee then D.symbol(p,"info",672,119,26) end
    tap(p,"magic",645,155,117,112,function()keyBox(c)end,magic)
    banner(p,w==c.v.r.current and "本周宝阁" or "往期宝阁",442)
    text(p,w.claimed and "本周奖励已领取" or w.opened and (double and "选择两项不同奖励领取" or "选择一项奖励领取")
        or "器灵等级随秘境层数提升，任务完成时锁定",360,503,679,20)
    for i,cell in ipairs(w.cells) do
        local row=Q.slot(w,i)
        local x,y=188+(i-1)%2*344,598+((i-1)//2)*(137+c.extra/3)
        local locked=not Q.vaultUnlocked(w,i)
        part(p,locked and "task_locked" or "task",x,y,332,125)
        if locked then
            if w==c.v.r.current and not w.opened and not w.claimed and c.v.age<=rule.durationDays then
                Skin.video(p,x-107,y,62)
                text(p,"观看广告",x+39,y-19,220,23)
                text(p,"解锁本项任务",x+39,y+21,223,18,gold)
                tap(p,"vault_unlock"..i,x,y,332,125,function()watchVideo(c,"rift_vault",i)end)
            else
                glyph(p,35,x-102,y,47)
                text(p,"本期未解锁",x+38,y,224,21,grey)
            end
        elseif cell.reward then
            local d=View.describe(cell.reward)
            local reward=icon(p,cell.reward,x-107,y,68)
            text(p,d.name,x+38,y-18,213,20,ink,true)
            text(p,d.spirit and cell.level.." 级" or "自选匣",x+38,y+20,183,19,rust,true)
            if reason=="open" then FX.flash(p,x,y,i,d.quality==4 and "purple") end
            if (w.claimed or c.choice)==i or (w.second or c.second)==i then
                D.selection(p,x-107,y,68)
                glyph(p,45,x+131,y+30,40)
            end
            tap(p,"choice"..i,x,y,325,120,function(node)
                if w.claimed or not double and c.choice==i then
                    if d.spirit then spiritPreview(c,cell.reward,cell.level) else Access.detail(c.opt.root,cell.reward,node) end
                elseif double then
                    if c.choice==i then c.choice,c.second=c.second,nil
                    elseif c.second==i then c.second=nil
                    elseif not c.choice then c.choice=i
                    else c.second=i end
                    draw("vault")
                else c.choice=i;draw("vault") end
            end,reward)
        else
            local preview=randomChest(p,row.previewItem,x-108,y,80)
            tap(p,"vault_preview"..i,x-108,y,94,103,function()vaultPreview(c,w,i)end,preview)
            if cell.level then glyph(p,45,x-134,y-26,34) end
            local s=row.title:gsub("消耗蚀梦钥(%d+)个","消耗%1把蚀梦钥")
                :gsub("累计在蚀梦秘境击败守关首领","蚀梦模式击败守关首领")
                :gsub("秘境中累积击败(%d+)个敌人","蚀梦累计击败%1个敌人")
                :gsub("通关秘境(%d+)层","通关蚀梦第%1层")
                :gsub("在秘境中通过","在蚀梦通过")
            local cut=utf8.offset(s,10)
            if cut and s:sub(cut-1,cut-1):match("%d") then
                while cut>1 and s:sub(cut-1,cut-1):match("%d") do cut=cut-1 end
            end
            text(p,cut and s:sub(1,cut-1) or s,x+40,y-33,220,20,ink,true)
            text(p,cut and s:sub(cut) or "",x+40,y-6,220,20,ink,true)
            local max=Q.target(row)
            rect(p,x+40,y+32,194,25,{72,58,66,255},nil,7)
            local width=192*cell.progress/max
            if width>0 then rect(p,x-56+width/2,y+32,width,23,green,nil,7) end
            D.progressText(text(p,cell.progress.." / "..max,x+40,y+32,180,17))
        end
    end
    local pending=w==c.v.r.current and not w.opened and #ids<total
    text(p,"已完成 "..#ids.." / "..total.."     ·     周一结算",pending and 191 or 360,1121+c.extra,326,21,gold)
    if pending then
        local owner=c.root
        D.link(p,"rift_vault_go","前往器灵秘境·蚀梦",523,1121+c.extra,320,56,24,function()
            if c.root==owner then enterSeason(c) end
        end,"#9BEDFF","#112F48")
    end
    local enabled=w.opened and c.choice and (not double or c.second) or not w.opened and (#ids==total or w~=c.v.r.current)
    button(p,"vault_action",w.claimed and "已领取" or w.opened and "领取奖励" or "开启宝阁",360,1205+c.extra,268,79,enabled and not w.claimed,function()
        if w.claimed then notify("本周奖励已领取");return end
        commit{op=w.opened and "claim" or "open",week=w.index,slot=c.choice,second=c.second}
    end)
    back()
end

local function counter(c,p,sell,reason)
    heading(p,"秘境狩猎","scene_hunt",{
        {"狩猎与掉落","通关器灵秘境的蚀梦模式，有机会遇到已选择的猎物。","击败猎物获得对应战利品。"},
        {"图鉴绘章","提交战利品和钥匙后，点「绘章」进入卡册，消耗一张同名绘章激活。",
            "每组激活九张可领组奖。每集齐三组可领一档收集奖励，含紫霞莲台。"}})
    FX.counter(p,reason=="enter",reason=="exchange")
    banner(p,sell and "战利品兑换处" or "任务柜台",443)
    local menuY=1228+c.extra
    rect(p,360,menuY+c.bottom/2,720,105+c.bottom,{35,27,36,255},nil,0)
    back()
    for i,name in ipairs({"狩猎","战利品"}) do
        local x=452+(i-1)*165
        local active=(i==2)==sell
        if active then rect(p,x,menuY,152,99,{103,66,40,255});rect(p,x,menuY-50,152,3,gold) end
        local face=Skin.face(p,x,menuY,154,100)
        if i==1 then glyph(face,13,77,31,51) else badge(face,15,77,31,51) end
        text(face,name,77,75,140,21,active and gold or white)
        if i==2 and not sell and require("hero_scrolls").huntDot(c.st) then
            require("hero_auto_fx").diamond(face,104,15,"rift_album_tab_dot")
        end
        tap(p,"tab"..i,x,menuY,154,100,function()draw(i==1 and "hunt" or "exchange")end,face)
    end
end
local function portrait(parent,i,x,y,s)
    return put(parent,UI.Panel{backgroundImage=View.huntArt(i),
        backgroundFit="contain",pointerEvents="none"},x,y,s,s)
end
local function cards(p,c,t,y,x,width)
    local entries=Q.cards(t)
    -- 纸面增高时显示更多完整行，列数超出可视宽度时仍横滑。
    local pitch=116
    local maxRows=math.max(1,math.ceil(#entries/(width//95)))
    local rows=math.min(maxRows,1+c.extra//pitch)
    local cols=math.ceil(#entries/rows)
    local grow=(rows-1)*pitch
    local gap=(c.extra-grow)/4
    local contentW=math.max(width,95*cols)
    local row=scroll(p,x,y+grow/2+gap,width,rows*pitch,contentW,true)
    for j,id in ipairs(entries) do
        local cx=contentW/2+((j-1)%cols-(cols-1)/2)*95
        local dy=(j-1)//cols*pitch
        local d=View.describe(id)
        -- 点击范围独立，品质框与图标特效共用同一中心和边长。
        local cell=put(row,UI.Panel{onClick=function(node)Access.detail(c.opt.root,id,node)end},cx,49+dy,70,83)
        local x,y,side=35,41.5,68
        put(cell,UI.Panel{borderWidth=4,borderRadius=7,borderColor=d.border,
            backgroundColor=d.base,pointerEvents="none"},x,y,side,side)
        put(cell,Reward.itemIcon(d,side*1.5),x,y,side,side)
        text(cell,"×"..Q.cardAmount(t,j),x+13,y+23,38,15)
        if require("hero_scrolls").huntCollected(c.st,id) then glyph(cell,45,x-23,y+23,20) end
        text(row,d.name,cx,100+dy,91,16,ink,true)
    end
    return grow+2*gap
end
local function huntModel(c,id)
    local image=View.huntArt(id)
    for _,entry in ipairs(require("monster_atlas_data").entries) do
        if entry.image==image then
            local model=c.game.CreateCombatPreview("boss",1,1,1,entry.spine)
            -- 展示位在左边，面向右侧的绘章。
            model:SetStyle{flipX=not model.props.flipX}
            return model
        end
    end
    return UI.Panel{backgroundImage=image,backgroundFit="contain",pointerEvents="none"}
end
hunt=function(c,p,reason)
    counter(c,p,false,reason)
    local r=c.v.r
    local t=cfg.hunts[c.viewHunt or r.hunt]
    local grid,sc=scroll(p,360,539,648,100,108*#cfg.hunts,true)
    local offset=math.min(#cfg.hunts-6,math.max(0,t.id-4))*162
    if offset>0 then
        local timer=put(p,UI.Panel{pointerEvents="none"},0,0,1,1)
        function timer:Update()
            sc:SetScroll( offset,0)
            self.Update=nil
        end
    end
    for i,h in ipairs(cfg.hunts) do
        local x=54+(i-1)*108
        rect(grid,x,50,80,80,dark,t.id==i and gold or grey,7)
        local art=portrait(grid,i,x,50,68)
        if not Q.huntOpen(r,h) then glyph(grid,35,x+25,71,25) end
        tap(grid,"hunter"..i,x,50,98,96,function()c.viewHunt=i;draw("hunt")end,art)
    end
    part(p,"paper",360,875+c.extra/2,684,550+c.extra)
    banner(p,t.title,643)
    local details=cards(p,c,t,889,478,387)
    local center=826+details/2
    local frameH=258+details
    rect(p,156,center,230,frameH,{36,53,74,255},{163,108,57,255},12)
    local target=put(p,huntModel(c,t.id),156,815+details/2,218,180+details)
    rect(p,156,929+details,228,48,{23,19,31,225})
    text(p,t.name.."   "..t.level.."级",156,929+details,214,21)
    local open=Q.huntOpen(r,t)
    rect(p,104,699,129,41,{150,47,33,255})
    text(p,not open and "未解锁" or r.hunt==t.id and "狩猎中" or "选择狩猎",104,699,128,20,gold)
    tap(p,"target",156,center,230,frameH,function()
        if not open then notify("通关层数或提交次数不足")
        elseif r.hunt~=t.id then commit{op="hunt",target=t.id} end
    end,target)
    local function section(s,left,y,w)
        rect(p,left+w/2,y,w,39,{115,66,36,255},{181,126,69,255},5)
        part(p,"pin_gold",left+13,y)
        D.word(p,s,left+w/2+8,y,w-38,36,25,gold,nil,"left")
    end
    section("出没地点",284,720,383)
    local submit=r.cleared>=t.floor and r.submitted<t.gifts
    local line=submit and "前往战利品·累计提交"..t.gifts.."件"
        or r.cleared<t.floor and ("蚀梦通关第"..t.floor.."层"..(r.submitted<t.gifts and "，提交"..t.gifts.."件战利品" or ""))
        or "前往器灵秘境·蚀梦模式"
    local owner=c.root
    D.link(p,"rift_hunt_go",line,478,763,379,44,23,function()
        if current~=c or c.root~=owner or c.busy then return end
        if submit then draw("exchange") else enterSeason(c) end
    end)
    section("图鉴绘章    "..Q.collected(c.st,t).." / "..#Q.cards(t),284,805,383)
    section("委托人    "..t.client,50,989+details,617)
    local storyH=108+c.extra-details
    local face=require("urhox-libs/UI/Core/Theme").FontFace("sans","normal")
    local lines=require("hero_skill_text").layout(t.story,606*1.5,24,true,face)
    local desc=scroll(p,360,1016+details+storyH/2,606,storyH,math.max(storyH,#lines*29))
    for i,line in ipairs(lines) do
        local parts={}
        for _,span in ipairs(line) do parts[#parts+1]=span.text end
        D.word(desc,table.concat(parts),303,15+(i-1)*29,606,29,24,ink,nil,"left")
    end
end
local showAlbumRewards=false
local function quests(c)
    local rows={}
    for _,q in pairs(cfg.quests) do
        local done=c.v.r.claims[tostring(q.id)]
        local count=Q.questCount(c.st,q)
        local s=(q.kind==194 and "累计提交战利品 " or "集齐绘章组 " )..math.min(count,q.target).." / "..q.target
        local ready=count>=q.target and not done
        rows[#rows+1]={s..(done and "   已领取" or ready and "   领取" or ""),ready and function()
            commit{op="quest",id=q.id}
        end or nil,ready and green or ink,q.id}
    end
    table.sort(rows,function(a,b)return a[4]<b[4]end)
    list("绘章奖励",rows)
end
exchange=function(c,p,reason)
    counter(c,p,true,reason)
    part(p,"paper",360,825+c.extra/2,684,649+c.extra)
    banner(p,"图鉴绘章预览",552)
    local t=cfg.hunts[c.loot or c.v.r.hunt]
    local preview=cards(p,c,t,666,360,525)
    local sockets=(preview+c.extra)/2
    text(p,"金钥随机获得 2 枚绘章，银钥随机获得 1 枚",360,751+preview,621,20,rust,true)
    rect(p,360,790+preview,590,1,{183,136,77,191})
    local function choose(key)
        local rows={}
        for _,h in ipairs(key and {rule.silver,rule.gold} or cfg.hunts) do
            local id=key and h or h.trophy
            local n=R.balance(c.st,id)
            rows[#rows+1]={View.describe(id).name.."  × "..n,function()
                if n<1 then return Access.show(id,1) end
                if key then c.key=id else c.loot=h.id end
                draw("exchange")
            end,n>0 and green or ink}
        end
        list(key and "选择钥匙" or "选择战利品",rows)
    end
    for i,x in ipairs({247,473}) do
        local id
        if i==1 and c.loot then id=t.trophy elseif i==2 then id=c.key end
        text(p,i==1 and "选择战利品" or "选择钥匙",x,846+sockets,200,22,ink,true)
        local face=Skin.face(p,x,926+sockets,98,98)
        part(face,"socket",49,49,98,98)
        if id then D.icon(face,id,49,47,68);text(face,R.balance(c.st,id).." / 1",49,82,80,16)
        else D.symbol(face,"slotPlus",49,49,38) end
        tap(p,"socket"..i,x,926+sockets,112,116,function()choose(i==2)end,face)
        if id then Access.hit(p,id,x,926+sockets,68,68,1) end
    end
    local ready=c.loot and c.key
    text(p,ready and "消耗各 1 件，提交后获得随机绘章" or "请先放入战利品和钥匙",360,1016+c.extra,540,20,ink,true)
    button(p,"submit","提交",360,1092+c.extra,233,68,ready,function()
        if not ready then choose(c.loot~=nil) else commit{op="exchange",target=c.loot,key=c.key} end
    end)
    local book=badge(p,138,611,1077+c.extra,55)
    text(p,"绘章",611,1120+c.extra,100,18)
    local album=require("hero_scrolls")
    if album.huntDot(c.st) then require("hero_auto_fx").diamond(p,640,1056+c.extra,"rift_album_entry_dot") end
    tap(p,"album",611,1091+c.extra,108,109,function()
        local ok,hint=album.huntOpen(c.st)
        if not ok then notify(hint);return end
        M.close()
        c.game.OpenHeroDestination("library","huntAlbum",{loot=c.loot,key=c.key,viewHunt=c.viewHunt})
    end,book)
    if showAlbumRewards then tap(p,"quests",110,1091+c.extra,108,109,function()quests(c)end) end
end
draw=function(page,reason)
    local c=current
    if not c then return end
    if c.root then c.root:Destroy() end
    c.mask=nil
    c.page=page
    c.st=Save.read(GD.main)
    local active=c.st.gear.rift and c.st.gear.rift.active
    if active then c.normal=cfg.floors[active.floor].season==0 end
    c.v=Q.view(c.st,B.day(),page=="main" and c.normal)
    -- 首通开放层后留在普通页，防止自动续战换门、改扣另一种钥匙。
    if page=="main" then c.normal=c.v.normal end
    local w,h=c.width,c.height
    c.root=put(c.opt.root,UI.Panel{id="rift_"..page.."_page",zIndex=580,coversScreen=true,onClick=function()end,
        backgroundColor=page=="marks" and {251,241,224,255} or (page=="main" or page=="abyss") and {14,32,59,255} or {55,34,29,255}},w/2,h/2,w,h)
    if page=="abyss" then
        -- 归墟和多宝殿共用窗口尺寸监听。弹窗和战斗结束后再重排选层页。
        local host,content=c.root,nil
        local watch=require("gameui_layout").watchViewport(function(sw,sh,area)
            local top=math.max(area.sysTopInset,area.menuBottomInset)
            local bottom=area.bottomInset
            local old=content and content:FindById("abyss_levels")
            local scroll=old and select(2,old.scrollView_:GetScroll())
            if content then content:Destroy() end
            c.width,c.height=sw/1.5,sh/1.5
            c.opt.sw,c.opt.sh,c.opt.topInset,c.opt.bottomInset=sw,sh,top,bottom
            host:SetStyle{width=sw,height=sh}
            content=put(host,UI.Panel{pointerEvents="box-none"},sw/3,(sh+top-bottom)/3,720,(sh-top-bottom)/1.5)
            abyss(c,content)
            if scroll then content:FindById("abyss_levels").scrollView_:SetScrollDirect(0,scroll) end
        end,true)
        watch(true)
        local date,second=B.day(),B.now()//1000
        function host:Update()
            if current==c and c.root==self and not c.fighting and not c.busy then
                local now=B.now()//1000
                if now~=second then
                    second=now
                    if date~=B.day() then draw("abyss");return end
                end
                if not c.mask then watch() end
            end
        end
        return
    end
    local contentH=page=="marks" and c.markHeight or 1280+(page=="main" and c.extra or 0)
    if page=="vault" or page=="hunt" or page=="exchange" then
        contentH=1280+c.extra
        local top=c.centerY-contentH/2
        if top>0 then rect(c.root,w/2,top/2,720,top+1,{10,25,47,255},nil,0) end
    end
    local content=put(c.root,UI.Panel{pointerEvents="box-none"},w/2,c.centerY,720,contentH)
    local fn=({main=main,vault=vault,hunt=hunt,exchange=exchange,marks=markBag})[page]
    fn(c,content,reason)
    if active and page=="main" then resume(c,active) end
end
function M.open(opt,game,page)
    if current then return end
    local st=GD.main.heroResources
    if page=="marks" or page=="abyss" then
        local open,hint,target=Q.seasonOpen(st,B.day(),page=="abyss" and "归墟深渊" or "铭印")
        if not open then
            if opt.onClose then opt.onClose() end
            Access.guide(hint,target)
            return
        end
    end
    if not Q.unlocked(st) then Access.guide(Q.lockHint(st),"battle");return end
    if page=="abyss" and require("page_loading").wait(opt.root,"归墟深渊",{},
        function() M.open(opt,game,page) end,nil,"abyss") then return end
    Skin.prefetch()
    local w,h=opt.sw/1.5,opt.sh/1.5
    local spare=math.max(0,h-1280)
    local bottom=math.min(spare,(opt.bottomInset or 0)/1.5)
    local top=math.min(spare-bottom,(opt.topInset or 0)/1.5)
    current={opt=opt,game=game,width=w,height=h,bottom=bottom,extra=spare-top-bottom,centerY=(top+h-bottom)/2,
        greed=page=="abyss" and opt.sourcePage=="greed"}
    -- 未完成的挑战由 draw 优先恢复原模式，不能用任务跳转覆盖。
    current.normal=opt.normalRift
    current.markHeight=math.max(1080,h-top-bottom)
    local source=opt.sourcePage
    if st.gear.rift and st.gear.rift.active then source=nil end
    if source=="exchange" then
        if not Q.seasonOpen(st,B.day()) then source=nil
        elseif opt.huntSelection then
            local s=opt.huntSelection
            current.loot,current.key,current.viewHunt=s.loot,s.key,s.viewHunt
        end
    end
    draw((source=="vault" or source=="hunt" or source=="exchange") and source or page or "main")
    if source=="riftShop" then shop(current)
    elseif source=="riftAuto" and current.autoPanel then current.autoPanel()
    elseif source=="ticket" then ticketSources(current) end
end
function M.menu(game,feedback)
    local rows={}
    local st=Save.read(GD.main)
    rows.arena=require("hero_arena").menu(st,GD.main.heroArena,B.day())
    rows.invasion=require("hero_invasion").menu(st,B.day())
    rows.crusade=require("hero_crusade").menu(st,B.day())
    local open,_,target,reason=Q.seasonOpen(st,B.day())
    rows.abyss=open and require("hero_abyss_ui").menu(st) or {locked=true,
        label=reason=="floor" and "器灵秘境普通"..Q.seasonFloor.."层" or target and "器灵秘境任务" or "暂未开放"}
    local packs=require("hero_config_pack")
    if open then packs.prefetch("abyss") end
    if not rows.arena.locked then packs.prefetch("arena") end
    local pasture=require("hero_pasture")
    if pasture.unlocked(st) then
        Skin.prefetch()
        local v=pasture.view(st,B.day())
        rows.pasture={label="扫荡次数 "..v.remaining.."/"..v.limit,empty=v.remaining==0,red=v.red}
    else rows.pasture={locked=true,label=select(2,pasture.lockHint(st))} end
    if Q.unlocked(st) then
        Skin.prefetch()
        local v=Q.view(st,B.day())
        rows.rift={label=View.describe(v.ticket).name.." "..v.amount,empty=v.amount==0}
    else rows.rift={locked=true,label=select(2,Q.lockHint(st))} end
    return {rows=rows,renderSlices=game.RenderPageSlices,feedback=feedback,onSelect=function(id)
        if rows[id] then game.OpenHeroDestination(id) end
    end}
end
return M
