-- 本卷任务与图集共享弹窗、品质格、跳转和 gear 事务。卷封、任务入口分别计算红点。
local W=require("hero_library_widgets")
local D=require("hero_dialog")
local Blue=require("hero_scroll_skin")
local V=require("hero_scrolls_ui")
local S=require("hero_scrolls")
local T=require("hero_scroll_tasks")
local M={}
local names={"累计登录","开启一星绘卷包","开启二星绘卷包","开启三星绘卷包","开启四星绘卷包","开启五星绘卷包","集齐主题"}
local function left(p,s,x,y,w,size,col)
    D.word(p,s,x+w/2,y,w,43,size*1.24,col or W.ink,nil,"left")
end
local function bar(p,x,y,w,n,total,h,unit)
    require("hero_progress_bar")(p,x,y,w,h,n/total,nil,"#FCBA38")
    D.progressText(W.text(p,n.." / "..total..(unit or ""),x,y,w-4,18,"#FFF6DE","#193654"))
end
local function divider(p,y,x,w)
    D.rect(p,x,y,w,1,"#88AFC9")
    D.rect(p,x,y+1,w,1,"#EFFDFF")
end
local function prizes(v,p,k,index,x,y)
    local list=T.rewards(v.st,v.volume,k,index,v.scrollDay)
    for i,item in ipairs(list) do
        V.prize(p,item,x+(i-1)*84,y,72,"scroll_prize_"..k.."_"..index.."_"..i,function(anchor)
            require("hero_item_access_ui").detail(v.opt.root,item.itemId,anchor)
        end)
    end
end
local units={" 天"," 包"," 包"," 包"," 包"," 包"," 组"}
local function tiers(v,row)
    local card=V.dialog(v,names[row.k],930,function()M.show(v)end)
    v.mask.scrollTasks=true
    local line=row.k==1 and "每天只计最早未满 21 天的一卷" or row.k==7 and "每个主题激活全部 9 张人物卡计为一组" or "同星普通包和专属包合计，兑换包不计"
    W.text(card,line,305,119,552,22,W.ink)
    Blue.art(card,"jb_bg_01",305,487,556,664)
    local list=W.list(v,card,"scroll_tiers",305,487,548,650)
    -- 优先展示当前与后续档位，已领记录仍可查看。
    for j=1,#row.steps do
        local i=(row.index+j-2)%#row.steps+1
        local cell=W.row(list,548,104)
        if j>1 then divider(cell,0,274,508) end
        left(cell,"累计 "..row.steps[i].goal..units[row.k],24,52,155,23)
        prizes(v,cell,row.k,i,219,52)
        local status=i<=row.got and "已领取" or i<=row.endAt and "可领取" or "未达成"
        W.text(cell,status,452,52,149,23,i<=row.got and W.jade or i<=row.endAt and W.gold or "#536D81")
    end
    W.button(card,"scroll_tiers_back","返回任务",305,872,208,66,function()M.show(v)end,"pale")
end
local function go(v,row,close)
    if row.k==7 then
        close()
        return
    end
    local active=v.st.gear.rift and v.st.gear.rift.active
    if active then return v.warn("请先完成当前秘境对局") end
    local ids,have={},false
    for _,id in ipairs(T.cfg[v.volume][row.k].packs) do
        ids[id]=true
        if S.amount(v.st,id)>0 then have=true end
    end
    if have then
        require("hero_scroll_trade").packs(v,v.volume,ids,function()M.show(v)end)
        return
    end
    M.goRift(v,true)
end
function M.goRift(v,missing)
    local rift=require("hero_rift")
    if not rift.unlocked(v.st) then
        local hint=rift.lockHint(v.st)
        return require("hero_item_access_ui").guide(hint,"battle")
    end
    local key="normal"
    if rift.seasonOpen(v.st,v.scrollDay) and (v.st.gear.rift.cleared or 0)>=71 then key="season" end
    v.back()
    v.game.OpenHeroDestination("rift",key)
    if missing then v.warn("暂无对应绘卷包，器灵秘境第72层起有机会获得") end
end
function M.show(v)
    local volume=v.volume
    local state=T.view(v.st,volume)
    local card,close=V.dialog(v,"绘卷任务",1126,nil,644)
    local mask=v.mask
    mask.scrollTasks=true
    local function claim(id)
        if v.volume~=volume or v.mask~=mask then return end
        v.commit({op=id and "taskClaim" or "taskAll",volume=volume,id=id,claimed=state.claimed},
            nil,function() M.show(v) end)
    end
    left(card,S.cfg.volumes[volume].name,42,105,224,29)
    D.word(card,"已领  "..state.claimed.." / "..state.total,477,105,250,43,30,W.ink,nil,"right")
    Blue.art(card,"jb_bg_01",322,574,596,870)
    for j,row in ipairs(state.rows) do
        local y,k=201+(j-1)*124,row.k
        if j>1 then divider(card,y-62,322,554) end
        W.tap(card,"scroll_steps"..k,144,y,208,105,function()tiers(v,row)end)
        left(card,names[k],49,y-23,210,24,row.done and "#486B8C" or W.ink)
        bar(card,145,y+19,193,math.min(row.n,row.step.goal),row.step.goal,24,(k==1 or k==7) and units[k] or "")
        prizes(v,card,k,row.index,306,y)
        if row.done then
            D.put(card,require("ui_atlas_images").checkmark(),486,y,35,35)
            W.text(card,"已领完",550,y,95,23,W.jade)
        elseif row.ready then
            W.button(card,"scroll_get"..k,"领取",524,y,142,61,function()claim(row.step.id)end)
        elseif k==1 then
            local nextV=T.nextLogin(v.st,v.openVolumes)
            W.text(card,nextV==volume and "明日登录" or "前卷登满后",524,y,150,21,"#486B8C")
        else
            W.button(card,"scroll_go"..k,k==7 and "前往" or "去开包",524,y,142,61,function()go(v,row,close)end,"pale")
        end
    end
    if state.ready>0 then
        left(card,"可领取  "..state.ready.."  项",50,1064,264,25)
        W.button(card,"scroll_get_all","一键领取",489,1066,220,75,function()claim()end)
        W.dot(card,585,1036)
    else
        left(card,state.claimed==state.total and "本卷奖励已领完" or state.claimed==0 and "暂无可领取奖励" or "当前奖励已领取",46,1064,274,23,W.jade)
        W.button(card,"scroll_tasks_back","返回绘卷",489,1066,220,75,close,"pale")
    end
end
function M.entry(v,p)
    local state=T.view(v.st,v.volume)
    W.text(p,"任务已领",201,46,114,23,W.ink)
    bar(p,360,46,184,state.claimed,state.total,26)
    W.button(p,"scroll_tasks","本卷任务",581,47,196,69,function()
        v.draw()
        if v.volume then M.show(v) end
    end)
    if state.ready>0 then W.dot(p,667,19) end
end
return M
