-- 使用洞府项目的基金原图。详情与列表沿用活动窗口的遮罩、返回、确认及领奖。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local F=require("hero_fund")
local S=require("hero_scroll_skin")
local D=require("hero_dialog")
local Access=require("hero_item_access_ui")
local Battle=require("hero_gear_battle")
local dot=require("hero_auto_fx").diamond
local tile=require("hero_icon")
local put,word=D.put,D.word
local ink,pale,accent,jade,white="#244B75","#537393","#AC4616","#1B725B","#FFFFFF"
local M={}
local function art(p,n,x,y,w,h,edge)
    local b=put(p,UI.Panel{backgroundImage=("atlas:hero_fund:txz_ys_%02d"):format(n),
        backgroundFit=edge and "sliced" or "fill",backgroundSlice=edge,pointerEvents="none"},x,y,w,h)
    if edge then b.atlasSliceScale=1.5 end
end
local function tab(p,id,x,y,w,label,on,click)
    local b=put(p,UI.Panel{id=id,onClick=click},x,y,w,52)
    S.art(b,on and "js_btn_02" or "js_btn_03",w/2,26,w,52)
    word(b,label,w/2,25,w-12,42,25,on and "#985719" or white,not on and "#267FAB" or nil)
    return b
end
local function scroll(p,opt,id,y,h,total,offset)
    local s=put(p,UI.ScrollView{id=id,scrollY=true,showScrollbar=false,bounces=false},333,y+h/2,630,h)
    opt.setupScroll(s)
    local body=UI.Panel{width=945,height=total*1.5,flexShrink=0,pointerEvents="box-none"}
    s:AddChild(body)
    s:SetScrollDirect(0,math.max(0,math.min(offset or 0,(total-h)*1.5)))
    return s,body
end
local function state() return GD.main.heroResources end
local function balance() return tonumber(state().items[tostring(F.coupon)]) or 0 end
local stageNames={"第一阶","第二阶","第三阶"}
local function stage(t) return stageNames[t.stage] or "第"..t.stage.."阶" end
local function award(c,p,t,r,track,grant,x,y,index)
    local frame=c.p
    local paid=track=="paid"
    local got=r[track]
    local locked=paid and not c.active
    local can=r.met and not got and not locked
    local size=paid and 88 or 96
    local id="fund_"..track.."_"..r.row.id.."_"..index
    local b=D.prize(p,grant,x,y,size,id,function(cell)
        if not c.ready() or c.tier~=t or c.p~=frame then return end
        if can then
            c.take{kind="fundClaim",tier=t.id,track=track,prize=r.row.id}
        else
            require("hero_item_access_ui").detail(c.opt.root,grant.itemId,cell)
        end
    end)
    local mid=size/2
    if locked or got then
        D.rect(b,mid,mid,size-2,size-2,got and {35,20,22,136} or {65,41,35,86},nil,4)
        if locked then art(b,3,mid,mid-2,31,39)
        else word(b,"已领取",mid,mid-2,size-6,38,21,"#F6FFDB","#295944") end
    elseif can then
        art(b,10,mid,mid,size+16,size+16,{24,24,24,24})
        dot(b,size-4,6,id.."_red")
    end
end
local goals={
    [2]={"前往征战提升角色等级","battle"},[3]={"提升天命等级","world"},
    [5]={"征战 · 通关封神路","battle"},[10]={"器灵秘境 · 普通模式","normal"},
    [27]={"挑战封神擂台","arena"},[52]={"收集封神灵宝","seek"},
    [119]={"装配器灵提升秘境灵韵","powerTrain"},[120]={"器灵秘境 · 蚀梦模式","season"},
    [192]={"前往洞府喂养坐骑","mount"},
}
local function detail(c,v,offset)
    local t,p=v.tier,c.p
    local season=t.season>0
    c.active=v.active
    art(p,season and 12 or 11,333,187,644,223)
    art(p,season and 16 or 15,168,187,season and 203 or 199,season and 185 or 191)
    word(p,t.name,467,145,302,57,39,"#FFF6BA",season and "#115D4C" or "#9F351E")
    local goal=goals[t.rows[1].cond[1]]
    D.link(p,"fund_goal",goal[1],467,207,296,51,23,function()
        if c.p==p and c.ready() then Access.go(goal[2]) end
    end,"#FFF9DB","#31547D")
    word(p,v.progress,467,258,291,41,21,season and "#134E46" or "#762E1C")
    local chain=F.byTier[t.id]
    local multi=#chain>1
    if multi then
        local dx=618/#chain
        for i,other in ipairs(chain) do
            local b=tab(p,"fund_stage_"..other.id,333+(i-(#chain+1)/2)*dx,331,dx-7,stage(other),other==t,function()
                if c.ready() and c.p==p and t~=other then c.draw(other) end
            end)
            if F.status(state(),other).ready then dot(b,dx-19,6,"stage_red_"..other.id) end
        end
    end
    local y=multi and 397 or 337
    art(p,1,134,y,216,58,{12,30,12,30})
    art(p,2,444,y,388,58,{12,36,12,36})
    word(p,"基础奖励",134,y,205,45,25,ink)
    word(p,"超值奖励",444,y,244,45,25,"#914321")
    if not v.active then art(p,3,527,y-2,25,32) end
    if not offset then
        local first
        for i,r in ipairs(v.rows) do
            if r.ready then first=i;break end
            if not first and not r.met then first=i end
        end
        offset=((first or #v.rows)-1)*111*1.5
    end
    local body
    c.list,body=scroll(p,c.opt,"fund_rewards",y+32,952-y,#v.rows*111,offset)
    for i,r in ipairs(v.rows) do
        local cy=55+(i-1)*111
        -- 让原图的左右栏分界与进度轴重合。左侧平色区加宽，保留描边。
        art(body,season and 9 or 8,315,cy,612,109)
        D.rect(body,201,cy,48,105,season and "#F6FAE9" or "#FDF2E1",nil,0)
        if i>1 then art(body,r.met and 7 or 6,225,cy-40,7,32) end
        if i<#v.rows then art(body,v.rows[i+1].met and 7 or 6,225,cy+40,7,32) end
        art(body,r.met and 4 or 5,225,cy,71,74)
        word(body,F.label(r.row),225,cy,59,38,19,white,r.met and "#A74C26" or "#685D55")
        local free=F.prizes(t,r.row.free)
        award(c,body,t,r,"free",free[1],116,cy,1)
        local paid=F.prizes(t,r.row.paid)
        for j,g in ipairs(paid) do
            award(c,body,t,r,"paid",g,#paid==1 and 395 or 322+113*(j-1),cy,j)
        end
        local label=r.ready and "可领取" or not r.met and "未达成" or "已领取"
        word(body,label,542,cy,110,39,22,r.ready and accent or not r.met and "#897769" or jade)
    end
    if v.active then
        word(p,"本阶超值奖励已激活",333,1015,590,45,25,jade)
        word(p,"点击奖励图标领取对应档奖励",333,1055,575,40,21,ink)
    else
        D.icon(p,F.coupon,61,1030,61)
        require("hero_item_access_ui").hit(p,F.coupon,172,1030,289,72,t.price)
        word(p,"持有广告券  "..balance(),217,1015,236,37,23,ink,nil,"left")
        word(p,"基础奖励可免费领取",217,1049,236,35,20,pale,nil,"left")
        put(p,S.action("fund_activate",t.price.." 广告券激活",277,75,false,function()
            if c.p~=p or not c.ready() then return end
            if balance()<t.price then return require("hero_item_access_ui").coupon(t.price) end
            local box,close=c.confirm()
            word(box,t.name.." · "..stage(t).."激活即得",273,101,478,40,25,ink)
            local g=F.prizes(t,{t.drop})
            for j,item in ipairs(g) do D.prize(box,item,273+(j-(#g+1)/2)*95,178,83) end
            D.icon(box,F.coupon,101,263,43)
            word(box,"消耗 "..t.price.." 张广告券    持有 "..balance().." 张",296,262,386,43,23,ink)
            S.button(box,"fund_cancel","取消",163,335,true,close)
            S.button(box,"fund_buy","确认激活",383,335,false,function()
                if close() then c.take{kind="fundActivate",tier=t.id,price=t.price} end
            end)
        end,27),484,1033,277,75)
    end
end

local function directory(c,offset)
    local p=c.p
    local seasonal,why,target=F.season(state(),Battle.day())
    local rows,red={},{}
    for _,chain in ipairs(F.groups) do
        if chain.season==0 or seasonal then
            local v=F.group(state(),chain)
            if v.ready then red[chain.season]=true end
            if c.season==chain.season then rows[#rows+1]=v end
        end
    end
    for i=0,1 do
        local b=tab(p,"fund_tab_"..i,193+280*i,114,270,i==0 and "常驻基金" or "蚀梦基金",c.season==i,function()
            if c.p==p and c.ready() and c.season~=i then c.season=i;c.draw() end
        end)
        if red[i] then dot(b,254,6,"fund_tab_red_"..i) end
    end
    if #rows==0 then
        if target then
            local function go() if c.p==p and c.ready() then Access.go(target) end end
            D.link(p,"fund_unlock_go",Access.linkText(target),333,528,500,58,28,go)
            put(p,UI.Panel{id="fund_unlock_condition",onClick=go},333,586,602,56)
        end
        word(p,why or "当前没有可用基金",333,target and 586 or 558,610,55,25,pale)
        return
    end
    local body
    c.list,body=scroll(p,c.opt,"fund_list",155,882,#rows*147,offset)
    for i,v in ipairs(rows) do
        local t=v.tier
        local b=put(body,UI.Panel{id="fund_entry_"..t.id,onClick=function()
            if c.p~=p or not c.ready() then return end
            c.offset=select(2,c.list:GetScroll())
            c.draw(t)
        end},315,73+(i-1)*147,604,135)
        art(b,c.season==1 and 9 or 8,302,67.5,604,135)
        put(b,tile("rewards",t.icon,160.5),85,67,107,107)
        word(b,t.name,319,46,230,45,30,c.season==1 and jade or "#914321",nil,"left")
        word(b,goals[t.rows[1].cond[1]][1],319,92,230,37,22,"#63442D",nil,"left")
        local status=v.done and "已领完" or v.active and "已激活" or #F.byTier[t.id]>1 and stage(t) or ""
        local cy=status~="" and 95 or 68
        word(b,status,507,44,142,40,22,"#794B24")
        S.actionFace(b,507,cy,138,52,false)
        S.actionLabel(b,"查看",507,cy-2,128,45,22,false)
        if v.ready then dot(b,569,cy-22,"fund_red_"..t.id) end
    end
    word(p,#rows>6 and "向上滑动查看更多基金" or "蚀梦进度与常驻进度分别记录",333,1063,564,38,21,pale)
end
function M.open(center,opt,ready,confirm,submit,exit)
    local c={opt=opt,ready=ready,confirm=confirm,season=0}
    local function back()
        if not ready() then return end
        if c.tier then c.draw(nil,c.offset) else exit() end
    end
    -- 同一页可能在征战结算后新增达标行。仅当领取状态改变时按原位置重绘。
    local function marks()
        local st=state()
        local parts={}
        local seasonal=F.season(st,Battle.day())
        for _,chain in ipairs(F.groups) do
            if chain.season==0 or seasonal then
                for _,t in ipairs(chain) do
                    local v=F.status(st,t)
                    if v.ready then
                        for _,r in ipairs(v.rows) do
                            if r.ready then parts[#parts+1]=t.id.."/"..r.row.id end
                        end
                    end
                end
            end
        end
        return table.concat(parts,",")
    end
    local previous
    function c.draw(t,offset)
        center:ClearChildren()
        c.tier,c.list=t,nil
        c.p=S.titledCard(center,360,640,666,1110,"fund_window",t and t.name or "成长基金","fund_close",back,68)
        if t then detail(c,F.status(state(),t),offset) else directory(c,offset) end
        previous=marks()
    end
    function c.take(req)
        if not ready() or not c.tier or c.tier.id~=req.tier then return end
        local pos=select(2,c.list:GetScroll())
        if submit(req) then c.draw(c.tier,pos) end
    end
    c.draw()
    return back,function()
        if ready() and previous~=marks() then c.draw(c.tier,select(2,c.list:GetScroll())) end
    end
end
return M
