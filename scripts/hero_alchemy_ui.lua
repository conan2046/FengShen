-- 丹炉祈珍。展示和交易共用进度表与掉落组，动画仅在事务成功后播放。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local View=require("hero_reward_view")
local Access=require("hero_item_access_ui")
local Award=require("hero_reward_ui")
local Battle=require("hero_gear_battle")
local Progress=require("hero_progress")
local cfg=require("hero_progress_config").draw
local fx=require("hero_alchemy_fx")
local put,word,ink=D.put,D.word,"#244B75"
local M={}
local pending=setmetatable({},{__mode="k"})
local coords={{316,89,108},{124,105},{508,105},{74,217},{215,201},
    {417,201},{558,217},{122,339},{316,276},{510,339}}

local function prize(parent,row,x,y,side,id,click)
    local item=View.describe(row.itemId)
    local b=put(parent,UI.Panel{id=id,onClick=click,pointerEvents=not click and "none" or nil},x,y,side,side)
    local c=side/2
    put(b,UI.Panel{backgroundImage="atlas:hero_equipment:equip_quality_"..item.quality.."_helmet",
        backgroundFit="contain",pointerEvents="none"},c,c,side,side)
    D.icon(b,row.itemId,c,c-2,side*.76)
    word(b,tostring(row.count),c-1,side*.78,side*.8,26,side<70 and 17 or 20,"#FFFFFF","#39230f","right")
    return b
end

local function probability(box,rows,root)
    word(box,"普通奖池",118,103,159,40,23,ink)
    word(box,"奖励数量",396,103,120,40,23,ink)
    word(box,"抽取概率",558,103,120,40,23,ink)
    local total=0
    for _,row in ipairs(rows) do total=total+row.weight end
    for i,row in ipairs(rows) do
        local y=159+(i-1)*71
        if i%2==1 then D.rect(box,333,y,614,70,{100,164,219,36},nil,8) end
        prize(box,row,75,y,60,"alchemy_rate_"..i,function(b)Access.detail(root,row.itemId,b)end)
        word(box,View.describe(row.itemId).name,225,y,204,40,23,ink,nil,"left")
        word(box,"×"..row.count,396,y,100,38,22,ink)
        word(box,string.format("%.2f%%",100*row.weight/total),547,y,118,38,23,"#225993",nil,"right")
    end
    word(box,"每 "..cfg.limit.." 次内必得"..View.describe(cfg.target).name.."，提前获得后重新计数。",
        333,866,610,42,21,"#9B481C")
end

function M.open(p,opt,alive,shop,rates)
    local account=GD.main
    local root=opt.root
    local function st() return account.heroResources end
    local function current() return account==GD.main and alive() end
    local function view() return Progress.drawView(st(),Battle.day()) end
    local playing,watching,closed=false,false,false
    local function busy() return playing or watching or Award.isOpen(root) end
    local function ready() return not closed and current() and not busy() and not root.heroItemDetail and not root.heroItemAccess end
    local function button(parent,id,x,y,w,h,callback)
        local b=put(parent,UI.Panel{id="alchemy_"..id,onClick=function()if ready() then callback() end end},x,y,w,h)
        opt.bindPressFeedback(b,b,1.025)
        return b
    end
    local rows,slots={},{}
    local pool=require("hero_drops").randomCandidates(cfg.preview,tonumber(st().actor.profession))
    assert(#pool==#coords,"丹炉展示位数量不匹配")
    local stage=put(p,UI.Panel{id="alchemy_stage",overflow="hidden",borderRadius=15,
        pointerEvents="box-none"},333,512.5,632,737)
    put(stage,UI.Panel{backgroundImage="image/ui_bg/lingtian.jpg",backgroundFit="fill",
        pointerEvents="none"},316,640,720,1280)
    for i,r in ipairs(pool) do
        local x,y,side=table.unpack(coords[i])
        side=side or 84
        local row={itemId=r.id,count=r.count,weight=r.weight}
        rows[i]=row
        local holder=put(stage,UI.Panel{pointerEvents="box-none",zIndex=1},x,y,side,side)
        if r.id==cfg.target then fx.halo(holder,side) end
        prize(holder,row,side/2,side/2,side,"alchemy_item_"..i,function(b)
            if ready() then Access.detail(root,row.itemId,b) end
        end)
        slots[i]={node=holder,x=x,y=y}
    end
    local animate=fx.mount(stage,slots)
    word(p,"再祈珍",82,107,84,42,25,ink)
    local pity=word(p,"",157,106,68,44,30,"#B34611")
    word(p,"次必得",232,107,82,42,25,ink)
    D.icon(p,cfg.target,299,106,43)
    word(p,View.describe(cfg.target).name,367,107,90,42,25,"#B34611")
    local rateBtn=button(p,"probability",572,107,146,58,function()
        local box=rates()
        if box then probability(box,rows,root) end
    end)
    word(rateBtn,"祈珍概率",73,29,128,40,22,"#235B96")
    D.rect(rateBtn,73,44,90,1.5,"#235B96",nil,0)
    local refresh
    local function submit(req)
        if account~=GD.main then return false end
        if not opt.flushBattle() then opt.notify("战斗结算中，请稍后重试");return false end
        req.open={[cfg.feature]=Progress.drawUnlocked(st())}
        req.day=Battle.day()
        req.seed=math.max(1,math.floor(Battle.now())&0xffffffff)
        local ok,res=GD.ChangeHeroResources("progress",tonumber(st().sequence.progress or 0)+1,req)
        if not ok then opt.notify(res);return false end
        if res.duplicate then return false end
        return true,res
    end
    local function draw(mode,usedAds)
        local ok,result=submit{kind="draw",mode=mode,completed=mode=="video",usedAds=usedAds}
        if not ok then if current() then refresh() end;return end
        if mode=="video" then pending[account]=nil end
        if not current() then return end
        local function finish()
            playing=false
            if not current() then return end
            refresh()
            Award.enqueue(root,true,result)
        end
        if view().skip then finish()
        else playing=true;animate(finish) end
    end
    local function set(key)
        local v=view()
        submit{kind="drawSetting",key=key,value=v[key] and 0 or 1}
        refresh()
    end
    local function source()
        Access.open(opt,cfg.one[1],function(route)
            if route.page=="treasure" then shop() elseif opt.go then opt.go(route) end
        end,{{name="藏宝阁",action="兑换灵液",page="treasure"}},view().need)
    end
    local function buy()
        local v=view()
        if v.left<(v.ten and cfg.continuous or 1) then opt.notify("今日祈珍次数不足");return end
        if not v.ready then source();return end
        draw(v.free>0 and "free" or v.ten and "ten" or "one")
    end
    local function redeem()
        local v=view()
        if v.ads<1 or v.left<1 then opt.notify("今日次数已用完");return end
        if pending[account] then draw("video",v.usedAds);return end
        watching=true
        local received=false
        require("gameui").gameShowAd(function(success,message)
            if received then return end
            received,watching=true,false
            if account~=GD.main then return end
            if not success then
                if current() then opt.notify(message=="广告暂不可用，未扣充能" and "广告暂不可用，请稍后重试" or message) end
                return
            end
            pending[account]=true
            draw("video",view().usedAds)
        end,"alchemy")
    end
    local function toggle(parent,key,text,y,on)
        local b=button(parent,key,112,y,166,54,function() set(key) end)
        D.rect(b,33,27,28,28,"#FAFDFF","#426A96",5)
        if on then put(b,require("ui_atlas_images").checkmark(),33,27,27,27) end
        word(b,text,101,27,100,40,22,ink)
    end
    local foot,last
    refresh=function()
        if not current() or playing then return end
        local v=view()
        local video=pending[account] or (v.ads>0 and v.left>0 and require("gameui").AdPolicy.enabled and sdk and sdk.ShowRewardVideoAd~=nil)
        local key=table.concat({v.pity,v.left,v.free,v.have,v.ads,v.ten and 1 or 0,v.skip and 1 or 0,
            pending[account] and 2 or video and 1 or 0},":")
        if last==key then return end
        last=key
        if foot then foot:Destroy() end
        foot=put(p,UI.Panel{pointerEvents="box-none"},333,975,666,180)
        pity:SetText(tostring(v.pity))
        if v.free>0 then
            word(foot,"今日免费 "..v.free.."/"..cfg.free,333,34,210,40,23,"#23735C")
        else
            toggle(foot,"ten","十连祈珍",44,v.ten)
            local cost=button(foot,"cost",333,32,185,54,source)
            D.icon(cost,v.item,38,27,42)
            word(cost,v.have.." / "..v.need,124,27,121,44,25,v.have<v.need and "#BA391F" or ink)
        end
        toggle(foot,"skip","跳过动画",v.free>0 and 74 or 105,v.skip)
        local buyBtn=button(foot,"draw",333,95,202,72,buy)
        S.actionFace(buyBtn,101,36,202,72,false,false)
        S.actionLabel(buyBtn,v.free>0 and "免费祈珍" or v.ten and "祈珍十次" or "祈珍一次",101,34,188,50,25,false,false)
        if video then
            word(foot,"剩余 "..v.ads.."/"..cfg.ads,540,34,170,38,22,ink)
            local ad=button(foot,"video",540,95,178,72,redeem)
            S.actionFace(ad,89,36,178,72,true,false)
            if pending[account] then S.actionLabel(ad,"重试领取",89,34,156,50,24,true,false)
            else
                require("hero_entry_icons").video(ad,38,34,42)
                S.actionLabel(ad,"免费一次",112,34,110,50,24,true,false)
            end
        end
        word(foot,"今日还可祈珍 "..v.left.." 次",333,158,430,35,20,"#486A90")
    end
    refresh()
    return {refresh=refresh,busy=busy,close=function()
        closed=true
        if root.heroItemAccess then Access.close(root) end
    end}
end
return M
