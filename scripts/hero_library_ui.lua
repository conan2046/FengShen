local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local W=require("hero_library_widgets")
local Blue=require("hero_scroll_skin")
local B=require("hero_gear_battle")
local Save=require("hero_resource_save")
local F=require("hero_fullscreen")
local L=require("hero_library")
local S=require("hero_library_sages")
local Shrine=require("hero_library_shrine")
local GridFx=require("hero_library_grid_fx")
local R=L.rule
local M={}
local current
function M.active() return current~=nil end
function M.close()
    if not current then return end
    GridFx.clear(current)
    if current.tab==3 then require("hero_scroll_images").leave() end
    local layer=current.layer
    current=nil
    layer:Destroy()
end

local function video(v)
    local left,day=L.ads(v.p,B.now()//1000)
    if left==0 then return v.warn("今日补充次数已用完") end
    local c=W.dialog(v,"补充寻幽镜",410)
    D.icon(c,R.mirror,306,115,89)
    require("hero_item_access_ui").hit(c,R.mirror,306,115,94,94,nil,function()require("hero_item_access_ui").show(R.mirror,nil,{amount=v.energy})end)
    W.text(c,"完整观看视频，可获得 "..R.adAmount.." 枚寻幽镜",306,198,538,23)
    W.text(c,"今日剩余 "..left.." / "..R.adLimit.." 次",306,249,412,20,W.jade)
    W.button(c,"ad","观看视频",306,331,233,67,function()
        if v.busy then return end
        local done=false
        v.busy=true
        v.game.gameShowAd(function(ok,_,appendCoupon)
            if done or current~=v then return end
            v.busy=false
            done=true
            if ok~=true then return v.warn("视频未完整播放，未发放寻幽镜") end
            v.commit({op="video",completed=true,remaining=left,adDay=day},nil,appendCoupon)
        end,"library_energy")
    end,"gold",true)
end
local function timers(v)
    local now=B.now()//1000
    local energy,wait=L.energy(v.st,now)
    local left=L.ads(v.p,now)
    v.timer:SetText(wait==0 and "已恢复满" or string.format("%02d分%02d秒后恢复",wait//60,wait%60))
    local cap=L.cap(v.st)
    if energy~=v.energy or cap~=v.cap then
        v.energy,v.cap=energy,cap
        v.stock:SetText(energy.." / "..cap)
        v.bar(energy/cap)
    end
    if left~=v.left then
        v.left=left
        v.adText:SetText("补充  "..left.."/"..R.adLimit)
    end
end
-- 概率行只写用途，点物品图标看完整说明。
local oddsUse={
    [102]="缩短天命升级时间",[163]="每枚可增加 1 点仙师好感",
    [101]="用于提升天命等级",[105]="可用于购买物品",
    [184]="补充研读古籍所需的精力",[1690]="每匣随机获得 1 件天品及以下骑装",
    [1604]="用于突破坐骑等级上限",
}
local function odds(v)
    local view=require("hero_reward_view")
    local cards={}
    for _,row in ipairs(L.cfg.cards) do
        if row.weight>0 then cards[#cards+1]=row end
    end
    local statues=L.cfg.statues
    local rowH=66
    local function groupHeight(rows) return 52+rowH*#rows end
    local contentH=groupHeight(statues)+16+groupHeight(cards)
    local visibleH=math.min(contentH,math.max(250,v.height-246))
    local h=visibleH+156
    local card,close=W.dialog(v,"探索概率",h)
    local list=W.list(v,card,"odds_list",306,62+visibleH/2,558,visibleH)
    local body=W.row(list,558,contentH)
    local function label(s,x,y,w,n,color,align)
        D.word(body,s,x,y,w,n+12,n*1.24,color or W.ink,nil,align or "left")
    end
    local function group(title,rows,top,draw)
        local height=groupHeight(rows)
        D.rect(body,279,top+height/2,556,height-2,"#F5FBFE","#98BFD8",10)
        D.rect(body,279,top+25,546,40,"#C1E2F6",nil,6)
        label(title,176,top+25,304,21)
        label("出现概率",469,top+25,122,19,W.ink,"right")
        for i,r in ipairs(rows) do
            local y=top+48+(i-.5)*rowH
            if i>1 then D.rect(body,279,y-rowH/2,516,1.5,"#BAD6E6") end
            local name,desc,color=draw(r,y)
            label(name,247,y-13,320,21,color)
            label(desc,248,y+14,322,17,"#476884")
            label(W.percent(r.weight),469,y,122,21,W.jade,"right")
        end
    end
    group("神像种类",statues,0,function(s,y)
        local stage=s.steps[1][1]
        -- 取棋盘神像的上半身，避免整张立绘缩到一行后看不清五官。
        local portrait=D.put(body,UI.Panel{overflow="hidden",pointerEvents="none"},49,y,56,56)
        W.image(portrait,"immortal",28,54,108)
        return Shrine.names[stage].."神像",("占 %d×%d 格，初始 %d 阶"):format(s.width,s.height,stage),Shrine.colors[stage]
    end)
    group("普通书格",cards,groupHeight(statues)+16,function(c,y)
        if c.kind==0 then
            D.rect(body,49,y,48,48,"#304E65","#172F45",5)
            W.art(body,"fx_cloud",49,y,40,25):SetStyle{opacity=.55}
            return "空格","揭开后没有奖励"
        elseif c.kind==3 then
            W.art(body,"fx_fire",49,y,50)
            return "雷符","点击破除所在行和列的封印"
        end
        local a=c.awards[1]
        local item=view.describe(a[1])
        local icon=W.tap(body,"odds_item_"..a[1],49,y,68,62,function(anchor)
            require("hero_item_access_ui").detail(v.opt.root,a[1],anchor)
        end)
        D.icon(icon,a[1],34,31,52)
        local name=item.name.."  ×"..a[2]*v.p.mult
        if c.cost>1 then name=name.."  ·  双层封印" end
        return name,oddsUse[a[1]] or item.description,W.ink
    end)
    W.button(card,"ok","知道了",306,h-47,180,62,close)
end
local function sky(p,offset)
    local bg=W.art(p,"sky",360,540+offset/2,720,900+offset)
    if offset~=0 then
        bg.atlasSliceScale=1.5
        bg:SetStyle{backgroundFit="sliced",backgroundSlice={250,0,160,0}}
    end
end
local function explore(v,p,req)
    local b=v.p.board
    local function mirror()
        require("hero_item_access_ui").open(v.opt,R.mirror,nil,{
            {name="藏经楼",action="视频补充",page="library",video=true,run=function()video(v)end}},
            v.p.mult,{amount=v.energy,description="寻幽镜随时间恢复，也可观看视频补充。"})
    end
    local visible=L.visible(b)
    -- 长屏先扩展棋盘，格子接近正方形。其余空间分给楼层提示和下方操作区。
    local extra=math.max(0,v.extra)
    local grow=math.min(12,math.floor(extra/22))
    local cw,ch=118+grow,112+2*grow
    local gridH=6*ch
    local spare=extra-(gridH-672)
    local top=262+math.floor(spare*.16)
    local left,cy=360-5*cw/2,top+gridH/2
    local offset=top+gridH-934
    sky(p,offset)
    local titleY=157+(top-262)/2
    D.put(p,UI.Panel{backgroundImage="atlas:hero_town:library_unlocked",backgroundFit="contain",pointerEvents="none"},100,titleY+7,146,144)
    require("hero_realm_skin").titlePlate(p,"第 "..v.p.floor.." 层书阁",360,titleY,282,32)
    W.button(p,"odds","概率",613,titleY-6,115,51,function()odds(v)end,"pale")
    W.text(p,b.blessing and "点击神像，领取本层赐福" or b.taken==1 and "通道已开，点击前往下一层" or visible and "点击神像参悟，开启下一层" or "揭开神像所在的全部书格",360,top-48,440,20,W.paper,W.ink)
    Blue.art(p,"qc_bg_02",360,cy,648+4*grow,gridH+48)
    local line="#172F45"
    D.rect(p,360,cy,5*cw+6,gridH+6,"#304E65",line,8)
    for col=1,4 do D.rect(p,left+col*cw,cy,2.5,gridH+4,line,nil,0) end
    for row=1,5 do D.rect(p,360,top+row*ch,5*cw+4,2.5,line,nil,0) end

    -- 整座神像只算一次位置和尺寸。部分揭开时，每格按同一个原点裁切。
    local s=L.cfg.statues[b.kind]
    local w,h=s.width*cw,s.height*ch
    local sx,sy=left+b.x*cw+w/2,top+b.y*ch+h/2
    local captionH=s.height==1 and 28 or 38
    local size=math.min(w*1.12,h-captionH-4)
    local imageY=sy+math.min(0,(h-size)/2-captionH-2)
    local function statue()
        if b.blessing then Shrine.blessing(v)
        elseif b.taken==1 then v.commit({op="next",attempt=4})
        elseif visible then v.shrine=true;Shrine.show(v)
        else v.warn("请先揭开神像的全部书格") end
    end
    for i,c in ipairs(b.cells) do
        local x,y=left+((i-1)%5+.5)*cw,top+((i-1)//5+.5)*ch
        local row=L.cfg.cards[c.id]
        local tile=W.tap(p,"cell"..i,x,y,cw,ch,function()
            if c.left==0 and row.kind==4 then return statue() end
            if c.used==1 or c.left==0 and row.kind==0 then return end
            if c.left>0 and v.energy<v.p.mult then return mirror() end
            v.commit({op="cell",index=i,left=c.left})
        end)
        if c.left>0 then
            local cracked=c.left<row.cost
            Blue.art(tile,cracked and "jb_btn_02" or "jb_btn_01",cw/2,ch/2,cw-4,ch-4)
            local cloud=W.art(tile,"fx_cloud",cw/2,ch/2,62,39)
            if cracked then cloud:SetStyle{imageTint={143,82,37,255}} end
        elseif row.kind==4 then
            if not visible then
                tile:SetStyle{overflow="hidden"}
                W.image(tile,"immortal",sx-x+cw/2,imageY-y+ch/2,size)
            end
        elseif c.used==0 and row.kind~=0 then
            if row.kind==3 then
                W.art(tile,"fx_fire",cw/2,ch/2-13,65)
                W.text(tile,"雷符",cw/2,ch/2+34,77,17,W.paper,W.ink)
            else
                local a=row.awards[1]
                D.icon(tile,a[1],cw/2,ch/2-12,69)
                W.text(tile,"×"..a[2]*v.p.mult,cw/2,ch/2+34,cw-17,19,W.paper,W.ink)
            end
        end
    end
    if visible then
        if b.taken==1 and not b.blessing then
            D.put(p,UI.Panel{backgroundImage="atlas:hero_town:library_unlocked",backgroundFit="contain",pointerEvents="none"},sx,imageY,size,size)
        else
            W.image(p,"immortal",sx,imageY,size)
            W.dot(p,sx+w/2-15,sy-h/2+16)
        end
        W.text(p,b.blessing and "神像赐福" or b.taken==1 and "下一层" or "参悟神像",sx,imageY+(size+captionH)/2+2,w-18,s.height==1 and 17 or 23,W.paper,W.ink)
        W.tap(p,"statue",sx,sy,w-9,h-12,statue)
    end
    GridFx.attach(v,p,cw,ch,cy,req)
    local gap=extra-offset
    local energyY=1060+offset+gap*.53
    local checkY=1135+offset+gap*.8
    W.text(p,v.tip or "点已揭宝物可一并收取，雷符可破除整行整列封印",360,987+offset+gap*.16,661,20,W.jade)
    Blue.art(p,"qc_bg_02",360,1095+offset+gap*.66,662,155+gap*.58)
    D.icon(p,R.mirror,87,energyY+6,61)
    W.text(p,"寻幽镜",174,energyY-10,128,21)
    v.stock=W.text(p,"0 / "..L.cap(v.st),353,energyY-10,151,22,W.jade)
    v.bar=require("hero_progress_bar")(p,278,energyY+22,289,17)
    W.tap(p,"energy",220,energyY+3,380,77,mirror)
    Blue.actionFace(p,558,energyY,178,58,true)
    require("hero_entry_icons").video(p,499,energyY,37)
    v.adText=W.text(p,"补充  2/2",579,energyY,124,23,W.paper)
    W.tap(p,"refill",558,energyY,178,58,function()video(v)end)
    W.check(p,"multi","三倍探索",73,checkY,v.p.mult==3,function()v.commit({op="multi"})end)
    W.check(p,"skip","跳过动画",257,checkY,v.p.skip==1,function()v.commit({op="skip"})end)
    v.timer=W.text(p,"00分00秒后恢复",549,checkY-1,203,18,W.gold)
    v.energy,v.left=nil,nil
    timers(v)
end

local function draw(v,mode,pulse,req)
    if v.tab~=1 then GridFx.clear(v) end
    if v.sageScroll then
        v.sageOffset=v.tab==2 and select(2,v.sageScroll:GetScroll()) or nil
        v.sageScroll=nil
    end
    v.layer:ClearChildren()
    v.mask=nil
    v.st=Save.read(GD.main)
    v.p=v.st.gear.library
    -- 直达仙师和手动切页共用初始化。页内重绘时保留排序，避免好友状态刷新后详情跳位。
    if v.tab==2 and not v.order then v.order=S.order(v) end
    v.packet=L.packetReady(v.st,B.now()//1000)
    local top,helpX=v.top,657
    if v.tab~=3 and v.menuLeft and v.menuLeft>=540 then
        -- 菜单左侧能容纳标题和说明时共用一行，底边仍避开系统胶囊。
        top=math.max(v.safeTop,v.top-90*1.5)
        helpX=math.min(helpX,v.menuLeft-56)
    end
    v.height=(v.h-v.bottom-top)/1.5
    v.extra=v.height-1280
    v.page=D.put(v.layer,UI.Panel{pointerEvents="box-none"},v.w/3,top/1.5+v.height/2,720,v.height)
    local page=v.page
    local scrolls=v.tab==3 and require("hero_scrolls_ui")
    if not scrolls then
        F.title(page,"library")
        W.text(page,v.tab==1 and "书阁探索" or "仙师结缘",360,47,261,25,W.gold)
    end
    D.symbol(page,"help",helpX,34,42)
    W.text(page,"说明",helpX,71,80,16)
    W.tap(page,"help",helpX,44,96,86,function()
        if scrolls then return scrolls.help(v) end
        W.help(v,"藏经楼",{
            {"探索与参悟","揭开全部神像书格即可参悟，四次后领奖。","成功提升一阶，失败保留当前档。",
                "双层封印需揭两次，雷符可破除整行整列。","换层时自动收取已揭开的普通宝物。"},
            {"神像赐福","四次全成或全败，领完神像奖励后可抽一次。",
                "三个图案独立等概率，三个金锭为特等奖，其他三同为一等奖，两个相同为二等奖，三个不同为三等奖。",
                "三倍探索时抽一次，奖励数量乘三。跳过动画时自动抽取。"},
            {"消耗与恢复","首翻前可切换三倍消耗与三倍探索奖励。",
                "每 "..(R.seconds//60).." 分钟恢复 1 枚寻幽镜，上限 "..L.cap(v.st).." 枚。"},
            {"仙师邀约","赠礼可提升好感，最高400级。选择赠至下级时，按当前礼物计算本次需要的份数。",
                "神像参悟奖励每次另给1枚魔礼寿信物，三倍给3枚，满50枚或邀约后停止。",
                "邀约魔礼寿后，每天在仙师页领一个红包，自己在洞府仓库打开可得随机金锭。北京时间零点更新。"}
        })
    end)
    if scrolls then
        local p=v.extra>0 and D.put(page,UI.Panel{pointerEvents="box-none"},360,640+v.extra/2,720,1280) or W.body(v,90)
        scrolls.show(v,p)
    else
        if v.tab==1 then explore(v,W.body(v,90),req)
        else
            sky(page,v.height-92-990)
            S.show(v,page)
        end
        D.rect(page,360,90,720,2,"#91B8DE")
    end
    local bottom=D.put(page,UI.Panel{backgroundColor="#DFEFFF"},360,v.height-46,720,92)
    D.rect(bottom,360,1,720,2,"#8FB5D7")
    if scrolls and v.volume then
        if v.volume==5 then
            W.button(bottom,"hunt_go",v.team and "获取绘章" or "前往狩猎",570,46,208,67,
                function()v.back(v.team and "exchange" or "hunt")end)
        elseif not v.team then require("hero_scroll_tasks_ui").entry(v,bottom) end
        F.back(bottom,v.opt,"library_back",function()
            if v.team then v.team=nil
            elseif v.volume==5 and v.directHunt then v.back();return
            else v.volume=nil end
            v.draw()
        end,46)
        return
    end
    F.back(bottom,v.opt,"library_back",v.back,46)
    for i,title in ipairs({"探索","仙师","绘卷"}) do
        local x=F.tabX(i,3)
        F.bottomTab(bottom,x,45,title,v.tab==i)
        W.tap(bottom,"library_tab"..i,x,45,154,78,function()
            if i==v.tab then return end
            if v.tab==3 then require("hero_scroll_images").leave() end
            v.tab=i
            v.order=nil
            v.draw()
        end)
    end
    if S.dot(v) then W.dot(bottom,F.tabX(2,3)+63,20) end
    if v.p.board.blessing or v.p.board.taken==0 and L.visible(v.p.board) then W.dot(bottom,F.tabX(1,3)+63,20) end
    if require("hero_scrolls").dot(v.st) then W.dot(bottom,F.tabX(3,3)+63,20) end
    v.shrine=mode=="shrine"
    if v.shrine then Shrine.show(v,pulse)
    elseif mode=="friend" then S.detail(v,v.pos) end
end

function M.open(opt,game,back,source)
    if not L.unlocked(GD.main.heroResources) then return opt.notify("藏经楼尚未开放") end
    require("ui_atlas_images").prefetch({"hero_library"})
    M.close()
    if not GD.main.heroResources.gear.library then
        local ok,r=B.change{action="library",op="open"}
        if not ok then return opt.notify("开启藏经楼失败 "..tostring(r)) end
    end
    local layer=UI.Panel{id="library",position="absolute",left=0,top=0,zIndex=170,backgroundColor="#DFEFFF",onClick=function()end}
    opt.root:AddChild(layer)
    F.mount(layer,"js_bg_01")
    local v={opt=opt,game=game,layer=layer,tab=1,elapsed=0,lock=0,slot=1}
    if source=="huntAlbum" or source=="huntRewards" then
        v.tab,v.volume,v.directHunt=3,5,source
    elseif source=="sage" then
        v.tab=2
    elseif source=="scrolls" then
        v.tab=3
    end
    current=v
    v.draw=function(mode,pulse)draw(v,mode,pulse)end
    require("hero_item_access_ui").bindShopReturn(layer,function()
        draw(v,v.tab==2 and v.pos and v.mask and "friend" or nil)
    end)
    v.warn=function(msg) opt.notify(msg,"warning") end
    v.back=function(destination)
        if current~=v or v.busy then return end
        M.close()
        back(v.changed,type(destination)=="string" and destination or v.directHunt=="huntAlbum" and "exchange" or nil)
    end
    v.commit=function(req,mode,onSaved)
        if current~=v or v.busy then return end
        v.busy=true
        req.action,req.floor=v.tab==3 and "scrolls" or "library",v.p.floor
        local ok,r=B.change(req)
        v.busy=false
        if not ok or r.duplicate then
            v.warn(ok and "操作已处理" or tostring(r):gsub("^.-:%d+: ",""))
            if req.op=="bless" then v.draw() end
            return
        end
        if req.op=="invite" or req.op=="gift" or r.activated or v.tab==3 and r.grants then v.changed=true end
        v.tip=r.tip
        if req.op=="multi" then v.tip=v.p.mult==1 and "每次消耗 3 枚，当前层奖励三倍" or "已切回单次探索" end
        draw(v,mode,r.success,req)
        if onSaved then onSaved(r) end
        if req.op=="take" and v.p.board.blessing then v.offer=true end
        if r.eyes and v.p.skip==0 then
            v.rolling=r
            Shrine.blessing(v,r)
        elseif r.grants then
            require("hero_reward_ui").enqueue(opt.root,true,r,false,r.tier and L.cfg.lottery[r.tier].name or "领取成功")
        end
    end
    local watch=require("gameui_layout").watchViewport(function(w,h,area)
        v.w,v.h,v.top,v.bottom=w,h,math.max(area.sysTopInset,area.menuBottomInset),area.bottomInset
        v.safeTop=area.sysTopInset
        v.menuLeft=area.menuBottomInset>0 and area.menuLeftInset and (area.menuLeftInset-(w-1080)/2)/1.5
        layer:SetStyle{width=w,height=h}
        draw(v,v.shrine and "shrine" or nil)
        if v.rolling then Shrine.blessing(v,v.rolling) end
    end,true)
    watch(true)
    if source=="huntRewards" and v.volume==5 then require("hero_scrolls_ui").milestones(v) end
    v.offer=v.p.board.blessing
    function layer:Update(dt)
        if current~=v then return end
        watch()
        if v.tab==3 then require("hero_scroll_images").update(v,dt) end
        v.lock=math.max(0,v.lock-dt)
        if v.offer and v.tab==1 and not v.mask and not require("hero_reward_ui").isOpen(opt.root) then
            v.offer=nil
            if v.p.board.blessing then
                if v.p.skip==1 then v.commit({op="bless"}) else Shrine.blessing(v) end
            end
        end
        v.elapsed=v.elapsed+dt
        if v.elapsed>=1 and v.tab==3 and v.mask and v.mask.scrollTasks and v.scrollDay~=B.day() then
            v.elapsed=0
            v.draw()
            if v.volume then require("hero_scroll_tasks_ui").show(v) end
        elseif v.elapsed>=1 and not v.mask then
            v.elapsed=0
            if v.packet~=L.packetReady(v.st,B.now()//1000) and v.tab~=3 then v.draw()
            elseif v.tab==1 then timers(v)
            elseif v.tab==3 and v.scrollDay~=B.day() then v.draw() end
        end
    end
end
return M
