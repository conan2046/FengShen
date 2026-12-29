-- 归墟选层与两个分支沿用同一遮罩、返回栈和战斗入口。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local S=require("hero_rift_skin")
local Blue=require("hero_scroll_skin")
local B=require("hero_gear_battle")
local R=require("hero_resources")
local Q=require("hero_depths")
local Drops=require("hero_drops")
local put,rect=D.put,D.rect
local ink,muted,green,gold="#284765","#476788","#136A58","#FFDA88"
local rule=Q.rule
local M={}
local function label(p,s,x,y,w,size,col,align)
    if align=="left" then x=x+w/2 end
    return D.word(p,s,x,y,w,size*1.5,size*1.24,col or ink,nil,align)
end
local function act(opt,p,id,name,x,y,w,h,blue,fn,n)
    local b=put(p,Blue.action("abyss_"..id,name,w,h,blue,fn,n or 32),x,y,w,h)
    S.press(opt,b)
end
local function monster(p,id,x,y,size)
    return put(p,UI.Panel{pointerEvents="none",backgroundImage="image/monster_atlas_spine/icon/"..id..".png",
        backgroundFit="contain"},x,y,size,size)
end
local function countdown(p,v,x,y,w,small,redraw)
    local timer=label(p,"",x,y,w,22,muted,small and "right" or "center")
    local last
    function timer:Update()
        local now=B.now()//1000+28800
        if last==now then return end
        last=now
        local t=((v.week+1)*7-3)*86400-now
        if t<=0 then self.Update=nil;redraw();return end
        local s=("%d天 %02d:%02d:%02d"):format(t//86400,t//3600%24,t//60%60,t%60)
        self:SetText(small and s.." 后重置" or "距本周结束  "..s)
    end
end
function M.tasks(opt,st,v,a,offset)
    local p=a.modal("无尽周任务",984,nil,628)
    label(p,"本周最高  "..v.best.." 波",60,77,246,25,ink,"left")
    countdown(p,v,435,77,270,true,a.redraw)
    rect(p,314,114,544,2,"#91BBD6")
    local rows=Q.config.tasks
    local grid,sc=a.scroll(p,314,516,558,782,#rows*146)
    if offset then sc:SetScrollDirect(0,offset) end
    for i,row in ipairs(rows) do
        local y=(i-1)*146+73
        local taken=v.claims[tostring(row.id)]
        local ready=not taken and v.best>=row.wave
        if ready then rect(grid,279,y,548,138,"#FFF1CC",nil,12) end
        label(grid,"无尽挑战通过第 "..row.wave.." 波",31,y-40,345,24,ink,"left")
        local grants=Drops.fixed(row.rewards,st.actor.profession,{season=v.season})
        for j,item in ipairs(grants) do
            D.reward(opt.root,grid,item,65+(j-1)*83,y+18,68,nil,"abyss_task_item_"..i.."_"..j)
        end
        label(grid,("(%d/%d)"):format(math.min(v.best,row.wave),row.wave),440,y-34,170,22,
            v.best>=row.wave and green or muted)
        if ready then
            act(opt,grid,"claim_"..i,"领取",440,y+20,148,58,false,function()
                a.claim(i,v.week,select(2,sc:GetScroll()))
            end,29)
        else label(grid,taken and "已领取" or "未达成",440,y+20,160,24,taken and green or muted) end
        if i<#rows then rect(grid,279,y+73,522,2,"#C1D9E8") end
    end
    label(p,"每周一重置挑战进度和领取记录",314,944,546,21,muted)
end
function M.endless(opt,v,a)
    if v.lock then opt.notify(v.lock);return end
    local p=a.modal("无尽挑战",876,nil,628)
    countdown(p,v,314,71,505,false,a.redraw)
    rect(p,314,209,550,208,"#D2EDFA","#ADD5EC",16)
    monster(p,"034",160,210,192)
    label(p,"本周最高",409,152,230,24)
    label(p,"第 "..v.best.." 波",409,211,271,46,"#A4571A")
    label(p,"剩余次数  "..v.left.." / "..rule.weekly,409,268,266,23)
    label(p,"本周词缀",60,358,140,27,ink,"left")
    rect(p,383,358,385,2,"#9BC3DE")
    local row=Q.config.chapters[v.chapter]
    local names=require("hero_abyss").cfg.tags
    local n=0
    for _,group in ipairs(row.initPass) do n=n+#group[4] end
    local list=a.scroll(p,314,480,544,225,math.max(n*71,225))
    local j=0
    for _,group in ipairs(row.initPass) do
        for _,id in ipairs(group[4]) do
            local y=38+j*71
            rect(list,76,y,132,44,group[1]==1 and "#78502A" or "#246881",nil,7)
            label(list,names[id].name,76,y,128,22,D.white)
            label(list,a.hints[id],159,y,382,19,ink,"left")
            j=j+1
        end
    end
    rect(p,314,608,524,2,"#A8CBE1")
    label(p,"挑战不消耗密钥，按最高通关波次排行",314,657,548,23,muted)
    act(opt,p,"weekly","周任务",171,765,202,76,true,function()a.tasks()end)
    if v.ready then require("hero_auto_fx").diamond(p,263,730) end
    act(opt,p,"endless_start","开始挑战",431,765,243,76,false,function()a.startExtra("endless")end)
end
function M.tabs(p,h,opt,a,tap,text)
    local function tab(greed,x,name)
        local active=greed==a.greed
        local icon=greed and monster(p,"046",x,h-57,55) or S.glyph(p,13,x,h-57,55)
        if not active then icon:SetStyle{opacity=.76} end
        text(p,name,x,h-16,124,20,active and gold or "#B7E5FC")
        tap(p,greed and "tab_3" or "tab_2",x,h-46,128,89,function()a.switch(greed)end,icon)
    end
    tab(false,518,"归墟深渊")
    tab(true,650,"贪婪深渊")
end
function M.entries(p,h,opt,a,tap,text)
    local y=h-249
    local book=put(p,UI.Panel{backgroundImage="image/book.png",backgroundFit="contain",pointerEvents="none"},76,y-10,62,62)
    text(p,"周任务",76,y+32,108,20,gold)
    if a.v.ready then require("hero_auto_fx").diamond(p,101,y-31,"abyss_week_dot") end
    tap(p,"tasks",76,y,112,96,function()a.tasks()end,book)
    local swords=put(p,UI.Panel{backgroundImage="image/fengshen_ui/arena_blades.png",backgroundFit="contain",
        pointerEvents="none",opacity=a.v.lock and .6 or 1},76,y+89,62,62)
    text(p,"无尽挑战",76,y+131,114,20,a.v.lock and "#CFDAE4" or gold)
    tap(p,"endless",76,y+99,112,96,function()M.endless(opt,a.v,a)end,swords)
end
function M.greed(p,h,opt,st,a,tap,text)
    local dy=(h-1280)*.5
    local y=h-172
    text(p,"贪念宝箱",360,161+dy*.4,420,38,gold)
    text(p,"限时 "..rule.seconds.." 秒",360,209+dy*.4,305,25)
    monster(p,"046",360,397+dy,math.min(326,326+dy))
    S.plate(p,"normal",360,603+dy*1.6,584,92)
    text(p,"每击破一条血条，结算一次奖励",360,603+dy*1.6,528,25)
    text(p,"奖励预览",360,y-397,215,29,gold)
    for _,x in ipairs({187,533}) do rect(p,x,y-397,156,2,"#386783") end
    local items=Drops.fixed({rule.preview[1]},st.actor.profession,{season=a.v.season})
    local grid=a.scroll(p,360,y-311,594,90,#items*100,true)
    for i,row in ipairs(items) do
        local view=require("hero_reward_view").describe(row.itemId)
        local cell=put(grid,UI.Panel{id="abyss_loot_"..i,borderRadius=10,borderWidth=3,
            backgroundColor=view.base,borderColor=view.border,onClick=function(node)
                require("hero_item_access_ui").detail(opt.root,row.itemId,node)
            end},50+(i-1)*100,45,80,80)
        D.icon(cell,row.itemId,38,38,66)
    end
    local piece=require("hero_warehouse").recipe(2009001).costs[1]
    local count=R.balance(st,piece[1])
    rect(p,360,y-187,580,103,"#0B1C35","#315574",14)
    D.icon(p,piece[1],129,y-187,74)
    text(p,R.item(piece[1]).nameCN,261,y-210,144,23,D.white,false,"left")
    text(p,count.." / "..piece[2],388,y-210,109,21,gold)
    require("hero_progress_bar")(p,309,y-165,240,18,math.min(1,count/piece[2]))
    tap(p,"fragment",128,y-187,82,86,function(node)require("hero_item_access_ui").detail(opt.root,piece[1],node)end)
    act(opt,p,"compose","去合成",554,y-187,145,60,true,a.compose,29)
    text(p,"今日剩余  "..a.v.available.." / "..rule.daily.." 次",360,y-81,465,24,gold)
    local face=S.challengeFace(p,360,y,a.v.available>0,"挑战",rule.key,rule.cost)
    tap(p,"greed_start",360,y,274,86,function()
        if a.v.available<1 then opt.notify("今日挑战次数已用完");return end
        if a.v.balance<rule.cost then require("hero_item_access_ui").show(rule.key,rule.cost);return end
        a.startExtra("greed")
    end,face)
end
return M
