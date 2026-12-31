local UI=require("urhox-libs/UI")
local W=require("hero_library_widgets")
local D=require("hero_dialog")
local L=require("hero_library")
local Blue=require("hero_scroll_skin")
local View=require("hero_reward_view")
local C=L.cfg
local M={}
local book=L.book
local function friend(v,s) return v.p.friends[tostring(s.id)] end
local function ready(v,s)
    local f=friend(v,s)
    if f then return f.level>f.claimed end
    return L.canInvite(v.st,s)
end
function M.dot(v)
    if v.packet then return true end
    for _,s in ipairs(C.sages) do if ready(v,s) then return true end end
    return false
end
function M.order(v)
    local rows={}
    for _,s in ipairs(C.sages) do
        local score=friend(v,s) and 1 or L.canInvite(v.st,s) and 2 or 0
        rows[#rows+1]={s=s,score=score*100+s.quality}
    end
    table.sort(rows,function(a,b)
        if a.score~=b.score then return a.score>b.score end
        return a.s.id<b.s.id
    end)
    return rows
end
local specials={
    [14]={"主线战利品每日上限",true},
    [15]={"牧场每次扫荡额外获得封神石"},
    [16]={"擂台每胜一场额外获天羽的概率",true},
    [17]={"升星材料或放逐返还引魂玉",true},
    [19]={"寻幽镜恢复上限"},
    [36]={"每日红包"}
}
local function detail(v,pos,story)
    local row=v.order[pos]
    if not row then return end
    local s=row.s
    v.pos=pos
    local f=friend(v,s)
    local card,close=W.dialog(v,"仙师结缘",822)
    local function turn(step)
        local i=pos+step
        if v.order[i] then v.slot,v.mode=1,nil;detail(v,i) end
    end
    W.text(card,s.name,306,106,361,30,W.gold)
    W.art(card,"fx_ring",306,213,161)
    W.art(card,book(s),306,213,149)
    if pos>1 then W.pageArrow(card,"prev",-1,80,213,function()turn(-1)end) end
    if v.order[pos+1] then W.pageArrow(card,"next",1,532,213,function()turn(1)end) end
    local function attributes()
        local a=L.bonus(s,f and f.level or 0)
        local rows={}
        for i,b in ipairs(a) do
            local name=require("hero_attributes").definition(b.type).nameCN
            rows[i]={name,"+"..(i<=#s.attrs and tostring(b.up) or W.percent(b.up))}
        end
        local title=f and "当前属性  ·  好感 "..f.level.." 级" or "属性预览  ·  邀约后生效"
        require("hero_detail_ui").attributes(v.opt,{{title=title,rows=rows}},function(h)
            local p=W.dialog(v,"仙师属性",h)
            local function back() detail(v,pos) end
            v.mask.props.onClick=back
            v.mask:FindById("yx_close").props.onClick=back
            return p
        end)
    end
    W.button(card,"attrs","属性",511,110,96,46,attributes,"pale")
    W.button(card,"story","生平",101,110,96,46,function()detail(v,pos,true)end,"pale")
    if story then
        local function back()detail(v,pos)end
        v.mask.props.onClick=back
        v.mask:FindById("yx_close").props.onClick=back
        W.text(card,f and "好感 "..f.level.." 级" or "尚未结缘",306,318,287,24,W.jade)
        Blue.art(card,"js_bg_02",306,528,526,300)
        W.text(card,"仙师生平",306,422,440,26,W.gold)
        local line1,line2=C.stories[s.id].story:match("^([^|]+)|(.+)$")
        W.text(card,line1,306,482,508,math.min(22,math.floor(498/utf8.len(line1))))
        W.text(card,line2,306,521,508,math.min(22,math.floor(498/utf8.len(line2))))
        local label=specials[s.special[1]]
        if label then
            local up=L.effect(s,f and f.level or 0)
            W.text(card,(f and "" or "邀约后  ")..label[1].." +"..(label[2] and ("%g%%"):format(up/100) or up),
                306,618,509,21,W.jade)
        else
            W.text(card,"赠礼提升好感，可在属性页查看加成",306,618,508,21,W.jade)
        end
        W.button(card,"story_back","返回结缘",306,747,206,67,back,"gold")
        return
    end
    if not f then
        local ok,hint=L.canInvite(v.st,s)
        W.text(card,"邀约条件",306,351,490,26,W.gold)
        if s.unlock[1]==21 then
            local id=s.unlock[2]
            require("hero_detail_ui").cost(card,id,s.unlock[3],v.st.items[tostring(id)] or 0,306,496,440,65,26)
        else
            W.text(card,hint,306,415,485,24,ok and W.jade or W.red)
        end
        local target,tip
        if not ok and s.unlock[1]==39 then
            local arena=require("hero_arena")
            if arena.unlocked(v.st) then
                target="arena"
                tip="主动挑战或复仇获胜计入，守擂不计入"
            else
                W.text(card,(arena.lockHint(v.st)),306,504,538,21)
            end
        elseif not ok and s.unlock[1]==40 then
            target="farm"
            tip="在灵田招募仆役，已派工和闲置均计入"
        end
        if s.special[1]==36 then tip="参悟神像获得信物，邀约后每日领红包，去仓库开金锭" end
        W.text(card,tip or "结缘后可赠礼提升好感，领取回礼",306,654,528,21)
        local label=target=="arena" and "前往擂台" or target=="farm" and "前往灵田" or "邀约"
        W.button(card,"invite",label,306,743,215,65,function()
            if target then
                v.back()
                return v.game.OpenHeroDestination(target)
            end
            if not ok and s.unlock[1]==21 then return require("hero_item_access_ui").show(s.unlock[2],s.unlock[3]) end
            if not ok then return v.warn(hint) end
            v.commit({op="invite",id=s.id},"friend")
        end,(ok or target) and "gold" or "off")
        return
    end
    local nextLevel=f.level<s.maxLevel and C.levels[f.level+1]
    W.text(card,"好感 "..f.level.." 级",306,318,287,24,W.jade)
    W.bar(card,306,359,438,30,nextLevel and f.exp/nextLevel.cost or 1)
    D.progressText(W.text(card,nextLevel and f.exp.." / "..nextLevel.cost or "已达当前上限",306,359,342,18,W.paper,W.ink))
    local width=#s.gifts==4 and 132 or 164
    for i,a in ipairs(s.gifts) do
        local x=306+(i-(#s.gifts+1)/2)*width
        local selected=i==v.slot
        Blue.art(card,selected and "jb_btn_02" or "js_bg_02",x,479,width-8,174)
        D.icon(card,a[1],x,435,62)
        W.text(card,View.describe(a[1]).name,x,484,width-13,17)
        W.text(card,"×"..(v.st.items[tostring(a[1])] or 0),x,510,width-13,17)
        W.text(card,"好感 +"..a[2],x,538,width-13,18,W.jade)
        W.tap(card,"gift"..i,x,479,width-8,174,function()v.slot=i;detail(v,pos)end)
        require("hero_item_access_ui").hit(card,a[1],x,435,70,70,L.giftCount(s,f,i,v.mode))
    end
    local count=L.giftCount(s,f,v.slot,v.mode)
    local a=s.gifts[v.slot]
    if nextLevel then
        require("hero_detail_ui").cost(card,a[1],count,v.st.items[tostring(a[1])] or 0,202,605,305,42,20)
        W.text(card,"好感 +"..a[2]*count,459,605,192,20,W.jade)
        for i,m in ipairs({"ten","level"}) do
            W.check(card,m,i==1 and "赠送十份" or "赠至下级",62,704+(i-1)*54,v.mode==m,function()
                if v.mode==m then v.mode=nil else v.mode=m end
                detail(v,pos)
            end)
        end
    end
    W.text(card,"可领回礼 "..(f.level-f.claimed).." 份",306,653,513,20,W.gold)
    W.button(card,"send","赠礼",306,734,138,62,function()
        if not nextLevel then return v.warn("已达当前好感上限") end
        if (v.st.items[tostring(a[1])] or 0)<count then return require("hero_item_access_ui").show(a[1],count) end
        v.commit({op="gift",id=s.id,count=count,slot=v.slot,toLevel=v.mode=="level",level=f.level,exp=f.exp},"friend")
    end,nextLevel and "gold" or "off")
    W.button(card,"return","领取回礼",481,734,158,62,function()
        if f.claimed>=f.level then return v.warn("暂无可领回礼") end
        v.commit({op="returnGift",id=s.id},"friend")
    end,f.level>f.claimed and "gold" or "off")
    if f.level>f.claimed then W.dot(card,551,707) end
end
local rowHeight=291
local function sageRow(v,cell,first)
    if cell.row then cell.row:Destroy() end
    local p=D.put(cell,UI.Panel{pointerEvents="box-none"},360,rowHeight/2,720,rowHeight)
    cell.row=p
    for col=0,2 do
        local pos=first+col
        local row=v.order[pos]
        if not row then break end
        local s=row.s
        local x,y=144+col*216,rowHeight/2
        local f=friend(v,s)
        local ok,hint,short=L.canInvite(v.st,s)
        Blue.art(p,"qc_bg_02",x,y,196,269)
        local face=Blue.art(p,"js_bg_02",x,y-29,173,194)
        if not (f or ok) then face:SetStyle{imageTint={200,207,217,255}} end
        W.text(p,s.name,x,y-102,164,23)
        W.art(p,"fx_ring",x,y-16,135):SetStyle{opacity=.47}
        W.art(p,book(s),x,y-13,136,132):SetStyle{opacity=(f or ok) and 1 or .55}
        if not f and not ok then W.art(p,"lock",x+48,y+36,40) end
        D.rect(p,x,y+94,164,46,f and "#22598C" or ok and "#A7611D" or "#586B82",nil,9)
        W.text(p,f and "好感 "..f.level.." 级" or ok and "可邀约" or short or hint,x,y+94,153,19,W.paper)
        if ready(v,s) then W.dot(p,x+85,y-121) end
        W.tap(p,"sage"..s.id,x,y,196,269,function()v.slot,v.mode=1,nil;detail(v,pos)end)
    end
end
function M.show(v,p)
    local total=0
    for _,f in pairs(v.p.friends) do total=total+f.level end
    require("hero_realm_skin").titlePlate(p,"总好感等级  "..total,360,153,356,32)
    if L.privilege(v.st,36)>0 then
        W.button(p,"packet",v.packet and "每日红包" or "今日已领",613,153,143,53,function()
            if not v.packet then return v.warn("今日已领取，明日再来") end
            v.commit({op="packet"})
        end,v.packet and "gold" or "off")
        if v.packet then W.dot(p,676,130) end
    end
    W.text(p,"赠礼提升好感，领取仙师回礼",360,212,510,20,W.paper,W.ink)
    local top=230
    local h=v.height-92-top
    local rows={}
    for first=1,#v.order,3 do rows[#rows+1]=first end
    local list=UI.VirtualList{id="yx_sages",width=1080,height=h*1.5,itemHeight=rowHeight*1.5,
        data=rows,showScrollbar=false,poolBuffer=1,
        createItem=function()return UI.Panel{width=1080,height=rowHeight*1.5,pointerEvents="box-none"} end,
        bindItem=function(cell,first)sageRow(v,cell,first)end}
    D.put(p,list,360,top+h/2,720,h)
    local sc=list.scrollView_
    v.opt.setupScroll(sc)
    v.sageScroll=sc
    if v.sageOffset then
        sc:SetScrollDirect(0,math.max(0,math.min(v.sageOffset,(#rows*rowHeight-h)*1.5)))
    end
end
M.detail=detail
return M
