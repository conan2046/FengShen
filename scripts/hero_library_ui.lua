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
local R=L.rule
local M={}
local current
function M.active() return current~=nil end
function M.close()
    if not current then return end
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
local function odds(v)
    local rows={"神像种类"}
    for _,s in ipairs(L.cfg.statues) do
        local n=s.steps[1][1]
        rows[#rows+1]=Shrine.names[n].."　"..s.width.."×"..s.height.." 格　"..W.percent(s.weight)
    end
    rows[#rows+1]="普通书格"
    for _,c in ipairs(L.cfg.cards) do
        if c.weight>0 then
            local a=c.awards[1]
            local name=a and require("hero_reward_view").describe(a[1]).name.." ×"..a[2]*v.p.mult or c.kind==0 and "空格" or "雷符"
            rows[#rows+1]=name.."　"..W.percent(c.weight)
        end
    end
    W.info(v,"探索概率",rows)
end
local function explore(v,p)
    local b=v.p.board
    local function mirror()
        require("hero_item_access_ui").open(v.opt,R.mirror,nil,{
            {name="藏经楼",action="视频补充",page="library",video=true,run=function()video(v)end}},
            v.p.mult,{amount=v.energy,description="寻幽镜随时间恢复，也可观看视频补充。"})
    end
    local visible=L.visible(b)
    D.put(p,UI.Panel{backgroundImage="atlas:hero_town:library_unlocked",backgroundFit="contain",pointerEvents="none"},100,164,146,144)
    require("hero_realm_skin").titlePlate(p,"第 "..v.p.floor.." 层书阁",360,157,282,32)
    W.button(p,"odds","概率",613,151,115,51,function()odds(v)end,"pale")
    W.text(p,b.blessing and "点击神像，领取本层赐福" or b.taken==1 and "通道已开，点击前往下一层" or visible and "点击神像参悟，开启下一层" or "揭开神像所在的全部书格",360,214,440,20,W.paper,W.ink)
    Blue.art(p,"qc_bg_02",360,598,648,720)
    Blue.art(p,"js_bg_02",360,598,609,688)
    local function statue()
        if b.blessing then Shrine.blessing(v)
        elseif b.taken==1 then v.commit({op="next",attempt=4})
        elseif visible then v.shrine=true;Shrine.show(v)
        else v.warn("请先揭开神像的全部书格") end
    end
    for i,c in ipairs(b.cells) do
        local x,y=124+118*((i-1)%5),318+112*((i-1)//5)
        local row=L.cfg.cards[c.id]
        local tile=W.tap(p,"cell"..i,x,y,118,112,function()
            if c.left==0 and row.kind==4 then return statue() end
            if c.used==1 or c.left==0 and row.kind==0 then return end
            if c.left>0 and v.energy<v.p.mult then return mirror() end
            v.commit({op="cell",index=i,left=c.left})
        end)
        if c.left>0 then
            Blue.art(tile,c.left<row.cost and "jb_btn_02" or "jb_btn_01",59,56,108,96)
            D.rect(tile,59,56,45,45,c.left<row.cost and "#A75C33" or "#28568B","#D5BB79",6):SetStyle{rotate=45}
            W.art(tile,"fx_cloud",59,56,46,29)
        elseif not (row.kind==4 and visible) then
            Blue.art(tile,"js_bg_03",59,56,108,96)
            if row.kind==4 then W.art(tile,"fx_ring",59,56,82)
            elseif row.kind==0 or c.used==1 then W.art(tile,"fx_cloud",59,56,69,48):SetStyle{opacity=.5}
            elseif row.kind==3 then
                W.art(tile,"fx_fire",59,51,74)
                W.text(tile,"雷符",59,87,77,16,W.paper,W.ink)
            else
                local a=row.awards[1]
                D.icon(tile,a[1],59,51,69)
                W.text(tile,"×"..a[2]*v.p.mult,59,87,101,19,W.paper,W.ink)
            end
        end
        if v.flip==i and c.used==0 and v.p.skip==0 then
            local t=0
            function tile:Update(dt)
                t=math.min(1,t+dt*4)
                self:SetStyle{scale=.72+.28*t}
                if t>=1 then self.Update=nil end
            end
        end
    end
    if visible then
        local s=L.cfg.statues[b.kind]
        local x,y=124+(b.x+(s.width-1)/2)*118,318+(b.y+(s.height-1)/2)*112
        local w,h=s.width*118-9,s.height*112-12
        local lv=L.stage(b)
        D.rect(p,x,y,w,h,b.taken==1 and W.jade or Shrine.colors[lv],"#F8C364",15)
        W.art(p,"fx_ring",x,y-9,w-14,h-14)
        if b.taken==1 and not b.blessing then
            D.put(p,UI.Panel{backgroundImage="atlas:hero_town:library_unlocked",backgroundFit="contain",pointerEvents="none"},x,y-h*.084,w*.7,h*.68)
        else
            W.image(p,"immortal",x,y-h*.084,math.min(w*.69,h*.68))
            W.dot(p,x+w/2-10,y-h/2+10)
        end
        W.text(p,b.blessing and "神像赐福" or b.taken==1 and "下一层" or "参悟神像",x,y+h*.35,w-9,s.height==1 and 17 or 23,W.paper,W.ink)
        W.tap(p,"statue",x,y,w,h,statue)
    end
    W.text(p,v.tip or "点已揭宝物可一并收取，雷符可破除整行整列封印",360,987,661,20,W.jade)
    Blue.art(p,"qc_bg_02",360,1095,662,155)
    D.icon(p,R.mirror,87,1066,61)
    W.text(p,"寻幽镜",174,1050,128,21)
    v.stock=W.text(p,"0 / "..L.cap(v.st),353,1050,151,22,W.jade)
    v.bar=require("hero_progress_bar")(p,278,1082,289,17)
    W.tap(p,"energy",220,1063,380,77,mirror)
    Blue.actionFace(p,558,1060,178,58,true)
    require("hero_entry_icons").video(p,499,1060,37)
    v.adText=W.text(p,"补充  2/2",579,1060,124,23,W.paper)
    W.tap(p,"refill",558,1060,178,58,function()video(v)end)
    W.check(p,"multi","三倍探索",73,1135,v.p.mult==3,function()v.commit({op="multi"})end)
    W.check(p,"skip","跳过动画",257,1135,v.p.skip==1,function()v.commit({op="skip"})end)
    v.timer=W.text(p,"00分00秒后恢复",549,1134,203,18,W.gold)
    v.energy,v.left=nil,nil
    timers(v)
end

local function draw(v,mode,pulse)
    v.layer:ClearChildren()
    v.mask=nil
    v.st=Save.read(GD.main)
    v.p=v.st.gear.library
    -- 直达仙师和手动切页共用初始化。页内重绘时保留排序，避免好友状态刷新后详情跳位。
    if v.tab==2 and not v.order then v.order,v.pageNo=S.order(v),1 end
    v.packet=L.packetReady(v.st,B.now()//1000)
    v.height=(v.h-v.bottom-v.top)/1.5
    v.extra=v.height-1280
    v.page=D.put(v.layer,UI.Panel{pointerEvents="box-none"},v.w/3,v.top/1.5+v.height/2,720,v.height)
    local page=v.page
    local scrolls=v.tab==3 and require("hero_scrolls_ui")
    if not scrolls then
        F.title(page,"library")
        W.text(page,v.tab==1 and "书阁探索" or "仙师结缘",360,47,261,25,W.gold)
    end
    D.symbol(page,"help",657,34,42)
    W.text(page,"说明",657,71,80,16)
    W.tap(page,"help",657,44,96,86,function()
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
    local p=W.body(v,90)
    if v.extra>0 then p=D.put(page,UI.Panel{pointerEvents="box-none"},360,640+v.extra/2,720,1280) end
    if scrolls then
        scrolls.show(v,p)
    else
        W.art(p,"sky",360,540,720,900)
        D.rect(page,360,90,720,2,"#91B8DE")
        if v.tab==1 then explore(v,p) else S.show(v,p) end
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
    v.flip=nil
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
        v.tip,v.flip=r.tip,req.index
        if req.op=="multi" then v.tip=v.p.mult==1 and "每次消耗 3 枚，当前层奖励三倍" or "已切回单次探索" end
        draw(v,mode,r.success)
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
        layer:SetStyle{width=w,height=h}
        draw(v,v.shrine and "shrine" or nil)
        if v.rolling then Shrine.blessing(v,v.rolling) end
    end)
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
