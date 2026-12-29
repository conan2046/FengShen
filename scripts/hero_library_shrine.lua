-- 神像内景与标题分层。内景严格止于标题下沿，左右角不再透出背光。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local W=require("hero_library_widgets")
local progressBar=require("hero_progress_bar")
local L=require("hero_library")
local View=require("hero_reward_view")
local names={[0]="白玉","碧霄","紫霞","鎏金","丹阳","赤焰","七彩"}
local colors={[0]="#465B6A","#1C6098","#6B419B","#8C530E","#A54019","#A8242C","#674197"}
local M={colors=colors,names=names}
local text,art=W.text,W.image
local Blue=require("hero_scroll_skin")
local symbols={105,106,108}
local patterns={"三个金锭","三个相同，金锭除外","恰有两个相同","三个均不同"}
local function preview(v)
    local p=W.dialog(v,"赐福奖励",957)
    local function back()M.blessing(v)end
    v.mask.props.onClick=back
    v.mask:FindById("yx_close").props.onClick=back
    text(p,"每档按权重抽一件，数量已计入探索倍数",306,92,527,21,W.gold)
    local drops=require("hero_drops")
    for i,a in ipairs(L.cfg.lottery) do
        local y=147+(i-1)*196
        local pool=drops.randomCandidates(a.group,v.st.actor.profession,0)
        local total=0
        for _,r in ipairs(pool) do total=total+r.weight end
        text(p,a.name.."  ·  "..patterns[i],306,y,526,23,W.ink)
        for j,r in ipairs(pool) do
            local x=306+(j-(#pool+1)/2)*123
            D.reward(v.opt.root,p,{itemId=r.id,count=r.count*v.p.mult},x,y+74,88)
            text(p,("%.2f%%"):format(100*r.weight/total),x,y+139,117,18,W.jade)
        end
        if i<4 then D.rect(p,306,y+167,495,1,"#A4C4DC") end
    end
end
function M.blessing(v,result)
    local p=W.dialog(v,"神像赐福",890)
    local mask=v.mask
    D.rect(p,306,270,564,390,"#27456D",nil,14)
    W.art(p,"fx_ring",306,260,366)
    art(p,"immortal",306,255,355)
    text(p,"四次全成或全败，获得一次赐福",306,510,542,24,W.gold)
    local icons={}
    for i=1,3 do
        local x=306+(i-2)*159
        Blue.art(p,"js_bg_02",x,612,126,126)
        icons[i]={}
        for j,id in ipairs(symbols) do
            local node=D.icon(p,id,x,612,92)
            node:SetVisible(i==j)
            icons[i][j]=node
        end
    end
    local title=text(p,"图案组合决定奖档，每次获得一件奖励",306,712,535,21)
    if not result then
        W.button(p,"bless_preview","奖励预览",168,804,184,68,function()
            if v.mask==mask then preview(v) end
        end,"pale")
        W.button(p,"bless_draw","开始抽奖",408,804,230,73,function()
            if v.mask==mask then v.commit({op="bless"}) end
        end,"gold")
        return
    end
    -- 奖励和种子已在同一事务落盘，动画只负责展示。关闭可直接看奖励。
    local function finish()
        if v.mask~=mask or v.rolling~=result then return end
        v.rolling=nil
        v.draw()
        require("hero_reward_ui").enqueue(v.opt.root,true,result,false,L.cfg.lottery[result.tier].name)
    end
    mask.props.onClick=finish
    mask:FindById("yx_close").props.onClick=finish
    W.button(p,"bless_skip","跳过动画",306,804,216,68,finish,"pale")
    local time,step=0,-1
    local stop={6,12,9}
    function mask:Update(dt)
        time=time+dt
        if time>=1.85 then return finish() end
        local n=math.floor(time*10)
        if step==n then return end
        step=n
        for i,list in ipairs(icons) do
            local id=n>=stop[i] and result.eyes[i] or (n+i-1)%3+1
            for j,node in ipairs(list) do node:SetVisible(j==id) end
        end
        if n>=12 then title:SetText(L.cfg.lottery[result.tier].name) end
    end
end
function M.show(v,pulse)
    local b=v.p.board
    local lv,chance=L.stage(b)
    local tries=b.tries
    local n=#tries
    local done=n==4
    local last=tries[n]
    local mask=W.tap(v.page,"library_mask",360,v.height/2,720,v.height,function()end)
    mask:SetStyle{backgroundColor={17,12,11,166}}
    v.mask=mask
    local p=D.put(mask,UI.Panel{id="library_shrine",onClick=function()end},360,v.height/2,720,1280)
    if v.height<1060 then p:SetStyle{scale=v.height/1060} end
    Blue.floatingCard(p,360,644,648,980,"library_paper","神像参悟","yx_shrine_close",function()mask.props.onClick()end,v.opt.bindPressFeedback)
    require("hero_library_fx")(p,lv,v.p.skip==0,pulse and v.p.skip==0)
    Blue.art(p,"js_bg_02",360,691,600,119)
    -- 每格代表一次机会，失败也推进进度。四个圆标位于各格中心。
    local step=116
    progressBar(p,360,697,step*4,8,n/4)
    D.rect(p,360,621,247,54,colors[lv],"#FFDA8B",17)
    text(p,names[lv].." · "..lv.."阶",360,621,163,26,"#FFF2BE")
    local function close()
        v.shrine=false
        v.mask=nil
        mask:Destroy()
    end
    mask.props.onClick=close
    -- 四个结果在本次展示期间不变，复用同层图标合批。纹理就绪前沿用单帧绘制。
    local row=D.put(p,UI.Panel{pointerEvents="none"},360,697,432,84)
    local batch=require("ui_nav_atlas_batch").Attach(UI,row,648,126,{
        id="library_results",sheet="hero_library",pattern="^atlas:hero_library:(%w+)$"})
    for i=1,4 do
        local active=i==n+1
        local key=tries[i]==1 and "yes" or tries[i]==0 and "no" or active and "ready" or "wait"
        batch:AddIcon(art(row,key,42+(i-1)*step,42,84))
    end
    -- 先连续画完同页的四个图块，再统一叠加未尝试位置的文字。
    for i=n+1,4 do
        text(p,({"一","二","三","四"})[i],360+(i-2.5)*step,697,45,21,i==n+1 and "#62381A" or "#EBCCA3")
    end
    local status="每次成功，神像提升一阶"
    if last==1 then
        local allSuccess=done and tries[1]==1 and tries[2]==1 and tries[3]==1
        status=allSuccess and "四次全成　神像连升四阶" or "参悟成功　"..names[lv-1].." -> "..names[lv]
    elseif last==0 then status="本次未成　神像仍为 "..lv.." 阶" end
    text(p,status,360,791,307,23,last==0 and W.red or W.jade)
    local list=L.prizes(b,lv,v.st)
    local prev={}
    for _,a in ipairs(L.prizes(b,last==1 and lv-1 or lv,v.st)) do prev[a[1]]=a[2] end
    local pitch=math.min(122,math.floor(610/#list))
    local size=math.min(81,pitch-6)
    for i,a in ipairs(list) do
        local x=360+(i-(#list+1)/2)*pitch
        local gain=(a[2]-(prev[a[1]] or 0))*v.p.mult
        D.reward(v.opt.root,p,{itemId=a[1],count=a[2]*v.p.mult},x,870,size)
        local label=View.describe(a[1]).name
        text(p,label,x,927,pitch-2,math.min(17,math.floor((pitch-3)/utf8.len(label))))
        if gain>0 then
            D.rect(p,x+23,835,49,24,prev[a[1]] and W.jade or "#B65020",W.paper,9)
            text(p,prev[a[1]] and "+"..gain or "新增",x+23,835,48,16,W.paper)
        end
    end
    if done then
        text(p,"四次参悟已完成"..(v.p.mult==3 and "　·　三倍奖励" or ""),360,975,464,22,W.gold)
    else
        text(p,"升至"..names[lv+1].."的概率  "..string.format("%g%%",chance/100),280,975,265,22,colors[lv])
        D.rect(p,428,975,2,23,"#D7B77E")
        text(p,"剩余 "..(4-n).." 次",513,975,136,21)
    end
    Blue.actionFace(p,360,1050,330,79,false)
    W.cloud(p,128,1052,110,60)
    W.cloud(p,592,1052,110,60,true)
    text(p,done and "领取奖励" or "参悟一次",360,1050,243,31,"#5A2A0F")
    W.tap(p,"shrine_action",360,1050,336,90,function()
        if v.lock>0 or v.mask~=mask then return end
        v.lock=.5
        v.commit({op=done and "take" or "try",attempt=n},done and "board" or "shrine")
    end)
end
return M
