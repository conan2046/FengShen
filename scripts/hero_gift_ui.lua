-- 道具去向与开箱预览。翻页只改变本地选择，确认后才提交一笔仓库事务。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local V=require("hero_reward_view")
local G=require("hero_gifts")
local put,word=D.put,D.word
local navy,ink,sub,orange,red="#183F68","#24527C","#416C86","#A65317","#AE3920"
local function button(p,id,text,x,y,w,h,blue,fn,size)
    return put(p,S.action(id,text,w,h,blue,fn,size or 23),x,y,w,h)
end
local function left(p,s,x,y,w,n,color)
    return word(p,s,x+w/2,y,w,38,n or 23,color or ink,nil,"left")
end
local function title(p,s,y)
    D.rect(p,p.props.width/3,y,p.props.width/1.5-104,2,"#90B6C8")
    local x=p.props.width/3
    D.rect(p,x,y,174,38,"#E1F3F5")
    word(p,s,x,y,170,36,25,navy)
end
local function card(c,owner,w,h,name,close)
    local p=S.titledCard(owner,c.opt.sw/3,c.center,w,h,"gift_card",name,"gift_close",close,68)
    c.recipeCard=p
    return p
end
local function material(c,owner,reward,close,route,held)
    local access=require("hero_item_access_ui")
    local showShop=not access.sourceLock("treasure",GD.main.heroResources)
    local p=card(c,owner,608,showShop and 694 or 506,"道具详情",close)
    reward(c.opt.root,p,{itemId=181,count=held},100,171,124)
    left(p,V.describe(181).name,189,124,322,32,navy)
    left(p,"持有 "..held.." 瓶",189,170,340,23,sub)
    left(p,"用于丹炉祈珍。",189,213,340,23)
    local function lock(target)
        local st=GD.main.heroResources
        if target=="alchemy" then return require("hero_progress").drawLock(st) end
        return access.sourceLock("treasure",st)
    end
    for i,row in ipairs({{"使用去向","丹炉祈珍","单次 1 瓶，十连 10 瓶","去祈珍","alchemy"},
            {"获得途径","藏宝阁","使用广告券兑换","去兑换","shop"}}) do
        if row[5]=="shop" and not showShop then break end
        local y=373+(i-1)*188
        title(p,row[1],y-85)
        S.art(p,"js_bg_02",304,y,536,107)
        if i==1 then
            put(p,UI.Panel{backgroundImage="image/effects/alchemy/df_ys_06.png",backgroundFit="contain",pointerEvents="none"},93,y,91,91)
        else put(p,require("hero_icon")("rewards",158,102),94,y,68,68) end
        left(p,row[2],152,y-20,245,25,navy)
        left(p,lock(row[5]) or row[3],152,y+19,248,20,sub)
        button(p,"gift_"..row[5],row[4],486,y,132,59,i==2,function()
            local reason=lock(row[5])
            if reason then c.opt.notify(reason);return end
            route(row[5])
        end,22)
    end
end

local function open(c,id,owner,reward,live,close,route,finish)
    local st=assert(require("hero_resource_save").read(GD.main))
    local held=st.items[tostring(id)] or 0
    if id==181 then material(c,owner,reward,close,route,held);return end
    local info=assert(G.preview(id,st))
    local v,rows=info.cfg,info.rows
    local item=V.describe(id)
    local limit=math.min(held,info.limit)
    local seq=(st.sequence.compose or 0)+1
    local restricted=G.reason(st,info,require("hero_gear_battle").day())
    local single=id==462
    local choice=info.choice and #rows>0
    local mixed=info.random>0 and info.fixed>0
    local perPage=id==131 and 8 or 10
    local extra=not choice and (mixed and 60 or #rows>perPage and 76 or 0) or 0
    local w,h=choice and 646 or 620,choice and 1100 or 860+extra
    local p=card(c,owner,w,h,choice and item.name or "开启礼包",close)
    local root,body=c.opt.root,nil
    local amounts,qty,index,page={},1,1,1
    local rooms,capacity=G.space(st)
    local offset,take=0,0
    if info.batch then
        offset,take=G.batch(st,info)
        local rest={}
        for i=offset+1,#rows do rest[#rest+1]=rows[i] end
        rows=rest
    end
    local notice,busy,render
    local function dismiss() if notice then notice:Destroy();notice=nil end end
    local function dialog(name)
        notice=put(owner,UI.Panel{backgroundColor={0,0,0,154},onClick=function()end},c.opt.sw/3,c.opt.sh/3,c.opt.sw/1.5,c.opt.sh/1.5)
        return S.titledCard(notice,c.opt.sw/3,c.center,560,398,"gift_alert",name,"gift_cancel",dismiss,68)
    end
    local function full(required)
        local alert=dialog("背包空间不足")
        word(alert,"本次开启需要 "..required.." 个空位",280,133,512,40,27,navy)
        word(alert,"器灵背包仅剩 "..rooms.." 个空位，还差 "..(required-rooms).." 个",280,189,515,40,24,red)
        word(alert,"可减少数量，或先分解多余器灵。",280,242,502,40,22,sub)
        button(alert,"gift_salvage","前往分解",160,326,189,66,true,function()
            if require("hero_item_access_ui").guideLocked("power") then return end
            route("salvage")
        end)
        local adjust=single and rooms>0
        button(alert,"gift_reduce",adjust and "改为 "..rooms.." 匣" or "返回调整",398,326,189,66,false,function()
            dismiss()
            if adjust then qty=rooms;render() end
        end)
    end
    local function selected()
        if not choice then return qty end
        if single then return qty,{[rows[index].itemId]=qty} end
        local n=0
        for _,a in pairs(amounts) do n=n+a end
        return n,amounts
    end
    local function submit(confirmed)
        if not live() or busy or notice then return end
        if restricted then c.opt.notify(restricted);return end
        local n,picks=selected()
        if n==0 then c.opt.notify("请先选择奖励");return end
        for _,cost in ipairs(v.consumeitem) do
            local required=cost[2]*n+(cost[1]==id and n or 0)
            if (st.items[tostring(cost[1])] or 0)<required then
                return require("hero_item_access_ui").show(cost[1],required)
            end
        end
        local need,repeatName=0,nil
        for _,r in ipairs(rows) do
            local count=picks and (picks[r.itemId] or 0) or n
            if r.kind=="power" and not r.random then need=need+count*r.count end
            if not r.random and count>0 and (v.secondaryconfirmation==1 or require("hero_gift_config").confirm[r.itemId])
                and ((st.items[tostring(r.itemId)] or 0)>0 or count*r.count>1) then repeatName=V.describe(r.itemId).name end
        end
        if info.batch then need=1 end
        if need>rooms then full(need);return end
        if not confirmed and (repeatName or v.secondaryconfirmation==1) then
            local alert=dialog("确认开启")
            word(alert,repeatName and "本次将重复获得「"..repeatName.."」" or item.name,280,151,505,43,25,navy)
            word(alert,"确定使用 "..n.." 个"..item.name.."？",280,215,512,42,23,ink)
            button(alert,"gift_back","取消",160,320,185,65,true,dismiss)
            button(alert,"gift_confirm","确定",398,320,185,65,false,function()dismiss();submit(true)end)
            return
        end
        busy=true
        local req={op="gift",id=id,held=held,amounts=picks}
        if info.batch then req.offset,req.take=offset,take end
        if not picks then req.count=n end
        local ok,res=GD.ChangeHeroResources("compose",seq,req)
        if not ok then busy=false;c.opt.notify(tostring(res):gsub("^.-:%d+: ",""),"warning");return end
        finish(res)
    end
    local function step(x,y,plus,fn,parent)
        local b=put(parent or body,UI.Panel{id=plus and "gift_plus" or "gift_minus",onClick=fn},x,y,56,56)
        require("hero_detail_ui").stepKey(b,28,28,plus)
    end
    local function pages(x,y,size)
        size=size or 16
        local last=math.max(1,math.ceil(#rows/size))
        local function turn(dir)
            local nextPage=page+dir
            if nextPage<1 or nextPage>last then return end
            page=nextPage
            if not single then index=(page-1)*size+1 end
            render()
        end
        for _,d in ipairs({-1,1}) do
            local b=button(body,d<0 and "gift_prev" or "gift_next",d<0 and "上一页" or "下一页",
                x+d*163,y,122,49,true,function()turn(d)end,20)
            if page+d<1 or page+d>last then b:SetStyle{opacity=.5} end
        end
        word(body,page.." / "..last,x,y,145,36,23,ink)
    end
    local function choicePage()
        local n,picks=selected()
        reward(root,body,{itemId=id,count=held},85,131,82)
        left(body,single and "每匣选一件 "..rows[index].level.." 级器灵" or "每箱选一项，可分别选择",148,113,438,25,navy)
        left(body,single and "词条随机生成" or "已分配 "..n.." / "..limit.." 箱",148,153,247,21,sub)
        word(body,single and "持有 "..held.." 匣" or "还可选 "..(limit-n).." 份",503,153,192,35,22,orange,nil,"right")
        S.art(body,"js_bg_02",323,474,575,566)
        for i=(page-1)*16+1,math.min(page*16,#rows) do
            local row=rows[i]
            local key=row.itemId
            local x,y=114+(i-1)%4*139,253+(i-1)%16//4*137
            local data=V.describe(key)
            if i==index then D.rect(body,x,y+11,122,132,"#FFEDB4","#D5983D",11) end
            reward(root,body,{itemId=key,count=row.count>1 and row.count or ""},x,y,93)
            local text=data.rune and require("hero_rune").cfg.runes[data.rune].nameCN or data.name
            word(body,text,x,y+61,127,30,20,i==index and orange or ink)
            if picks[key] then
                D.rect(body,x+34,y-31,49,30,"#24745E","#E8FFDD",7)
                word(body,"×"..picks[key],x+34,y-31,45,28,18,"#FFFFFF")
            end
            put(body,UI.Panel{id="gift_item_"..key,onClick=function(anchor)
                if i==index and picks[key] then
                    require("hero_item_access_ui").detail(root,key,anchor or body);return
                end
                index=i
                if not single and not amounts[key] then
                    if n<limit then amounts[key]=1 else c.opt.notify("请先减少其他选项的份数") end
                end
                render()
            end},x,y+11,131,132)
        end
        pages(323,802)
        D.rect(body,323,847,550,2,"#99BECD")
        local row=rows[index]
        local cur=picks[row.itemId] or 0
        left(body,V.describe(row.itemId).name,54,895,320,24,navy)
        local function adjust(delta)
            local a=math.max(single and 1 or 0,math.min(limit-n+cur,cur+delta))
            if single then qty=a else amounts[row.itemId]=a>0 and a or nil end
            render()
        end
        step(416,894,false,function()adjust(-1)end)
        step(576,894,true,function()adjust(1)end)
        word(body,tostring(cur),496,894,88,44,31,orange)
        left(body,single and "器灵背包  "..(capacity-rooms).." / "..capacity or "使用 "..n.." 箱",57,989,303,24,ink)
        left(body,restricted or (single and "本次需要 "..n.." 个空位" or "开启后剩余 "..(held-n).." 箱"),
            57,1031,306,21,(restricted or single and rooms<n) and red or sub)
        button(body,"gift_open",single and "开启 "..n.." 匣" or "确认选择",475,1009,220,72,restricted~=nil,function()submit()end,26)
    end
    local function commonPage()
        reward(root,body,{itemId=id,count=held},96,148,108)
        left(body,item.name,177,120,407,30,navy)
        local desc=mixed and "固定奖励与随机奖励一同发放" or info.random==0 and "开启后获得以下全部奖励" or "随机获得下列奖励"
        if id==131 then desc="每个锦囊随机开出一枚 1～2 级宝石" end
        local factor=v.PersonalizationDropFactor
        if factor[1]==0 then desc="铸造 +"..factor[2].."，含一条 "..factor[3].." 星词缀" end
        local leftCount,target=G.remaining(st,v)
        if leftCount then desc="再开 "..leftCount.." 个必得「"..V.describe(target).name.."」" end
        if info.random==0 then
            local count=0
            for _,r in ipairs(rows) do if r.kind=="power" then count=count+r.count end end
            if count>rooms then desc="每箱需 "..count.." 个器灵空位，当前剩余 "..rooms.." 个" end
        end
        if info.batch then desc="已领 "..offset.." / "..#info.rows.." 件，领完扣除礼包"
        elseif info.days then desc="立即生效，已有月卡自动续期"
        elseif info.volume then desc="与藏经楼共用本卷卡池"
        elseif id==246 then desc="七件 66 级装备，可逐件穿戴或分解" end
        left(body,desc,177,169,408,22)
        title(body,info.batch and "剩余器灵" or info.random==0 and "固定获得" or mixed and "开启奖励" or id==131 and page.." 级宝石" or "可能获得",246)
        local function preview(i,x,y,size)
            local r=rows[i]
            local amount=r.count>1 and r.count or r.level and r.level.."级" or ""
            reward(root,body,{itemId=r.itemId,count=amount},x,y,size,nil,"gift_preview_"..i)
        end
        if mixed and info.fixed==1 and info.random==6 then
            S.art(body,"js_bg_02",310,431,556,300)
            D.rect(body,216,431,2,251,"#8DB7D1")
            word(body,"必定获得",124,315,164,35,23,navy)
            word(body,"随机获得一项",398,315,314,35,23,navy)
            preview(1,124,425,110)
            word(body,V.describe(rows[1].itemId).name,124,514,162,36,22,ink)
            for i=2,7 do preview(i,288+(i-2)%3*110,397+(i-2)//3*113,98) end
        else
            S.art(body,"js_bg_02",310,401,556,240)
            local first=(page-1)*perPage
            local count=math.min(#rows-first,perPage)
            local cols=perPage//2
            for i=1,count do
                local line=(i-1)//cols
                local perRow=math.min(cols,count-line*cols)
                local x=310+((i-1)%cols-(perRow-1)/2)*(cols==4 and 129 or 108)
                local y=count<=cols and 401 or 345+line*112
                preview(first+i,x,y,count<=3 and 120 or cols==4 and 100 or 96)
            end
            if #rows>perPage then pages(310,565,perPage) end
        end
        if #rows==0 then word(body,restricted or "暂无奖励",310,399,520,50,24,sub) end
        local footer=put(body,UI.Panel{pointerEvents="box-none"},310,extra+430,620,860)
        if info.batch then
            word(footer,"器灵背包 "..(capacity-rooms).." / "..capacity.."　还剩 "..#rows.." 件待领",310,567,535,44,24,ink)
            word(footer,take>0 and "按列表顺序领取，剩余进度自动保存" or "背包已满，请先分解器灵",310,630,540,44,22,take>0 and sub or red)
            button(footer,"gift_open",take>0 and "领取 "..take.." 件" or "查看空间",310,730,238,74,restricted~=nil,function()submit()end,26)
            if restricted then word(footer,restricted,310,800,545,42,21,red) end
            return
        end
        left(footer,"开启数量",46,571,193,24)
        word(footer,"持有 "..held.." 个",472,571,208,40,23,sub,nil,"right")
        local qtyText=word(footer,tostring(qty),310,571,164,40,34,orange)
        local hint=word(footer,"",310,804,555,36,21,sub)
        local price=v.consumeitem[1]
        if price then
            require("hero_item_access_ui").hit(footer,price[1],310,804,555,36,nil,function()
                require("hero_item_access_ui").show(price[1],price[2]*qty)
            end)
        end
        local face=button(footer,"gift_open","",310,738,238,74,restricted~=nil,function()submit()end,28)
        local caption=word(face,"",119,37,218,55,28,restricted and "#FFFFFF" or "#9C5920")
        local slider
        local function change(n)
            qty=math.max(1,math.min(limit,math.floor(n+.5)))
            qtyText:SetText(tostring(qty))
            caption:SetText(restricted and "暂不可用" or "开启 "..qty.." 个")
            local msg="开启后剩余 "..(held-qty).." 个"
            if info.days then msg="月卡时长增加 "..(info.days*qty).." 天" end
            local cost=v.consumeitem[1]
            if cost then msg="消耗 "..V.describe(cost[1]).name.." ×"..cost[2]*qty.."　持有 "..(st.items[tostring(cost[1])] or 0) end
            hint:SetText(restricted or msg)
            if restricted or cost and (st.items[tostring(cost[1])] or 0)<cost[2]*qty then hint:SetStyle{fontColor=red} else hint:SetStyle{fontColor=sub} end
            if slider then slider:SetValue(qty) end
        end
        step(68,638,false,function()change(qty-1)end,footer)
        if price then
            require("hero_item_access_ui").bindShopReturn(footer,function()
                st=require("hero_resource_save").read(GD.main)
                change(qty)
                c.reloadGrid()
            end)
        end
        step(455,638,true,function()change(qty+1)end,footer)
        if limit>1 then
            slider=put(footer,UI.Slider{id="gift_slider",value=1,min=1,max=limit,step=1,trackHeight=17,thumbSize=44,
                trackBgColor="#68412B",trackFillColor="#DC9437",thumbColor="#FFD465",onChange=function(_,n)change(n)end},262,638,292,48)
        else D.rect(footer,262,638,292,12,"#E6B765") end
        button(footer,"gift_max","最大",543,638,91,51,true,function()change(limit)end,21)
        change(qty)
    end
    render=function()
        if not live() then return end
        if body then body:Destroy() end
        body=put(p,UI.Panel{id="gift_list",pointerEvents="box-none"},w/2,h/2,w,h)
        if choice then choicePage() else commonPage() end
    end
    render()
end
return {open=open}
