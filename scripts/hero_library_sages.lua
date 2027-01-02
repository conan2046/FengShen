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
local affinity={"萍水相逢","相见恨晚","知心好友","志同道合","莫逆之交","肝胆相照","推心置腹","情同手足","同舟共济"}
local function stepAt(lv) return lv>0 and C.levels[lv].passiveLevel or 0 end
local function nextStep(lv)
    local current=stepAt(lv)
    for i=lv+1,#C.levels do if stepAt(i)>current then return i end end
end
local shortName={[14]="战利品上限",[15]="牧场封神石",[16]="天羽概率",[17]="引魂玉返还",[19]="寻幽镜上限",[36]="每日红包"}
local function effects(s,level,bonus)
    local result={}
    for i,b in ipairs(bonus or L.bonus(s,level)) do
        if i>#s.attrs then
            local name=require("hero_attributes").definition(b.type).nameCN
            result[#result+1]={name=name,title=name,value=("+%g%%"):format(b.up/100)}
        end
    end
    local kind=s.special[1]
    local sp=specials[kind]
    if sp then
        local up=L.effect(s,level)
        result[#result+1]={name=sp[1],title=shortName[kind],value=sp[2] and ("+%g%%"):format(up/100) or "+"..up}
    end
    return result
end
local function inline(card,s,f,level,y,open)
    local a=L.bonus(s,level)
    local A=require("hero_attributes")
    D.rect(card,306,y,542,193,"#E2F2FC","#9FC3DC",11)
    for col,i in ipairs({1,3,2}) do
        local b=a[i]
        local x=306+(col-2)*173
        D.word(card,A.definition(b.type).nameCN,x-48,y-65,64,37,25,W.ink,nil,"right")
        D.word(card,"+"..b.up,x+40,y-65,98,37,26,W.gold,nil,"left")
    end
    D.rect(card,306,y-37,504,1.5,"#A2C8E0")
    local list=effects(s,level,a)
    local n=#s.passive
    local sp=list[n+1]
    for i=1,n do
        local text=list[i].name.."  "..list[i].value
        W.text(card,text,306+(i-(n+1)/2)*253,y+(sp and -12 or 4),n==1 and 466 or 237,22,W.jade)
    end
    if sp then W.text(card,sp.name.."  "..sp.value,306,y+24,508,21,W.jade) end
    local target=nextStep(level)
    local label=target and ("好感达到 "..target.." 级时效果提升") or "被动效果已满级"
    if level==0 then label="好感达到 1 级时解锁基础属性" end
    if not f then label="邀约后达到 1 级时获得以上加成" end
    D.rect(card,306,y+68,514,40,"#CAE6F6",nil,7)
    W.text(card,label,288,y+68,441,20,W.ink)
    D.symbol(card,"help",501,y+68,31)
    W.tap(card,"attrs",306,y+68,516,46,open)
end
local function preview(v,s,lv,back)
    local invited=friend(v,s)~=nil
    local nextLv=nextStep(lv)
    local current=effects(s,lv)
    local future=nextLv and effects(s,nextLv)
    local levels={}
    local t=nextStep(0)
    while t do levels[#levels+1]=t; t=nextStep(t) end
    local first=172
    local top=first+53+#current*45+24
    local rowH=56
    local h=top+49+rowH*#levels
    local c=W.dialog(v,"效果预览",h+32)
    v.mask.props.onClick=back
    v.mask:FindById("yx_close").props.onClick=back
    W.art(c,"fx_ring",124,104,111)
    W.art(c,book(s),124,104,104)
    Blue.art(c,"df_ys_16",366,81,343,46)
    W.text(c,s.name,366,80,253,27,"#FFFFFF","#204E85")
    local state=invited and ("好感 "..lv.." 级   ·   "..(affinity[stepAt(lv)] or "素昧平生")) or "尚未邀约"
    W.text(c,state,366,132,369,22,invited and W.jade or W.gold)

    -- 好感 0 级有常数加成，未邀约时明确标为邀约后预览。
    local box=53+#current*45
    D.rect(c,306,first+box/2,554,box,"#E2F2FC","#98BFD8",10)
    D.rect(c,306,first+24,544,39,"#C1E2F6",nil,6)
    W.text(c,"加成效果",175,first+24,270,20)
    local currentX=future and 365 or 440
    local caption=not invited and "邀约后" or future and "当前" or "当前加成（已满级）"
    W.text(c,caption,currentX,first+24,future and 98 or 217,20,W.gold)
    if future then W.text(c,"下档 "..nextLv.." 级",505,first+24,133,19,W.jade) end
    for i,b in ipairs(current) do
        local y=first+22+i*45
        if i>1 then D.rect(c,306,y-22.5,512,1.5,"#B3D4E6") end
        D.word(c,b.name,177,y,270,39,25,W.ink,nil,"left")
        W.text(c,b.value,currentX,y,104,22,W.gold)
        if future then
            if b.value~=future[i].value then
                require("hero_realm_skin").ornament(c,430,y,17,17,function(path)
                    path({1,1,16,8.5,1,16,5,8.5},0x368671)
                end)
                W.text(c,future[i].value,505,y,112,22,W.jade)
            else
                W.text(c,"不变",505,y,112,19,"#476884")
            end
        end
    end

    -- 按列对齐同类数值，关系取自实际被动档位。
    D.rect(c,306,(top+h)/2,554,h-top,"#F5FBFE","#98BFD8",10)
    local tableWidth=544
    D.rect(c,306,top+25,tableWidth,42,"#B8DDF3",nil,6)
    -- 每日红包固定一份，摘要只列一次，不占用九档成长表的整列。
    local count=#current-(s.special[1]==36 and 1 or 0)
    -- 四列均分表头宽度。五列保留原来的窄等级列，给长属性名留位置。
    local width=count==2 and tableWidth/4 or 342/count
    local levelX=count==2 and 306-1.5*width or 79
    local nameX=count==2 and 306-.5*width or 178
    local startX=count==2 and 306 or 234
    local function x(j)return startX+(j-.5)*width end
    W.text(c,"好感",levelX,top+25,82,20)
    W.text(c,"关系",nameX,top+25,109,20)
    for j=1,count do W.text(c,current[j].title,x(j),top+25,width-4,20) end
    for i,level in ipairs(levels) do
        local y=top+48+(i-.5)*rowH
        local active=invited and stepAt(lv)==stepAt(level)
        local upcoming=level==nextLv
        local tint=active and W.gold or upcoming and W.jade or W.ink
        if i>1 and not (active or upcoming) and levels[i-1]~=nextLv then
            D.rect(c,306,y-rowH/2,518,1.5,"#BAD6E6")
        end
        if active or upcoming then
            D.rect(c,306,y,542,rowH-4,active and "#FFE8AE" or "#CBEDE5",nil,6)
            D.rect(c,levelX,y,76,35,active and "#B37325" or "#248875",nil,7)
            W.text(c,level.."级",levelX,y,72,19,"#FFFFFF")
        else
            W.text(c,level.."级",levelX,y,85,20,"#476884")
        end
        W.text(c,affinity[stepAt(level)],nameX,y,110,20,tint)
        local row=effects(s,level)
        for j=1,count do
            W.text(c,row[j].value,x(j),y,width-5,21,tint)
        end
    end
end
-- 只在新打开或换人时预选有库存的通用礼。送完不跳到另一种礼物，信物必须手选。
local function defaultGift(st,s)
    for i,gift in ipairs(s.gifts) do
        if not L.token(gift[1]) and (st.items[tostring(gift[1])] or 0)>0 then return i end
    end
    return 1
end
local function detail(v,pos,story)
    local row=v.order[pos]
    if not row then return end
    local s=row.s
    v.pos=pos
    local f=friend(v,s)
    local level=f and f.level or 1
    local nextLevel=f and f.level<s.maxLevel and C.levels[f.level+1]
    local height=story and 822 or not f and 756 or nextLevel and 899 or 635
    local card=W.dialog(v,"仙师结缘",height)
    local function turn(step)
        local i=pos+step
        if v.order[i] then v.slot,v.mode=nil,nil;detail(v,i) end
    end
    local y=story and 213 or 170
    W.text(card,s.name,306,story and 106 or 71,361,30,W.gold)
    if not story then
        local help=306+utf8.len(s.name)*15+27
        D.symbol(card,"help",help,71,30)
        W.tap(card,"story",help,71,62,56,function()detail(v,pos,true)end)
    end
    W.art(card,"fx_ring",306,y,story and 161 or 137)
    W.art(card,book(s),306,y,story and 149 or 130)
    if pos>1 then W.pageArrow(card,"prev",-1,80,y,function()turn(-1)end) end
    if v.order[pos+1] then W.pageArrow(card,"next",1,532,y,function()turn(1)end) end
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
    local function attributes()preview(v,s,f and level or 0,function()detail(v,pos)end)end
    if f then
        local name=affinity[stepAt(level)] or "素昧平生"
        W.text(card,"好感 "..level.." 级   ·   "..name,306,260,503,23,W.jade)
        local barX=nextLevel and 211 or 306
        W.bar(card,barX,303,341,30,nextLevel and f.exp/nextLevel.cost or 1)
        D.progressText(W.text(card,nextLevel and f.exp.." / "..nextLevel.cost or "好感已满",barX,303,330,18,W.paper,W.ink))
        if nextLevel then
            local reward=nextLevel.awards[1]
            W.text(card,"下级回礼",438,303,94,18,W.gold)
            D.icon(card,reward[1],508,303,40)
            W.text(card,"×"..reward[2],551,303,56,19,W.gold)
            require("hero_item_access_ui").hit(card,reward[1],522,303,109,54,reward[2])
        end
        inline(card,s,f,level,435,attributes)
        if not nextLevel then
            W.text(card,"可领回礼 "..(f.level-f.claimed).." 份",186,574,264,22,W.gold)
            W.button(card,"return","领取回礼",422,574,197,62,function()
                if f.claimed>=f.level then return v.warn("暂无可领回礼") end
                v.commit({op="returnGift",id=s.id},"friend")
            end,f.level>f.claimed and "gold" or "off")
            return
        end
    else
        W.text(card,"好感 1 级预览   ·   尚未邀约",306,263,521,23,W.gold)
        inline(card,s,f,level,393,attributes)
        local ok,hint=L.canInvite(v.st,s)
        W.text(card,"邀约条件",306,526,490,25,W.gold)
        if s.unlock[1]==21 then
            local id=s.unlock[2]
            local have=v.st.items[tostring(id)] or 0
            D.icon(card,id,190,581,58)
            W.text(card,"持有 "..have.." / 需要 "..s.unlock[3],350,581,245,24,ok and W.jade or W.red)
            require("hero_item_access_ui").hit(card,id,306,581,332,60,s.unlock[3])
        else
            W.text(card,hint,306,581,485,24,ok and W.jade or W.red)
        end
        local target,tip
        if not ok and s.unlock[1]==39 then
            local arena=require("hero_arena")
            if arena.unlocked(v.st) then
                target="arena"
                tip="主动挑战或复仇获胜计入，守擂不计入"
            else
                W.text(card,(arena.lockHint(v.st)),306,615,538,21)
            end
        elseif not ok and s.unlock[1]==40 then
            local array=require("hero_juling")
            if array.unlocked(v.st.gear) then
                target="farm"
                tip="在灵田招募仆役，已派工和闲置均计入"
            else
                tip=array.lockHint()
            end
        end
        if s.special[1]==36 then tip="参悟神像获得信物，邀约后每日领红包，去仓库开金锭" end
        W.text(card,tip or "结缘后可赠礼提升好感，领取回礼",306,633,528,20)
        local label=target=="arena" and "前往擂台" or target=="farm" and "前往灵田" or "邀约"
        W.button(card,"invite",label,306,693,215,65,function()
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
    v.slot=v.slot or defaultGift(v.st,s)
    local width=#s.gifts==4 and 132 or 164
    for i,a in ipairs(s.gifts) do
        local x=306+(i-(#s.gifts+1)/2)*width
        local selected=i==v.slot
        Blue.art(card,selected and "jb_btn_02" or "js_bg_02",x,621,width-8,147)
        local owned=v.st.items[tostring(a[1])] or 0
        local art=D.icon(card,a[1],x,580,53)
        if art and owned==0 then art:SetStyle{opacity=.5} end
        W.text(card,View.describe(a[1]).name,x,619,width-13,17)
        W.text(card,"×"..owned,x,645,width-13,17,owned==0 and "#667F95" or W.ink)
        W.text(card,"好感 +"..a[2],x,671,width-13,18,W.jade)
        W.tap(card,"gift"..i,x,621,width-8,147,function()v.slot=i;detail(v,pos)end)
    end
    local count=L.giftCount(s,f,v.slot,v.mode)
    local a=s.gifts[v.slot]
    local owned=v.st.items[tostring(a[1])] or 0
    D.icon(card,a[1],82,728,40)
    W.text(card,"持有 "..owned.." / 消耗 "..count,224,728,229,20,owned<count and W.red or W.ink)
    require("hero_item_access_ui").hit(card,a[1],199,728,293,46,count)
    W.text(card,"好感 +"..a[2]*count,459,728,192,20,W.jade)
    for i,m in ipairs({"ten","level"}) do
        W.check(card,m,i==1 and "赠送十份" or "赠至下级",62,788+(i-1)*51,v.mode==m,function()
            if v.mode==m then v.mode=nil else v.mode=m end
            detail(v,pos)
        end)
    end
    W.text(card,"可领回礼 "..(f.level-f.claimed).." 份",474,768,208,19,W.gold)
    W.button(card,"send",owned<count and "去获取" or "赠礼",279,819,158,66,function()
        if owned<count then return require("hero_item_access_ui").show(a[1],count) end
        v.commit({op="gift",id=s.id,count=count,slot=v.slot,toLevel=v.mode=="level",level=f.level,exp=f.exp},"friend")
    end,owned<count and "pale" or "gold")
    W.button(card,"return","领取回礼",474,819,184,66,function()
        if f.claimed>=f.level then return v.warn("暂无可领回礼") end
        v.commit({op="returnGift",id=s.id},"friend")
    end,f.level>f.claimed and "gold" or "off")
    if f.level>f.claimed then W.dot(card,558,791) end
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
        W.tap(p,"sage"..s.id,x,y,196,269,function()v.slot,v.mode=nil,nil;detail(v,pos)end)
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
