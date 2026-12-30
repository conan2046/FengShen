-- 归墟按全局层号连续浏览，章节只用于开放条件与章节奖励。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local S=require("hero_rift_skin")
local H=require("hero_realm_skin")
local R=require("hero_resources")
local M={}
local Abyss=require("hero_abyss")
local cfg=Abyss.cfg
local keyId=cfg.keyId
local hints={
    [70054]="每2秒补充4层直伤盾，多段攻击破盾",
    [70055]="每次受直伤叠加50%减伤，各持续1秒",
    [70056]="每次被施加持续伤害，回复已损生命的10%",
    [70057]="最终暴击伤害抵抗提高95%",
    [70058]="最终附加伤害抵抗提高95%",
    [70059]="最终持续伤害抵抗提高95%",
    [70060]="受击时反击，造成攻击力80%的荆棘伤害",
    [70061]="反射400%核心暴击伤害，冷却6秒",
    [70076]="每半秒增加5层，命中一次削去1层",
    [70077]="火系抗性提高500%",[70078]="冰系抗性提高500%",
    [70079]="雷系抗性提高500%",[70080]="物理抗性提高500%",
    [70081]="击中时会清除敌方负面效果，冷却4.5秒",
    [70082]="附伤概率降低100%",[70086]="暴击降低100%",
    [70087]="闪避降低270%，命中提高90%",
    [70088]="每层每秒恢复5%生命，施加持续伤害削2层",
    [70089]="持续叠加增伤、急速与减伤，控制削2层",
    [70090]="单次伤害达到最大生命的5%削2层",
    [70200]="用治疗抵消相当于最大生命200%的吸收量",
    [70201]="15秒内将首领生命压至20%打断引导",
    [70202]="16秒内对仪式目标眩晕、冻结或击飞5次",
    [70203]="20秒内持盾达到10秒解除诅咒",
}
local put,rect=D.put,D.rect
local gold,grey={255,215,134,255},{176,188,203,255}
function M.menu(st)
    local keys=R.balance(st,keyId)
    local cost=cfg.costs[math.min(Abyss.passed(st)+1,#cfg.costs)]
    return {label=R.item(keyId).nameCN.." "..keys,empty=keys<cost}
end

function M.create(p,opt,st,leave,text,actions)
    local extra=require("hero_depths_ui")
    actions.hints=hints
    local keyId=actions.greed and require("hero_depths").rule.key or cfg.keyId
    local height=p.props.height/1.5
    local top=p.props.top/1.5
    local actionY=height-176
    -- 标题下直接排整行，屏高只改变可见行数。
    local listTop,step=89,106
    local visible=math.max(1,math.floor((actionY-127-listTop)/step))
    local listH=visible*step
    local keys=R.balance(st,keyId)
    local function tap(host,id,x,y,w,h,fn,face)
        local node=put(host,UI.Panel{id="abyss_"..id,onClick=fn},x,y,w,h)
        S.press(opt,node,face)
    end
    require("ui_atlas_images").prefetch({"hero_camp"})
    local function sky(host,width,top)
        local h=width*1516/720
        return put(host,UI.Panel{backgroundImage="atlas:hero_camp:islands",backgroundFit="contain",pointerEvents="none"},
            width/2,top+h/2,width,h)
    end
    local slices=require("evolution_image_slices")
    -- 720 宽实显尺寸。上部海景和底部浪花等比绘制，只拉伸中间深水。
    local bg=put(p,UI.Panel{backgroundImage="image/ui_bg/abyss_night.jpg",backgroundFit="sliced",
        backgroundSlice={465,0,160,0},pointerEvents="none"},360,opt.sh/3-top,720,opt.sh/1.5)
    function bg:RenderSlicedImage(vg,handle,iw,ih,l,edge,radius,tint,opacity)
        local k=l.w/iw
        local upper,lower=edge[1],edge[3]
        local last=l.y+l.h
        slices.Draw(vg,handle,iw,ih,{0,0,iw,iw},{0,upper,ih-lower,ih},
            {l.x,l.x,l.x+l.w,l.x+l.w},{l.y,l.y+upper*k,last-lower*k,last},tint,opacity)
    end
    H.titlePlate(p,actions.greed and "贪婪深渊" or "归墟深渊",360,43)
    local help=D.symbol(p,"help",27,43,40)
    tap(p,"help",27,43,54,68,actions.help,help)
    local passed,current=Abyss.passed(st),Abyss.current(st)
    local home=current or cfg.floors[#cfg.floors]
    S.part(p,"ticket",118,43,124,44)
    D.icon(p,keyId,78,43,32)
    text(p,tostring(keys),116,43,50,keys>=1000 and 16 or 22)
    local plus=D.symbol(p,"plus",158,43,35)
    tap(p,"key",118,43,126,64,function() require("hero_item_access_ui").open(opt,keyId) end,plus)
    rect(p,360,height-96,664,1.5,{93,165,175,125})
    require("hero_fullscreen").back(p,opt,"abyss_back",leave,height-46)
    extra.tabs(p,height,opt,actions,tap,text)
    if actions.greed then return extra.greed(p,height,opt,st,actions,tap,text) end
    extra.entries(p,height,opt,actions,tap,text)
    local function medallion(id,y,label,fn)
        local holder=S.face(p,644,y,92,94)
        if id=="rank" then
            require("hero_entry_icons").rank(holder,46,37,62)
        else
            S.part(holder,"cinnabar",46,37,64,66)
            put(holder,require("hero_icon")("rewards",121,78),46,37,52,52)
        end
        text(p,label,644,y+31,105,20,gold)
        tap(p,id,644,y,110,96,fn,holder)
    end
    local levels
    local count=#cfg.floors
    local function rewards(only)
        local _,y=levels.scrollView_:GetScroll()
        local index=math.min(count,math.max(1,math.floor(y/(step*1.5)+visible/2)+1))
        local chapter=cfg.chapters[(only or cfg.floors[index]).chapter]
        local card,mask=actions.modal(only and "奖励预览" or "章节奖励",566,nil,616,-28)
        local ids=chapter.levels
        local title=only and "第 "..only.id.." 层" or "第 "..ids[1].." 至 "..ids[#ids].." 层"
        text(card,"挑战"..title.."可获得以下奖励",308,74,520,22,D.ink,true)
        rect(card,308,313,536,416,{202,157,94,44},{165,104,48,105},8)
        local items=Abyss.preview(st,chapter.id,only and only.id)
        if #items==0 then
            text(card,"暂无奖励预览",308,313,450,22,D.ink,true)
            return
        end
        local rows={}
        for i=1,#items,5 do rows[#rows+1]=i end
        local View=require("hero_reward_view")
        local Reward=require("hero_reward_ui")
        local Access=require("hero_item_access_ui")
        local function bind(cell,start)
            if cell.row then cell.row:Destroy() end
            cell.row=put(cell,UI.Panel{pointerEvents="box-none"},258,50,516,100)
            for i=start,math.min(start+4,#items) do
                local id=items[i]
                local v=View.describe(id)
                local slot=put(cell.row,UI.Panel{id="abyss_drop_"..i,onClick=function(anchor)
                    if v.spirit then
                        require("hero_spirit_ui").bookPreview(opt,mask,id,opt.sw/1.5,opt.sh/1.5)
                    else
                        Access.detail(opt.root,id,anchor)
                    end
                end},58+(i-start)*100,50,80,80)
                if not v.spirit then rect(slot,40,40,80,80,v.base,v.border,9) end
                local size=v.spirit and 80 or 64
                put(slot,Reward.itemIcon(v,size*1.5,80),40,40,size,size)
            end
        end
        local grid=UI.VirtualList{id="abyss_drops",data=rows,itemHeight=150,width=774,height=600,
            createItem=function()return UI.Panel{width=774,height=150,pointerEvents="box-none"}end,
            bindItem=bind,showScrollbar=false,poolBuffer=1}
        put(card,grid,308,313,516,400)
        opt.setupScroll(grid.scrollView_)
    end
    medallion("rewards",actionY-73,"章节奖励",function()rewards()end)
    medallion("rank",actionY+26,"排行榜",actions.rank)
    local function showChallenge(row)
        local card,mask=actions.modal("第 "..row.id.." 层",652)
        require("hero_item_access_ui").bindShopReturn(card,function()actions.returnToFloor(row.id)end)
        local frame=put(card,UI.Panel{overflow="hidden",pointerEvents="box-none",borderRadius=9},323,233,578,334)
        sky(frame,578,-103)
        rect(frame,289,26,578,52,{21,22,33,206})
        text(frame,"限时 "..row.seconds.." 秒   ·   推荐秘境灵韵 "..row.rank.." 级",289,26,540,22,gold)
        local tags={}
        for _,entry in ipairs(row.initPass) do
            for _,id in ipairs(entry[4]) do tags[#tags+1]={id=id,name=cfg.tags[id].name,side=entry[1]==1 and "金吒" or "首领"} end
        end
        local many=#tags>3
        local h=many and 120 or 94
        rect(frame,289,334-h/2,578,h,{30,23,28,235})
        text(frame,"深渊词缀",#tags==2 and 97 or 71,334-h/2,135,22,gold)
        rect(frame,289,132,566,99,{30,23,28,202},nil,8)
        local side=text(frame,"",289,111,550,19,gold)
        local effect=text(frame,"",289,152,552,17)
        local function describe(tag)
            side:SetText(tag.side.." · "..tag.name.."    点词缀查看")
            effect:SetText(hints[tag.id])
        end
        describe(tags[#tags])
        for i,tag in ipairs(tags) do
            local x=#tags==2 and 249+(i-1)*160 or 205+((i-1)%3)*139
            local y=many and 248+((i-1)//3)*51 or 287
            rect(frame,x,y,132,42,i%2==1 and {27,101,125,255} or {132,82,31,255},nil,5)
            text(frame,tag.name,x,y,129,21)
            tap(frame,"tag_"..i,x,y,132,44,function() describe(tag) end)
        end
        require("hero_detail_ui").cost(card,keyId,row.cost,keys,323,451,428,41)
        text(card,row.id==passed and "重战胜利扣密钥并计次，不重复发放首通奖励" or "战败、超时或退出不扣密钥",323,507,529,21,D.ink,true)
        S.press(opt,D.button(card,"abyss_start","开始挑战",323,574,false,function()
            if keys<row.cost then return require("hero_item_access_ui").show(keyId,row.cost) end
            actions.start(row.id,mask)
        end))
    end
    local function lockText(row)
        local lock=Abyss.locked(row,passed,actions.age)
        if lock and passed<row.unlock and actions.age>=cfg.chapters[row.chapter].openTime then
            return "通关第 "..row.unlock.." 层解锁"
        end
        return lock
    end
    local function bind(cell,row,id)
        if cell.box then cell.box:Destroy() end
        local list=put(cell,UI.Panel{pointerEvents="box-none"},279.5,step/2,559,step)
        cell.box=list
        local lock=lockText(row)
        local repeatable=id==passed and require("hero_duobao").open(st)
        local active=(current==row or repeatable) and not lock
        local col=active and gold or lock and grey or D.white
        local y=step/2
        local status=lock or (repeatable and "重战计次" or id<=passed and "已通关" or "可挑战")
        S.plate(list,active and "red" or lock and "locked" or "normal",280,y,active and 536 or 516,active and 103 or 95)
        text(list,"第 "..row.id.." 层",108,y,142,25,col)
        text(list,"推荐秘境灵韵 "..row.rank.." 级",293,y-16,229,21,col)
        text(list,status,293,y+17,224,18,active and D.white or col)
        local icon=S.glyph(list,44,462,y,72)
        text(list,"预览",462,y,80,19)
        tap(list,"preview_"..id,462,y,101,90,function()rewards(row)end,icon)
        tap(list,"level_"..id,212,y,380,94,function()
            if active then showChallenge(row) else opt.notify(status) end
        end)
    end
    levels=UI.VirtualList{id="abyss_levels",width=559*1.5,height=listH*1.5,itemHeight=step*1.5,
        data=cfg.floors,createItem=function()return UI.Panel{width=559*1.5,height=step*1.5,pointerEvents="box-none"}end,
        bindItem=bind,showScrollbar=false,poolBuffer=1}
    put(p,levels,360,listTop+listH/2,559,listH)
    opt.setupScroll(levels.scrollView_)
    local offset=math.max(0,math.min(count-visible,home.id-1-visible//2))
    levels.scrollView_:SetScrollDirect(0,offset*step*1.5)
    local lock=lockText(home)
    local enabled=current and not lock
    local hint=not current and "归墟深渊已全部通关" or lock or "限时 "..home.seconds.." 秒   ·   胜利后扣除密钥"
    rect(p,360,actionY-125,664,1.5,{93,165,175,110})
    text(p,hint,360,actionY-96,450,23,gold)
    local button=S.challengeFace(p,360,actionY,enabled,"挑战",keyId,home.cost)
    tap(p,"challenge",360,actionY,273,86,function()
        if enabled and keys<home.cost then return require("hero_item_access_ui").show(keyId,home.cost) end
        if enabled then showChallenge(home) else opt.notify(hint) end
    end,button)
    actions.home=function()
        levels.scrollView_:SetScrollDirect(0,offset*step*1.5)
    end
    if actions.offset then levels.scrollView_:SetScrollDirect(0,actions.offset) end
    local resume=actions.resumeFloor and cfg.floors[actions.resumeFloor]
    if resume and not lockText(resume) then showChallenge(resume) end
end
return M
