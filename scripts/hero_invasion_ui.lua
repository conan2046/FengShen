-- 历练 · 天魔入侵。页面只提交战斗凭据，奖励与次数由资源事务统一处理。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local B=require("hero_gear_battle")
local Rank=require("hero_invasion_rank")
local Save=require("hero_resource_save")
local Q=require("hero_invasion")
local D=require("hero_dialog")
local Skin=require("hero_rift_skin")
local Realm=require("hero_realm_skin")
local Reward=require("hero_reward_ui")
local View=require("hero_reward_view")
local Combat=require("hero_rift_combat_ui")
local Fullscreen=require("hero_fullscreen")
local bounds=require("spine_bounds")
local rule=Q.cfg
local rewardHeight=230
local put=D.put
local gold,red,green={255,223,126,255},{255,171,135,255},{173,239,127,255}
local M={}
local c,draw
local function label(p,s,x,y,w,n,color,edge)
    return put(p,D.label(s,n*1.2,color,edge),x,y,w,n*1.55)
end
local function tap(p,id,x,y,w,h,fn,face)
    local owner,root=c,c.root
    local node=put(p,UI.Panel{id="invasion_"..id,onClick=function()
        if c==owner and c.root==root and not c.busy and not c.mask and not c.fighting then fn() end
    end},x,y,w,h)
    return Skin.press(c.opt,node,face)
end
local function dismiss()
    if c and c.mask then c.mask:Destroy();c.mask=nil end
end
local function shade()
    dismiss()
    local w,height=c.width,c.height
    c.mask=put(c.root,UI.Panel{backgroundColor={10,9,15,180},onClick=dismiss},w/2,height/2,w,height)
    return c.mask
end
local function modal(title,h)
    local panel=D.card(shade(),c.width/2,c.centerY,646,h,c.opt)
    Realm.heading(panel,title,"invasion_cancel",dismiss,c.opt.bindPressFeedback)
    return panel
end
function M.active() return c~=nil end
function M.close()
    if not c then return end
    local old=c
    c=nil
    old.root:Destroy()
    old.game.RefreshTasks()
    old.game.RefreshHeroHome()
end
local function back()
    local game,sourceBack=c.game,c.opt.sourceBack
    M.close()
    if sourceBack then sourceBack() else game.OpenHeroDestination("adventure") end
end

local function fmt(n)
    if n<100000000 then return GD.fmtNum(n) end
    return require("hero_power").format(tostring(n))
end
local function lines(title,rows)
    require("hero_help_ui").show(c.opt,646,function(h)return modal(title,h)end,{{false,table.unpack(rows)}},{floating=true})
end
local function help()
    require("hero_help_ui").show(c.opt,646,function(h)return modal("天魔入侵说明",h)end,{
        {"挑战首领","左右滑动选择首领，达到对应等级即可挑战。",
            "每天共用 "..rule.free.." 次挑战，首战获奖后可看视频。每次完整观看增加 1 次，每天最多 "..rule.extra.." 次。",
            "限时 "..rule.seconds.." 秒，每破一条血获得一个宝箱，首领变强。"},
        {"看招破招","点首领查看技能和每层词缀，每条血为一层。两次常招后，绝招蓄力 2 秒。",
            "蓄力内打够目标伤害，绝招基础伤害减半，取消追加效果。随后 3 秒对首领的伤害提高 20%。"},
        {"结算与快速挑战","阵亡、超时或击破全部血条时结算。未破条或主动退出不扣次数。",
            "每箱独立有 20% 概率获得常规宝石，12 个部位机会相同。每 5 层、第 43 层及末层另有首破奖励。点随机宝石查看。",
            "首战获奖后，可按该首领今日最高伤害快速挑战，消耗 1 次挑战次数，奖励重新抽取。"},
        {"排名与每日奖励","排行榜显示所有首领的历史最高单次伤害。",
            "每日按单次破条最高档结算，次日领取一次。","零点刷新，未领的昨日奖励过期。"}
    },{floating=true})
end
local function fail(reason)
    draw()
    c.opt.notify((tostring(reason):gsub("^.-:%d+: ","")),"warning")
end
local function commit(req)
    c.busy=true
    local ok,receipt=B.change(req)
    if not ok then fail(receipt);return end
    draw()
    c.game.RefreshTasks()
    c.game.RefreshHeroHome()
    if receipt.added then c.opt.notify("已增加 1 次挑战","success")
    elseif receipt.boxes==0 then c.opt.notify("伤害 "..fmt(receipt.damage).."，未击破血条，不扣次数")
    elseif receipt.grants then
        local heading
        if receipt.boxes then
            Rank.upload(c.v)
            heading="宝箱"..receipt.boxes.." · 今日最高"..receipt.bestBars.."层"
            if receipt.firstCount>0 then heading=heading.." · 首破+"..receipt.firstCount end
        end
        Reward.enqueue(c.opt.root,true,receipt,false,heading)
    end
end
local function sweep()
    local v=c.v
    if not v.sweep then c.opt.notify("今日挑战次数不足");return end
    local req=Q.request(v,"sweep")
    local p=modal("快速挑战",335)
    D.word(p,v.choice.name.." · 今日最高伤害 "..fmt(v.damage),323,112,548,46,31,D.ink)
    D.word(p,"消耗 1 次挑战，开启 "..v.boxes.." 个宝箱",323,172,548,46,30,D.ink)
    Skin.press(c.opt,D.button(p,"invasion_no","取消",214,249,true,dismiss))
    local mask=c.mask
    Skin.press(c.opt,D.button(p,"invasion_yes","确定",432,249,false,function()
        if c and c.mask==mask and not c.busy then dismiss();commit(req) end
    end))
end
local function watch()
    local owner,v=c,c.v
    if not v.video then return end
    local req=Q.request(v,"video")
    local done=false
    c.busy=true
    c.game.gameShowAd(function(ok)
        if done or c~=owner or c.v~=v then return end
        done=true
        c.busy=false
        if ok~=true then c.opt.notify("视频未完整播放，未增加次数");return end
        req.success=true
        commit(req)
    end,"invasion_ticket")
end
local function challenge()
    local owner,v=c,c.v
    if v.left<1 then c.opt.notify("今日挑战次数不足");return end
    Combat.runWaves(c,Q.request(v,"fight"),{
        prefix="invasion",label="天魔入侵",title="天魔入侵",damageText=fmt,
        objective=v.choice.name.." · 击破血条得宝箱",
        modal=modal,dismiss=dismiss,abandon=draw,fail=fail,commit=commit,
        valid=function()return c==owner and c.v==v end,
        fight=function(play)return Q.fight(owner.st,v,play,GD.main.pets)end,
    })
end

local function ranking()
    local owner,v=c,c.v
    local best=Rank.best(v)
    local h=942
    local mask=shade()
    local Board=require("hero_rank_ui")
    local p,body,status,empty=Board.list(mask,c.width/2,c.centerY,c.opt,{
        title="历史排行榜",metric="历史最高伤害",height=h,closeId="invasion_cancel",close=dismiss,
        note="所有首领的历史最高单次伤害，跨日保留"})
    local function valid()return c==owner and c.mask==mask and c.v==v end
    local finished=false
    local function show(rows)
        if not valid() or finished then return end
        finished=true
        local localOnly=not rows
        if localOnly then rows=best>0 and {{self=true,layer=best,name=GD.TXT("me")}} or {} end
        c.game.RenderRiftRank(body,rows,localOnly)
        if localOnly then
            if best==0 then empty("暂无历史战绩") end
            status:SetVisible(false)
            label(p,"离线，仅显示本人历史最高",244,h-155,376,21,Board.ink)
            Skin.press(c.opt,D.button(p,"invasion_retry","刷新",500,h-155,false,function()
                if valid() then ranking() end
            end,true))
            return
        end
        if #rows==0 then empty("暂无排名记录") end
        local mine="未进前 50 名"
        for i,r in ipairs(rows) do if r.self then mine="第 "..i.." 名" end end
        status:SetText(mine.."   ·   历史最高 "..fmt(best))
    end
    local elapsed=0
    local timer=put(p,UI.Panel{pointerEvents="none"},1,1,1,1)
    function timer:Update(dt)
        elapsed=elapsed+dt
        if finished or elapsed>=6 then self.Update=nil;show(nil) end
    end
    Rank.list(v,show)
end

local function personal()
    local owner,v=c,c.v
    local mask=shade()
    local panel=require("hero_scroll_skin").titledCard(mask,c.width/2,c.centerY,646,1020,nil,
        "个人奖励","invasion_cancel",dismiss,56,c.opt.bindPressFeedback)
    require("hero_personal_reward_ui")(c,panel,function()
        if c~=owner or c.mask~=mask or c.v~=v or c.busy or not v.claimable then return end
        commit(Q.request(v,"personal"))
        if c==owner and not c.mask then personal() end
    end)
end

local function selector(p,y)
    local step,width=138,548
    local max=(#rule.bosses*step-width)*1.5
    D.rect(p,360,(y+c.height)/2,720,c.height-y,{29,20,28,255})
    D.rect(p,360,y+1,720,2,{121,80,57,255})
    local sc=put(p,UI.ScrollView{id="invasion_strip",scrollX=true,scrollY=false,
        bounces=false,showScrollbar=false},378,y+98,width,188)
    c.opt.setupScroll(sc)
    local grid=UI.Panel{width=#rule.bosses*step*1.5,height=188*1.5,flexShrink=0,pointerEvents="box-none"}
    sc:AddChild(grid)
    local offset=c.offset
    for i,b in ipairs(rule.bosses) do
        local x=(i-.5)*step
        local chosen,locked=c.v.boss==b.id,b.level>c.st.actor.level
        if chosen then
            local start=(i-1)*step*1.5
            offset=math.max(0,math.min(max,math.min(start,math.max(offset or start,(i*step-width)*1.5))))
            D.rect(grid,x,78,128,128,{181,114,55,255},{254,233,177,255},14)
        end
        D.rect(grid,x,78,116,116,chosen and {170,106,64,255} or {102,64,59,255},{175,124,85,255},10)
        put(grid,UI.Panel{backgroundImage="image/monster_atlas_spine/icon/"..b.icon..".png",
            backgroundFit="contain",pointerEvents="none"},x,78,112,112)
        if locked then
            D.rect(grid,x,78,114,114,{16,13,23,166},nil,9)
            Skin.glyph(grid,35,x,78,44)
        end
        label(grid,b.level.."级",x,167,124,23,chosen and gold or locked and {191,167,145,255} or D.white,"#391f25")
        tap(grid,"boss_"..b.level,x,96,step-4,184,function()
            if not chosen then c.offset=sc:GetScroll();c.selected=b.id;draw() end
        end)
    end
    local arrows={}
    for _,d in ipairs({-1,1}) do
        local x=d<0 and 33 or 687
        local face=Skin.face(p,x,y+82,48,64)
        arrows[d]=face
        Realm.ornament(face,24,32,44,60,function(path)
            path({22-d*12,6,22+d*13,30,22-d*12,54,22-d*5,30},0xeab96a,0x7e4527,2)
        end)
        tap(p,d<0 and "prev" or "next",x,y+82,64,82,function()
            sc:SetScroll(math.max(0,math.min(max,sc:GetScroll()+d*step*3*1.5)),0)
        end,face)
    end
    sc.props.onScroll=function(_,x)
        arrows[-1]:SetStyle{opacity=x>0 and 1 or .28}
        arrows[1]:SetStyle{opacity=x<max and 1 or .28}
    end
    sc:SetScrollDirect(offset or 0,0)
end

local function preview(p,top)
    local b=c.v.choice
    local lo,hi=b.grades[1],b.grades[#b.grades]
    local y=top+rewardHeight/2
    local titleY=y-77
    Skin.part(p,"paper",360,y,652,rewardHeight)
    label(p,"奖励预览",360,titleY,290,25,D.ink)
    for _,d in ipairs({-1,1}) do
        D.rect(p,360+d*147,titleY,136,2,{183,141,86,255})
    end
    for i,id in ipairs({Q.pool()[1][hi],105,106,107,103}) do
        local x=124+(i-1)*118
        local row=View.describe(id)
        local cell=put(p,UI.Panel{borderColor=row.border,borderWidth=4,borderRadius=10,
            backgroundColor=row.base,pointerEvents="none"},x,y-3,86,86)
        D.icon(cell,id,41,i==1 and 48 or 41,i==1 and 60 or 72,86)
        if i==1 then label(cell,hi.."级",41,11,80,17,D.white,"#391f25") end
        label(p,i==1 and "随机宝石" or row.name,x,y+71,114,21,D.ink)
        tap(p,"reward_"..i,x,y-3,99,100,function()
            if i==1 then
                local rows={"每箱独立抽取，20% 概率获得 1 颗。12 个部位机会相同，直接放入行囊。"}
                local weights={}
                for j,l in ipairs(b.grades) do weights[j]=l.."级 "..b.weights[j].."%" end
                rows[#rows+1]="抽中后，各级占比为 "..table.concat(weights,"、").."。"
                local best=c.v.p.first and c.v.p.first[tostring(b.id)] or 0
                rows[#rows+1]="额外首破奖励每档仅发一次，已结算至第 "..best.." 层。旧战绩随下一次有效结算补发。"
                for _,n in ipairs({5,10,43,50,#rule.tiers[b.template]}) do
                    local name,level=Q.chest(b,n)
                    local range=({[5]="尾数 5",[10]="尾数 0（不含更高档箱）",[50]="50、100、150 层"})[n]
                    rows[#rows+1]=name.." · "..(range or "第 "..n.." 层").."，首破另得 "..level.." 级宝石 1 颗。"
                end
                lines("随机宝石与首破奖励",rows)
            else require("hero_item_access_ui").detail(c.opt.root,id,cell) end
        end,cell)
    end
end

local function action(p,id,x,y,title,isGold,fn)
    local face=Skin.face(p,x,y,190,72)
    local caption=label(face,title,95,35,161,29,D.ink)
    require("equipment_detail_ui").StyleActionButton(face,caption,isGold,c.opt.renderSlices)
    if c.v.left==0 then face:SetStyle{opacity=.55} end
    tap(p,id,x,y,190,80,fn,face)
end

local function header(p,y)
    Realm.titlePlate(p,"天魔入侵",360,y)
    local info=Skin.face(p,62,y,48,50)
    D.symbol(info,"help",24,25,48)
    tap(p,"help",62,y,72,72,help,info)
    -- 仅右列避让胶囊，首个热区上沿至少留 12 像素。
    local rankY=math.max(220,c.safeTop+59)
    local giftY=rankY+106
    local face=Skin.face(p,635,rankY,102,93)
    require("hero_entry_icons").rank(face,51,34,62)
    Fullscreen.text(face,"排行榜",51,77,108,32,24,D.ink)
    tap(p,"rank",635,rankY,102,93,ranking,face)
    local gift=Skin.face(p,635,giftY,102,93)
    put(gift,require("hero_icon")("rewards",121,99),51,33,66,66)
    Fullscreen.text(gift,"个人奖励",51,77,108,32,24,D.ink)
    if c.v.claimable then
        require("hero_auto_fx").diamond(gift,81,12,"invasion_personal_red")
    end
    tap(p,"personal",635,giftY,102,93,personal,gift)
    return giftY+54
end

-- 与 gameui_actors 的包围盒变换一致。武器和飘带可能偏在一侧，按根点落脚。
local function placeBoss(p,b,top,feet,buttonsBottom)
    local model=c.game.CreateCombatPreview("boss",1,1,1,b.spine)
    local box=bounds[b.spine]
    if not box then
        put(p,model,360,(top+feet)/2,540,feet-top)
        return
    end
    local root=model.props.flipX and 1-box.rootFrac or box.rootFrac
    local left,right=box.w*root,box.w*(1-root)
    local above=box.h+box.y
    -- 宽模型可在按钮下方展开，和右列同高时留出横向间隔。
    local scale=math.min((feet-top)/above,470/box.h,310/math.max(left,right),
        math.max(212/right,(feet-buttonsBottom)/above))
    put(p,model,360+(right-left)*scale/2,feet-(above-box.h/2)*scale,box.w*scale,box.h*scale)
end

draw=function()
    if c.root then c.root:Destroy() end
    c.mask,c.fighting,c.busy=nil,false,false
    local day=B.day()
    c.st=Save.read(GD.main)
    c.v=Q.view(c.st,day,c.selected)
    local v,w,h=c.v,c.width,c.height
    c.selected=v.boss
    local root=put(c.opt.root,UI.Panel{id="invasion_page",zIndex=580,coversScreen=true,onClick=function()end,
        backgroundColor={43,28,34,255}},w/2,h/2,w,h)
    c.root=root
    local p=put(root,UI.Panel{pointerEvents="box-none"},w/2,h/2,720,h)
    c.safeTop,c.titleTop=Combat.safeTop(c)
    local y=math.max(84,c.titleTop+36)
    -- 返回热区高 78，上下各留 7。列表和操作区从安全区底边向上排列。
    local backY=h-c.bottom-46
    local stripTop=backY-46-193
    local line=stripTop-61
    local rewardBottom=line-163
    local rewardTop=rewardBottom-rewardHeight
    -- 原图台心在 (360,464)，只伸缩日轮和石台之间的云山。
    local feet=rewardTop-77
    local artH=feet+(720-464)
    local art=put(p,UI.Panel{pointerEvents="none"},360,artH/2,720,artH)
    Fullscreen.mount(art):SetStyle{backgroundSlice={225,16,300,16}}
    put(p,UI.Panel{backgroundGradient={type="linear",direction="to-bottom",from={43,28,34,0},
        to={43,28,34,255}},pointerEvents="none"},360,artH-119,720,242)
    local buttonsBottom=header(p,y)
    local b=v.choice
    local nameY=math.max(185,y+77)
    label(p,b.name,360,nameY,360,36,{168,51,37,255},"#fff4d8")
    local top,last=nameY+41,feet+15
    placeBoss(p,b,top,feet,buttonsBottom)
    tap(p,"attributes",360,(top+last)/2,390,last-top,function()
        local tiers=rule.tiers[b.template]
        local k=rule.skills[b.id]
        local info={"首领与招式",b.level.." 级解锁，共 "..#tiers.." 层，首层生命 "..tiers[1].hp.."。",
            "历史最高伤害 "..fmt(v.history).."，击破 "..Q.bars(tiers,v.history).." 层。",
            ("每 %g 秒普攻，每 %g 秒出招。两次常招后释放绝招。"):format(k.normalMs/1000,k.skillMs/1000),
            k.regular.." · "..k.regularText,k.ultimate.." · "..k.ultimateText,
            ("蓄力 2 秒内造成上一层累计门槛的 %g%% 伤害即可破招。首层按 100 点计算。"):format(k.breakBP/100)}
        local sections={info,{"每层词缀","每十层循环，末层固定为专属词缀和镇关。"}}
        for j,a in ipairs(rule.traits) do
            sections[#sections+1]={false,("第 %d 层 · "):format(j)..(j==5 and k.trait.."　"..k.traitText or a.name.."　"..a.definitionCN)}
        end
        require("hero_help_ui").show(c.opt,646,function(h)return modal(b.name,h)end,sections,{floating=true})
    end)
    label(p,"限时 "..rule.seconds.." 秒 · 点首领查看技能与每层词缀",360,last+30,650,23,D.white,"#391f25")
    preview(p,rewardTop)
    label(p,"今日最高   "..fmt(v.damage),200,rewardBottom+35,306,22,gold,"#391f25")
    label(p,"历史最高   "..fmt(v.history),520,rewardBottom+35,304,22,gold,"#391f25")
    label(p,"挑战次数   "..v.left.."/"..(rule.free+v.ads),360,rewardBottom+85,305,25,v.left>0 and green or red,"#391f25")
    if v.locked then
        Skin.part(p,"ticket",360,line,414,62)
        label(p,"玩家达到 "..b.level.." 级解锁挑战",360,line,395,26,gold,"#391f25")
    else
        action(p,"challenge",v.boxes>0 and 242 or 360,line,"挑战",false,challenge)
        if v.boxes>0 then action(p,"sweep",467,line,"快速挑战",true,sweep) end
        if v.video then
            local face=Skin.face(p,638,line-13,60,62)
            Skin.video(face,30,31,60)
            label(p,(rule.extra-v.ads).."/"..rule.extra,638,line+44,90,20,gold,"#392213")
            tap(p,"video",638,line-3,102,122,watch,face)
        end
    end
    selector(p,stripTop)
    Fullscreen.back(p,c.opt,"invasion_close",function()
        if c and c.root==root and not c.busy and not c.fighting and not c.mask then back() end
    end,backY)
    local elapsed=0
    function root:Update(dt)
        elapsed=elapsed+dt
        if elapsed>=1 and c and c.root==root and not c.fighting and not c.busy then
            elapsed=0
            local safeTop,titleTop=Combat.safeTop(c)
            if day~=B.day() or c.safeTop~=safeTop or c.titleTop~=titleTop then draw() end
        end
    end
end
function M.open(opt,game)
    if c then return end
    local st=GD.main.heroResources
    if not Q.unlocked(st) then opt.notify((Q.lockHint(st)));return end
    Skin.prefetch()
    local w,h=opt.sw/1.5,opt.sh/1.5
    local extra=math.max(0,h-1280)
    local bottom=(opt.bottomInset or 0)/1.5
    local top=math.min(math.max(0,extra-bottom),(opt.topInset or 0)/1.5)
    c={game=game,opt=opt,width=w,height=h,bottom=bottom,centerY=math.max(640,(top+h-bottom)/2)}
    draw()
end
return M
