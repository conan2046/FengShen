-- 背包只读展示，转化选择与兑换份数保留在弹窗内，确认时重新校验并随 gear 事务写盘。
local W=require("hero_library_widgets")
local D=require("hero_dialog")
local Blue=require("hero_scroll_skin")
local S=require("hero_scrolls")
local C=S.cfg
local V=require("hero_scrolls_ui")
local M={}
local text,tap,btn=W.text,W.tap,W.button
local function stepper(p,x,y,n,limit,set)
    for _,dir in ipairs({-1,1}) do
        local b=tap(p,dir==1 and "scroll_plus" or "scroll_minus",x+dir*79,y,62,61,function()
            set(math.max(1,math.min(n+dir,limit)))
        end)
        D.symbol(b,dir==1 and "plus" or "minus",31,30,48)
    end
    text(p,n,x,y,87,28)
end
local function preview(p,id,name)
    V.prize(p,{itemId=id,count=1},305,203,153)
    text(p,name,305,335,538,29)
end
local function openPack(v,id,back,n,after)
    require("hero_scroll_images").demand(C.packs[id].volume)
    local held=S.amount(v.st,id)
    local card=V.dialog(v,"开启绘卷包",752,back)
    preview(card,id,S.describe(id))
    text(card,"持有 "..held.." 包，本次开启 "..n.." 包",305,404,531,24,W.jade)
    stepper(card,305,496,n,math.min(held,100),function(nextN)openPack(v,id,back,nextN,after)end)
    text(card,"开启后剩余   "..(held-n).." 包",305,584,515,23)
    btn(card,"scroll_cancel","取消",172,672,192,67,back,"pale")
    btn(card,"scroll_open","开启 "..n.." 包",432,672,196,67,function()
        v.commit({op="open",id=id,count=n},nil,after)
    end)
end
function M.havePack(st,opened)
    for _,id in ipairs(S.packs) do
        if C.packs[id].volume<=opened and S.amount(st,id)>0 and require("hero_drops").group(C.packs[id].group) then return true end
    end
end
function M.packs(v,volume,filter,back)
    local card,close=V.dialog(v,"绘卷包",792,back)
    local list=W.list(v,card,"scroll_packs",305,365,554,528)
    local index=0
    for _,id in ipairs(S.packs) do
        local cfg=C.packs[id]
        local held=S.amount(v.st,id)
        if held>0 and (not volume or volume==cfg.volume) and (not filter or filter[id]) then
            local row=W.row(list,554,128)
            Blue.art(row,"js_bg_02",277,64,548,121)
            V.prize(row,{itemId=id,count=held},60,64,88)
            text(row,S.describe(id),248,44,277,22)
            local locked=cfg.volume>v.openVolumes
            local ok=not locked and require("hero_drops").group(cfg.group)
            local hint=locked and ("第 "..C.volumes[cfg.volume].openDay.." 天开放") or
                (ok and ("持有 "..held.." 包") or "暂无掉落配置，已保留")
            text(row,hint,248,87,269,19,ok and W.jade or W.red)
            btn(row,"scroll_unpack"..id,locked and "未开放" or "开启",466,64,127,58,function()
                if locked then return v.warn(S.lockText(cfg.volume)) end
                if not ok then return v.warn("该绘卷包尚不能开启，已保留原物品") end
                openPack(v,id,function()M.packs(v,volume,filter,back)end,1,back)
            end,not ok and "off" or "gold")
            index=index+1
        end
    end
    if index==0 then
        text(card,volume and ("暂无「"..C.volumes[volume].name.."」绘卷包") or "暂无绘卷包",305,287,505,27,W.gold)
        D.link(card,"scroll_pack_go","前往器灵秘境，第72层起有机会获得绘卷包",305,364,555,56,22,function()
            require("hero_scroll_tasks_ui").goRift(v)
        end)
        text(card,"每把钥匙分别判定已开放的卷，各档每日有上限。",305,417,555,22)
    end
    btn(card,"scroll_ok","返回",305,717,210,67,close)
end
local function buy(v,back,n)
    local shop=S.product
    local pack=require("hero_drops").fixed({shop.group},v.st.actor.profession)[1]
    local held=S.amount(v.st,shop.currency)
    local card=V.dialog(v,n and "兑换确认" or "绘卷商店",853,back)
    preview(card,pack.itemId,S.describe(pack.itemId))
    text(card,"开启后随机获得商周风云人物卡",305,410,538,22,W.jade)
    local function confirm(q)buy(v,back,q)end
    if n then stepper(card,305,491,n,held//shop.price,confirm)
    else text(card,"每包  "..shop.price.."  绘卷碎片",305,493,511,26,W.gold) end
    Blue.art(card,"js_bg_02",305,596,522,83)
    local cost=shop.price*(n or 1)
    text(card,"碎片消耗 / 持有",179,596,242,22)
    text(card,cost.." / "..held,434,596,222,22,cost<=held and W.jade or W.red)
    if n then
        text(card,"兑换后剩余 "..(held-cost).." 碎片",305,681,520,21)
        btn(card,"scroll_cancel","取消",174,770,190,66,function()buy(v,back)end,"pale")
        btn(card,"scroll_buy","确认兑换",435,770,205,66,function()
            v.commit({op="buy",id=shop.id,count=n},nil,function()
                openPack(v,pack.itemId,function()M.packs(v)end,n)
            end)
        end)
    else
        text(card,cost>held and "绘卷碎片不足，可转化重复卡获得" or "兑换后可在绘卷包列表中开启",305,682,508,21)
        btn(card,"scroll_exchange","兑换",305,766,225,70,function()
            if cost>held then return v.warn("绘卷碎片不足") end
            confirm(1)
        end,cost>held and "off" or "gold")
    end
end
function M.convert(v,chosen)
    local volume=chosen and chosen.volume or 1
    local frame=chosen and chosen.frame or 0
    local picks={}
    if chosen then picks[tostring(chosen.id)]=S.amount(v.st,chosen.item) end
    local show
    local function confirm(sum,total,commit)
        local card,close=V.dialog(v,"转化确认",433,show)
        text(card,"已选中金色或橙色绘卷",305,135,524,26,W.red)
        text(card,total.." 张可转化为 "..sum.." 绘卷碎片",305,204,534,24)
        text(card,"转化后无法恢复",305,262,546,21)
        btn(card,"scroll_cancel","取消",180,355,190,63,close,"pale")
        btn(card,"scroll_yes","确认转化",432,355,213,63,function()commit(true)end)
    end
    show=function()
        local card=V.dialog(v,"重复转化",975)
        text(card,C.volumes[volume].name,173,124,258,25,W.gold)
        btn(card,"scroll_cycle","切换绘卷",470,124,173,56,function()
            if v.openVolumes<2 then return v.warn(S.lockText(2)) end
            volume=volume%v.openVolumes+1;picks={};show()
        end,v.openVolumes<2 and "off" or "pale")
        for i,q in ipairs({0,2,3,4,5}) do
            local x=86+109*(i-1)
            Blue.tab(card,x,205,V.quality[q] or "全部",frame==q,false,102,52)
            tap(card,"scroll_quality"..q,x,205,104,58,function()frame=q;picks={};show()end)
        end
        Blue.art(card,"js_bg_02",305,463,552,402)
        local list=W.list(v,card,"scroll_duplicates",305,463,520,378)
        local count,row,total,value=0,nil,0,0
        local label=text(card,"",305,789,514,23,W.gold)
        local function totals()
            total,value=0,0
            for k,n in pairs(picks) do
                total=total+n;value=value+n*S.byId[tonumber(k)].value
            end
            label:SetText("已选 "..total.." 张    可得 "..value.." 绘卷碎片")
        end
        for i=(volume-1)*81+1,volume*81 do
            local c=C.cards[i]
            if S.convertible(v.st,c) and (frame==0 or frame==c.frame) then
                if count==0 then require("hero_scroll_images").demand(volume) end
                local held=S.amount(v.st,c.item)
                local key=tostring(c.id)
                if count%2==0 then row=W.row(list,520,367) end
                local x=130+count%2*260
                count=count+1
                local tile=tap(row,"scroll_pick"..c.id,x,153,208,291,function()end)
                V.portrait(tile,c,104,145,204,282,"on",held)
                local check=D.put(tile,require("ui_atlas_images").checkmark(),27,29,44,44)
                local num=text(row,picks[key] or 0,x,329,98,25)
                local function set(n)
                    n=math.min(held,math.max(0,n))
                    picks[key]=n>0 and n or nil
                    check:SetVisible(n>0)
                    num:SetText(tostring(n))
                    totals()
                end
                tile.props.onClick=function()set(picks[key] and 0 or held)end
                check:SetVisible(picks[key]~=nil)
                for _,dir in ipairs({-1,1}) do
                    local b=tap(row,(dir>0 and "scroll_more" or "scroll_less")..c.id,x+dir*76,329,61,63,
                        function()set((picks[key] or 0)+dir)end)
                    D.symbol(b,dir>0 and "plus" or "minus",30,31,45)
                end
            end
        end
        if count==0 then
            text(card,volume>2 and "本卷暂无转化收益，已保留全部卡片" or "当前没有可转化的重复卡",305,455,517,23)
        end
        text(card,"仅转化已激活的重复卡，红色绘卷除外",305,707,515,20)
        totals()
        btn(card,"scroll_shop","绘卷商店",169,883,209,70,function()buy(v,show)end,"pale")
        btn(card,"scroll_submit","转化",438,883,209,70,function()
            if not next(picks) then return v.warn("请选择重复卡") end
            local sum,high=S.quote(v.st,picks)
            local function commit(ok)v.commit({op="convert",picks=picks,confirm=ok})end
            if high then confirm(sum,total,commit) else commit(false) end
        end)
    end
    show()
end
return M
