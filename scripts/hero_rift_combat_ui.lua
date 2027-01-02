local UI=require("urhox-libs/UI")
local GEO=require("gameui_layout")
local D=require("hero_dialog")
local Skin=require("hero_rift_skin")
local Realm=require("hero_realm_skin")
local Blue=require("hero_scroll_skin")
local progressBar=require("hero_progress_bar")
local A=require("hero_attributes")
local cfg=require("hero_rift_config")
local Rules=require("battle_realtime_rules")
local View=require("hero_reward_view")
local put,part,rect=D.put,Skin.part,D.rect
local sky={139,215,244,255}
local mount=Realm.ornament
local M={}
-- 本条剩余生命从右向左扣减，露出下一条的颜色。
local invasionColors={0xA01EC0,0x2862B8,0x17A94E,0xBF6C1F,0xC0291E}
local function invasionBar(p,x,y,w,h)
    rect(p,x,y,w,h,{78,58,43,255},{211,160,81,255},15)
    w,h=w-8,h-7
    local layer,remaining,trail,rate=0,1,1,0
    local hasNext=false
    local function paint(ctx,box,ratio,color)
        if ratio<=0 then return end
        nvgSave(ctx)
        nvgIntersectScissor(ctx,0,0,w*ratio,h)
        box(0,0,w,h,8,color)
        nvgRestore(ctx)
    end
    mount(p,x,y,w,h,function(_,box,ctx)
        if hasNext then box(0,0,w,h,8,invasionColors[(layer+1)%5+1]) end
        if trail>remaining then paint(ctx,box,trail,0xD2B061) end
        paint(ctx,box,remaining,invasionColors[layer%5+1])
    end,"invasion_damage_bar")
    return function(broken,total,ratio,dt)
        hasNext=broken+1<total
        if broken>=total then
            remaining,trail,rate=0,0,0
            return
        end
        local hp=math.min(1,math.max(0,ratio))
        if layer~=broken or hp>remaining then
            layer,trail,rate=broken,hp,0
        elseif hp<remaining then
            rate=(trail-hp)/.2
        end
        remaining=hp
        trail=math.max(hp,trail-rate*dt)
    end
end
-- 破条计数以战斗回报为准。只复用六个落地宝箱，跨多条时错开起跳。
local function crusadeLoot(root,number)
    local icons=require("hero_icon")
    local slots,shown={},0
    return function(core,total,dt)
        local m=core.monsters[1]
        if total~=shown then
            number:SetText("×"..total)
            local x=(m._rtShownX or 600)+(m._lay and m._lay.w/2 or 150)
            local y=GEO.sceneTop+(m._rtShownY or 80)+(m._lay and m._lay.h or 450)
            local first=math.max(shown+1,total-5)
            for n=first,total do
                local i=(n-1)%6+1
                local slot=slots[i]
                if not slot then
                    local node=put(root,UI.Panel{pointerEvents="none"},0,0,64,64)
                    -- 光晕只照亮落点，避免多只箱子的光柱挡住人宠和伤害数字。
                    require("hero_loot_fx").play(node,"efx_box_main_yellow","animation",true,1.45,.24,4)
                    put(node,icons("rewards",121,84),32,32,56,56)
                    slot={node=node}
                    slots[i]=slot
                end
                slot.from,slot.floor=x,math.min(y+80+(i%2)*20,GEO.pageTop-88)
                slot.age=-(n-first)*.065
                slot.node:SetVisible(false)
            end
            shown=total
        end
        for i,s in ipairs(slots) do
            if s.age<.72 then
                s.age=s.age+dt
                if s.age>=0 then
                    s.node:SetVisible(true)
                    local t=math.min(1,s.age/.5)
                    local x=s.from+(320+i*96-s.from)*t
                    local bounce=math.sin(math.min(1,math.max(0,s.age-.5)/.22)*math.pi)*24
                    local y=s.floor-(1-t)*116-440*t*(1-t)-bounce
                    s.node:SetStyle{left=x-48,top=y-48}
                end
            end
        end
    end
end
local function clock(t)
    local n=math.max(0,math.ceil(t-1e-8))
    return string.format("%d:%02d",n//60,n%60)
end

local function portal(root,x,left,map)
    local ring=require("hero_rift_fx").door(root,x,left,map)
    D.word(root,map.name,x,339,210,47,32,D.white,"#462517")
    return ring
end

-- 只读取战斗对象。所有交互返回本次阻塞点的答复，不从 UI 指定胜负、出怪或奖励。
function M.new(c,req,opt)
    -- 战场与征战共用屏幕顶端原点。额外高度交给战场，操作区固定并避开底部安全区。
    local waves=opt.title~=nil
    local w,height=c.width,c.height
    -- 与征战 home_summary 共用上沿，底部安全区只延伸背景，不移动返回键。
    local fieldH=(GEO.pageTop+GEO.HOME_SUMMARY_OFFSET)/1.5
    local footerH=(GEO.PAGE_H+GEO.TABS_H-GEO.HOME_SUMMARY_OFFSET)/1.5
    local shift=(fieldH-700)/2
    local cover=put(c.root,UI.Panel{backgroundColor=sky,onClick=function()end},w/2,height/2,w,height)
    local root=put(cover,UI.Panel{id="rift_battle"},w/2,height/2,720,height)
    local function txt(parent,s,x,y,w,n,col)
        return D.word(parent,s,x,y,w,n*1.55,n*1.26,col or D.white,"#211725")
    end
    local h={root=root}
    local function caption(parent,s,x,y,w,n)
        return D.word(parent,s,x,y,w,n*1.55,n*1.26,D.ink,"#FFF4D9")
    end
    local function action(...)
        return Skin.press(c.opt,D.button(...))
    end
    local function hit(p,id,x,y,w,height,fn,visual)
        local node=put(p,UI.Panel{id="rift_"..id,onClick=function()
            if h.view and c.fighting and not c.mask then fn() end
        end},x,y,w,height)
        Skin.press(c.opt,node,visual)
    end
    local function bar(p,x,y,w,h,color)
        rect(p,x,y,w,h,{78,58,43,255},{211,160,81,255},15)
        local fill=rect(p,x,y,w-8,h-7,color,nil,12)
        return function(k)
            fill:SetVisible(k>0)
            if k>0 then fill:SetStyle{width=math.min(1,k)*(w-8)*1.5} end
        end
    end
    local top=waves and c.combatTop or M.safeTop(c)
    local function smallBanner(s)
        require("hero_realm_skin").titlePlate(root,s,360,top+33,324,31,48)
    end
    local floor=cfg.floors[req.floor]
    local glyph=opt.glyph
    -- 云海延伸到九宫框的透明上角。只放宽裁切，不移动战场原点或角色。
    local clipH=fieldH+12
    local host=put(root,UI.Panel{id="rift_field",overflow="hidden",pointerEvents="none"},360,clipH/2,720,clipH)
    local fieldRoot=put(host,UI.Panel{pointerEvents="none"},360,height/2,720,height)
    local field
    -- 门在预览骨架之后绘制会提前遮住金吒，单独放在其下方。
    local gateLayer=not waves and put(root,UI.Panel{pointerEvents="box-none"},360,fieldH/2,720,666)
    local hero=put(root,c.game.CreateCombatPreview("player"),360,532+shift,208,220)
    hero:SetVisible(false)
    rect(root,360,77+top/2,720,154+top,{255,253,230,34})
    smallBanner(waves and opt.title or ((floor.season==1 and "蚀梦秘境 · " or "器灵秘境 · ")..floor.name))
    local objective=caption(root,opt.objective or (waves and "限时击败全部守卫" or "正在恢复秘境"),360,top+76,410,22)
    local soul,progress
    if not opt.rival then
        local barY=top+118
        soul=opt.damageText and opt.prefix~="crusade" and invasionBar(root,340,barY,396,30)
            or bar(root,340,barY,396,30,{50,177,174,255})
        progress=D.progressText(txt(root,"",340,barY,310,18))
    end
    if not waves then glyph(root,14,542,top+114,60) end
    local timer=caption(root,"",opt.rival and 360 or 83,top+116,100,25)
    local crusade=opt.prefix=="crusade"
    local bagX=crusade and 589 or 655
    local bag=Skin.face(root,bagX,top+(crusade and 114 or 87),66,66)
    part(bag,"cinnabar",33,33)
    put(bag,require("hero_icon")("rewards",121,87),33,33,58,58)
    local number=txt(root,crusade and "×0" or "",crusade and 658 or bagX,top+122,80,19)
    local loot=crusade and crusadeLoot(root,number)
    if not waves then
        rect(root,666,top+211,87,63,{255,246,217,200},{205,156,85,225},11)
        glyph(root,21,670.5,top+199,34)
    elseif not crusade then bag:SetVisible(false);number:SetVisible(false) end
    local clue=not waves and caption(root,"暂无线索",666,top+228,84,17)
    local status=caption(root,"",311,waves and 192 or top+192,538,19)
    local traits=(not waves or opt.prefix=="abyss" or opt.prefix=="invasion") and caption(root,"",340,top+158,570,19)
    local lastTraits=""
    local threshold,marker
    if opt.prefix=="abyss" then
        threshold=rect(root,146+388*.2,top+118,3,24,{255,206,72,255})
        threshold:SetVisible(false)
        marker=txt(root,"仪式目标",360,0,108,18,{255,223,101,255})
        marker:SetVisible(false)
    end
    local footer=put(root,UI.Panel{id="rift_battle_footer",pointerEvents="box-none"},
        360,fieldH+footerH/2,720,footerH)
    -- qc_bg_02 两侧各有 1 像素透明边，下缘圆角延伸至安全区外。
    local frameH=height-fieldH+12
    Blue.art(footer,"qc_bg_02",360,frameH/2,722,frameH)
    Blue.art(footer,"js_bg_02",360,85,690,142)
    local looks=c.st and c.st.gear and require("hero_profile").view(c.st.gear)
    require("hero_profile_art").avatar(footer,83,81,112,looks and looks.mask.wear or 0,looks and looks.frame.wear or 0)
    D.word(footer,"金吒",180,43,95,43,32,"#21456C")
    local stats=D.word(footer,opt.playerLabel or "",439,43,408,42,27,"#244D79",nil,"right")
    local function gauge(y,h,color)
        return progressBar(footer,396,y,494,h,0,nil,color),
            D.progressText(D.word(footer,"",396,y,450,35,22,"#FFFFFF","#173653"))
    end
    local life,hp=gauge(88,30,"#D94F4D")
    local energy,mp=gauge(126,25,"#258FCE")
    Blue.art(footer,"bb_bg_01",360,328,690,312)
    Blue.art(footer,"df_ys_16",360,218,318,45)
    D.word(footer,"出战神通",360,218,300,42,30,"#FFFFFF","#365E87")
    local slots={}
    local actor=opt.actor or not waves and c.v.r and c.v.r.active and c.v.r.active.actor or c.st
    for i=1,5 do
        local id=actor.skills and actor.skills.active[tostring(i)]
        local skill=id and require("hero_skill").byId[id]
        local x=110+(i-1)*125
        local frame=40+({1,2,3,4,1})[i]
        glyph(footer,frame,x,306,113)
        if skill then glyph(footer,skill.icon,x,306,80) end
        local veil=glyph(footer,frame,x,306,113,{0,0,0,145})
        slots[i]={veil=veil,cd=txt(footer,skill and "" or "空",x,306,80,30),skill=skill}
    end
    local pauseBtn=Skin.face(footer,360,420,158,72)
    Blue.actionFace(pauseBtn,79,36,153,57,true)
    Blue.actionLabel(pauseBtn,"暂停",79,35,130,42,31,true)
    local navY=footerH-49
    local doors,rows,dropCount=nil,{},-1
    local speedBtn,speed
    function h:playbackSpeed()
        c.game.CheckSpeedExpiry()
        local selected=c.game.SelectedBattleSpeed()
        if selected~=self.speed then
            self.speed=selected
            speed:SetText(string.format("×%g",selected))
        end
        return Rules.entryPlaybackSpeed(self.view and self.view.rt,selected)
    end
    local function setSpeed()
        local rate=h:playbackSpeed()
        if field then field:setSpeed((c.mask or h.prompt) and 0 or rate) end
    end
    local function finishAnswer(value)
        h.answer=value
        opt.dismiss()
        if doors then doors:Destroy();doors=nil end
    end
    local function respond(value)
        if h.answer~=nil or not h.prompt or h.entering or c.mask and h.prompt=="door" then return end
        if h.prompt~="door" then finishAnswer(value);return end
        local gate=doors and doors.targets[value]
        if not gate then return end
        -- 手选与托管共用同一段入门动画。暂停时冻结，走完才把房间 ID 交给战斗协程。
        h.entering=true
        local anim=require("gamedata").cfg.monsters.spine.animPlayer
        local left=gate.x<360
        hero:SetStyle{flipX=left}
        hero:SetAnimation(anim.move,true)
        objective:SetText("进入"..gate.name)
        local elapsed=0
        function doors:Update(dt)
            if c.mask then return end
            elapsed=elapsed+math.min(dt,.08)
            local run=math.min(1,elapsed/.55)
            local pull=math.max(0,math.min(1,(elapsed-.48)/.31))
            local fade=pull*pull*(3-2*pull)
            local scale=1-.93*fade
            -- 预览包围盒含长剑，左右翻转时用躯干对齐原站位。
            local x=394+(gate.x-394)*run+(left and 34 or -34)*scale
            local y=532+shift-46*fade-11*math.sin(math.pi*run)
            hero:SetStyle{left=(x-104*scale)*1.5,top=(y-110*scale)*1.5,
                width=312*scale,height=330*scale}
            gate.node:absorb(pull)
            if pull>=1 then hero:SetVisible(false) end
            if elapsed>=.93 then
                self.Update=nil
                hero:SetStyle{left=384,top=(422+shift)*1.5,width=312,height=330,flipX=false}
                hero:SetAnimation(anim.idle,true)
                h.entering=nil
                finishAnswer(value)
            end
        end
    end
    local function pause()
        if waves then
            local p=opt.modal("战斗暂停",292)
            D.word(p,opt.quitHint or "退出本次挑战将不获得奖励",323,109,540,50,28,D.ink)
            action(p,opt.prefix.."_quit","退出挑战",213,210,true,opt.abandon)
            action(p,opt.prefix.."_continue","继续战斗",433,210,false,opt.dismiss)
            return
        end
        local p=opt.modal("战斗暂停",408)
        D.word(p,"免费复活剩余 "..(cfg.season[1].revives-h.view.report.revived).." 次",323,109,540,50,28,D.ink)
        action(p,"rift_continue","继续战斗",323,194,false,opt.dismiss)
        action(p,"rift_leave","保留离开",215,306,true,opt.leave)
        action(p,"rift_quit","放弃本局",431,306,true,opt.abandon)
    end
    if req.autoPlan then
        local stop=Skin.face(footer,584,navY,196,64)
        Blue.actionFace(stop,98,32,190,60,true)
        Blue.actionLabel(stop,"停止自动",98,31,161,43,28,true)
        local count=D.word(footer,"自动挑战中  ·  剩余 "..(req.autoPlan.budget//req.count).." 局",
            297,navY,350,42,27,"#244D79")
        local hitArea=put(footer,UI.Panel{id="rift_auto_stop",onClick=function()
            if not req.autoPlan or c.mask or not c.fighting then return end
            local p=opt.modal("停止自动挑战",298)
            D.word(p,"停止后由你接手本局，剩余激活时间保留",323,120,580,56,27,D.ink)
            action(p,"rift_auto_keep","继续自动",215,215,true,opt.dismiss)
            action(p,"rift_auto_manual","停止自动",431,215,false,function()
                h.stopAuto()
                opt.dismiss()
            end)
        end},584,navY,196,74)
        Skin.press(c.opt,hitArea,stop)
        function h.stopAuto()
            req.autoPlan=nil
            count:SetVisible(false)
            hitArea:SetVisible(false)
            stop:SetVisible(false)
        end
    end
    hit(footer,"pause",360,420,157,72,pause,pauseBtn)
    require("hero_fullscreen").back(cover,c.opt,"rift_battle_back",function()
        if h.view and c.fighting and not c.mask then pause() end
    end,fieldH+navY)
    speedBtn,speed=c.game.CreateBattleSpeedButton("rift_speed",function()
        if not h.view or not c.fighting or c.mask then return end
        c.game.OnSpeedBtn()
        setSpeed()
    end)
    setSpeed()
    root:AddChild(speedBtn)
    if not waves then hit(root,"bag",655,top+88,106,110,function()
        local p=opt.modal("局内背包",596)
        local grid=opt.scroll(p,323,306,570,368,math.max(368,math.ceil(#rows/5)*113))
        for i,row in ipairs(rows) do
            D.reward(c.opt.root,grid,{itemId=row.id,count=row.amount},59+(i-1)%5*113,58+(i-1)//5*113,96,nil,"rift_loot_"..i)
        end
        if #rows==0 then D.word(p,"尚未获得物品",323,280,520,50,28,D.ink) end
        D.word(p,"通关后结算，战败或放弃不保留",323,530,560,50,26,D.ink)
    end,bag) end
    local function ask(kind,v)
        local title,message,yes,no
        if kind=="dead" then
            title,message="金吒战败","原地满血复活，剩余 "..(cfg.season[1].revives-v.report.revived).." 次"
            yes,no="免费复活","结束挑战"
        elseif kind=="chest" then
            title,message,yes="诅咒宝箱","限时清剿完成，开启后放入局内背包","开启"
        else
            local e=cfg.altars[v.map.effect]
            title=e and e.name or v.map.name
            local label=({[5]="防御",[68]="暴击",[42]="急速",[6]="生命",[94]="灵韵"})[e and e.attr]
            message=e and (e.amount>0 and (label.."提升 "..e.amount//100 .."%")
                or ("回满"..label.."，每秒恢复 "..e.restore//100 .."%")).."，持续 "..e.ms//1000 .." 秒" or "机关灵力已散"
            yes=e and "激活" or "查看"
        end
        local p=opt.modal(title,335,function() respond(0) end)
        D.word(p,message,323,138,590,55,27,D.ink)
        action(p,"rift_skip",no or "跳过",213,240,true,function() respond(0) end)
        action(p,"rift_accept",yes,433,240,false,function() respond(1) end)
    end
    function h:refresh(kind,v,elapsed)
        if kind=="loading" then return end
        self.view=v
        local core,r=v.core,v.report
        local p=core.player
        local fighting=kind=="frame" or kind=="dead"
        field=field or c.game.AttachRealtimeField(fieldRoot,v.rt)
        field:showUnits(fighting)
        hero:SetVisible(not fighting)
        if fighting then
            field:sync(self:playbackSpeed())
        end
        local objectiveText=v.hunt and ("狩猎 · "..v.hunt.name) or not v.map and "击败秘境守卫" or v.map.name.." · 消灭守卫的手下"
        if kind=="door" then objectiveText="选择下一间秘境" end
        objective:SetText(opt.objective or (waves and (core.waveType=="boss" and "金光仙现身" or "限时击败全部守卫") or objectiveText))
        timer:SetText(clock(math.min(opt.seconds or math.huge,v.stop-core.time)))
        if opt.rival then
            objective:SetText(opt.rival.." · "..r.status)
        elseif opt.guard then
            local m=core.monsters[1]
            soul(m.hp/m.maxHp)
            progress:SetText(math.ceil(m.hp).." / "..math.ceil(m.maxHp))
            objective:SetText(opt.guard.." · "..r.status)
        elseif opt.damageText then
            local m=core.monsters[1]
            if crusade then soul(1-m.hp/m.maxHp) else soul(r.boxes,r.total,m.hp/m.maxHp,elapsed) end
            if core.crusade then
                loot(core,r.boxes,elapsed)
                progress:SetText("累计伤害  "..opt.damageText(r.damage))
            elseif core.invasion then
                local s=core.invasion
                local box=require("hero_invasion").chest(v.floor,s.layer)
                progress:SetText("第 "..s.layer.." 层 · "..box.." · 已得 "..r.boxes)
            else
                progress:SetText("第 "..math.min(r.total,r.boxes+1).." 条   ·   宝箱 "..r.boxes)
            end
        elseif core.abyss and core.abyss.boss then
            local a=core.abyss
            if opt.endless then objective:SetText("无尽挑战 · 第 "..r.wave.." 波") end
            local ratio=math.max(0,a.boss.hp/a.boss.maxHp)
            soul(ratio)
            progress:SetText(("首领生命 %.1f%%"):format(ratio*100))
            threshold:SetVisible(a.trial==70201 and not a.done)
            local m=a.target
            if m and m.alive and not a.done and m._renderHpLeft and m._hpDisplayWidth then
                local x=m._renderHpLeft+m._hpDisplayWidth/2
                local y=GEO.sceneTop+m._renderHpTop-46
                marker:SetStyle{left=math.max(85,math.min(995,x))-marker.props.width/2,top=math.max((top+174)*1.5,y)}
                marker:SetVisible(true)
            else marker:SetVisible(false) end
        elseif waves then
            soul(v.index/r.total)
            progress:SetText("第 "..v.index.." / "..r.total.." 波")
        else
            soul(r.souls/floor.souls)
            progress:SetText("魂力  "..r.souls.." / "..floor.souls)
            clue:SetText(v.hunt and "狩猎中" or "暂无线索")
        end
        if traits then
            local label=""
            if core.invasion then
                label="本层 "..core.invasion.label.."    下层 "..core.invasion.nextLabel
            elseif core.abyss then
                label=core.abyss.label or ""
            elseif kind=="frame" then
                for _,enemy in ipairs(core.monsters) do
                    local a=enemy.alive and enemy.riftAffix
                    if a and a.label then
                        if not core.riftGuard or enemy.tier=="boss" then label=a.label;break end
                        if label=="" then label=a.label end
                    end
                end
            end
            if lastTraits~=label then traits:SetText(label);lastTraits=label end
        end
        local buffs={}
        for id,b in pairs(v.effects) do buffs[#buffs+1]=cfg.altars[id].name.." "..math.ceil(b.untilTime-core.time).."秒" end
        if core.crusade then
            local s=core.crusade
            status:SetText(s.fxAt and core.time*1000-s.fxAt<1300 and s.skill or "")
        else
            status:SetText(core.invasion and core.invasion:status(opt.damageText) or table.concat(buffs,"   "))
        end
        if v.map and v.map.kind==12 and kind~="door" then
            local left=v.map.seconds-core.time+v.room.start
            status:SetText(left>0 and "诅咒宝箱  "..clock(left) or "宝箱已超时")
        end
        stats:SetText(opt.playerLabel or core.crusade and ("已击破 "..r.boxes.." 层") or opt.damageText and ("累计伤害  "..opt.damageText(r.damage)) or
            (waves and opt.label or "第 "..v.index.." 房").."   ·   已击败 "..r.kills)
        life(p.hp/p.maxHp)
        hp:SetText(math.floor(p.hp).." / "..math.floor(p.maxHp))
        local art=core.heroGear.art
        local max=A.get(core.run.riftPanel,94)
        local value=art and art.energy or 0
        energy(max>0 and value/max or 0)
        mp:SetText(math.floor(value).." / "..math.floor(max))
        for i,s in ipairs(slots) do
            if s.skill then
                local cd=math.ceil(math.max(0,art and (art.untilTime[s.skill.id] or 0)-core.time or 0))
                s.veil:SetVisible(cd>0)
                s.cd:SetText(cd>0 and tostring(cd) or "")
            end
        end
        if not waves and #r.drops~=dropCount then
            dropCount=#r.drops
            rows=dropCount==0 and {} or View.riftRows(v.bag(r.drops))
            number:SetText(tostring(#rows))
        end
        if kind=="door" then
            doors=put(gateLayer,UI.Panel{id="rift_gates",pointerEvents="box-none"},360,333,720,666)
            doors.targets={}
            for i,map in ipairs({v.left,v.right}) do
                local x=i==1 and 142 or 578
                local ring=portal(doors,x,i==1,map)
                doors.targets[map.id]={node=ring,x=x,name=map.name}
                hit(doors,"door"..i,x,469,226,314,function() respond(map.id) end,ring)
            end
        elseif kind~="frame" then ask(kind,v) end
        setSpeed()
    end
    h.respond=respond
    h.setSpeed=setSpeed
    return h
end
function M.safeTop(c)
    local ok,ins=pcall(UI.GetSafeAreaInsets)
    local system=ok and ins and ins.top or c.opt.topInset or 0
    local menu=c.game.NativeMenuBottom()
    local top=math.ceil(math.max(system,menu)/1.5)
    -- 部分模拟器的宿主胶囊不在游戏视口 API 内，按实测长屏预留。
    if menu==0 then top=math.max(top,math.min(120,math.max(0,c.height-1280))) end
    local cutout=c.game.IsCutoutScreenLayout()
    if cutout then top=math.max(top,120) end
    -- 战斗页右上没有关闭键，标题组收窄至胶囊左侧，只需给中间的挖孔留空。
    return top,math.max(math.ceil(system/1.5),cutout and 72 or math.min(top,48))
end
-- 牧场和归墟共用限时逐波战斗。结算、退出和失败分别回交各自的入口。
function M.runWaves(c,req,opt)
    c.fighting=true
    c.safeTop,c.combatTop=M.safeTop(c)
    opt.glyph=Skin.glyph
    local hud=M.new(c,req,opt)
    local thread=coroutine.create(function()return opt.fight(coroutine.yield)end)
    local budget=0
    function hud.root:Update(dt)
        if not c.fighting or not opt.valid() then self.Update=nil;return end
        if c.mask then hud.setSpeed();return end
        budget=math.min(.2,budget+dt*hud:playbackSpeed())
        if budget<1/30 then hud.setSpeed();return end
        local ok,kind,view
        local elapsed=0
        repeat
            budget=budget-1/30
            elapsed=elapsed+1/30
            ok,kind,view=coroutine.resume(thread)
            if not ok or coroutine.status(thread)=="dead" then
                self.Update=nil
                c.fighting=false
                if not ok then opt.fail(kind);return end
                if not kind then
                    if opt.defeat then opt.defeat(view);return end
                    opt.abandon()
                    local p=opt.modal(view.reason=="超时" and "挑战超时" or "挑战失败",288)
                    D.word(p,"第 "..(view.wave or #view.rooms).." 波 · 共击败 "..view.kills.." 名守卫",323,102,550,52,30,D.ink)
                    Skin.press(c.opt,D.button(p,opt.prefix.."_return","返回"..opt.label,323,207,true,opt.dismiss))
                else req.result=kind;opt.commit(req) end
                return
            end
        until budget<1/30
        hud:refresh(kind,view,elapsed)
    end
end
return M
