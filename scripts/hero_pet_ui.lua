-- 洞府灵宠主界面。界面按 720 像素布局，档案与选择草稿分离。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local page=require("hero_fullscreen")
local roster=require("hero_pet_roster")
local P=require("hero_companions")
local entry=require("hero_recruit_entry")
local dot=require("hero_auto_fx").diamond
local tile=require("hero_icon")
local iconBatch=require("ui_nav_atlas_batch")
local put,plate,text,glyph=D.put,page.plate,page.text,page.glyph
local white,ink,brown,jade="#FFF9E7","#3D3026","#725039","#2A695F"
local M={}
local function tap(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="pet_"..id,onClick=fn},x,y,w,h)
end
local function actor(p,s,x,y,width,dim)
    local w=math.min(s.w,width)
    return put(p,UI.Panel{backgroundImage=s.art,backgroundFit="contain",pointerEvents="none",
        imageTint=dim and {110,110,110,255} or nil},x,y,w,w*s.h/s.w)
end
local function circle(p,x,y,size,fill,edge)
    put(p,UI.Panel{backgroundColor=fill,borderWidth=edge and 2 or 0,borderColor=edge,
        borderRadius=size,pointerEvents="none"},x,y,size,size)
end
local function badge(p,x,y,name,main)
    plate(p,x,y,main and 122 or 113,37,main and "#28584F" or "#F6E5C9",main and "#34372A" or "#886842")
    text(p,name,x,y,107,34,20,main and white or ink)
end
local function section(p,y,title)
    for _,d in ipairs({-1,1}) do
        D.rect(p,360+212*d,y,196,1.2,{176,144,95,170})
        put(p,UI.Panel{rotate=45,backgroundColor="#AA7941",pointerEvents="none"},360+101*d,y,6,6)
    end
    text(p,title,360,y,192,36,23)
end
local function scroll(p,opt,id,x,y,w,h,len)
    local list=put(p,UI.ScrollView{id=id,showScrollbar=false,scrollY=true},x,y,w,h)
    opt.setupScroll(list)
    local body=UI.Panel{width=w*1.5,height=math.max(len,h)*1.5,flexShrink=0,pointerEvents="box-none"}
    list:AddChild(body)
    return body,list
end
local function mark(p,v,x,y)
    if not v.slot then return end
    local main=v.slot==1
    plate(p,x,y,29,34,main and "#A33826" or jade,"#F9DB96")
    text(p,main and "主" or "协",x,y,28,30,19,white)
end
-- 底板、同排立绘、角标依次绘制。可滚动区域只为可见行申请合批纹理。
local function petRow(p,list,width,y,count)
    if count<2 then return end
    return iconBatch.Attach(UI,p,width*1.5,114*1.5,{sheet="hero_pets",clip=list,top=(y-57)*1.5,
        pattern="^image/fengshen_ui/(pet_%w+)%.png$",id="pet_row_"..y})
end
local function cardBack(p,v,x,y)
    local s=v.s
    local purple=s.q==2
    local accent=purple and "#A5829B" or "#7BA1AA"
    plate(p,x,y,148,205,purple and "#EFE2E8" or "#DFEDEB",purple and "#765476" or "#456677")
    plate(p,x,y,139,196,nil,accent):SetStyle{borderWidth=1.5}
    circle(p,x,y-20,122,{255,248,236,138},"#FFFAF4")
    return accent
end
local function card(p,v,x,y,accent,batch,click)
    local s=v.s
    local icon=actor(p,s,x,y-19,math.min(119,109*s.w/s.h))
    if batch then batch:AddIcon(icon) end
    mark(p,v,x+48,y-84)
    glyph(p,s.icon,x-50,y-77,27)
    D.rect(p,x,y+45,112,1,accent)
    text(p,s.name,x,y+60,136,32,21)
    text(p,v.level.."级",x,y+84,112,24,16,brown)
    tap(p,"card_"..v.uid,x,y,148,205,click)
end
local function mini(p,v,x,y,chosen)
    if chosen then plate(p,x,y,98,98,"#FFE5AC","#BC6C22"):SetStyle{borderWidth=4.5} end
    plate(p,x,y,88,88,v.s.q==2 and "#EFE1EA" or "#DBEDEC","#836451")
    actor(p,v.s,x,y-4,math.min(78,72*v.s.w/v.s.h))
    text(p,v.level.."级",x+19,y+30,49,26,16,white):SetStyle{textStroke={width=2,color=ink}}
    mark(p,v,x-30,y-29)
    if chosen then glyph(p,45,x+30,y-31,31) end
end

local function attribute(id,bp)
    local name=require("hero_attributes").definition(id).note
    return name..string.format("%+g",bp/100).."%"
end
local function choose(c,slot,pick,offset)
    if c.mask then c.mask:Destroy() end
    local view=c.view
    local old=view.slots[slot]
    local v=pick or old or view.all[1]
    local function dismiss()
        c.mask:Destroy()
        c.mask=nil
        if c.figures then c.figures:SetVisible(true) end
    end
    c.figures:SetVisible(false)
    local mask=put(c.root,UI.Panel{id="pet_dismiss",backgroundColor={31,41,45,186},onClick=dismiss},360,c.height/2,720,c.height)
    local extra=math.max(-60,c.bottom-1280)
    c.mask=mask
    actor(mask,v.s,360,318,218)
    badge(mask,360,438,roster.names[slot],true)
    text(mask,v.s.name,360,482,235,42,26,white)
    tap(mask,"chooser",360,814+extra/2,628,590+extra,function()end)
    plate(mask,360,814+extra/2,628,590+extra,"#FFF6E6","#9C805F")
    mini(mask,v,142,621)
    text(mask,"灵宠定位",310,582,193,36,21)
    text(mask,roster.focus(v.s),310,638,210,44,18,jade)
    text(mask,"收集加成",518,582,171,36,21)
    text(mask,("三维 +%g%%"):format(v.bonus[1]/100),518,638,177,42,20,jade)
    local traits,halos={},{}
    for _,a in ipairs(roster.traits(v,view.record)) do
        traits[#traits+1]=attribute(a.type,a.scale~=0 and a.scale or a.up)
    end
    local buffs,loss=roster.halo(v)
    for _,a in ipairs(buffs) do halos[#halos+1]=attribute(a.type,a.up) end
    if loss then halos[#halos+1]=("每2秒削减敌方%g点能量"):format(loss) end
    local enemy=v.s.item==6018 or v.s.item==6023
    for row=0,1 do
        if row==0 or #traits>4 then
            text(mask,(row==0 and "主宠天赋  " or "")..table.concat(traits,"  ",1+4*row,math.min(#traits,4+4*row)),
                360,#traits>4 and 668+row*23 or 681,598,27,17,brown)
        end
    end
    if #halos>0 then
        text(mask,(enemy and "敌方光环  " or "角色光环  ")..table.concat(halos,"  "),360,715,598,33,17,jade)
    end
    section(mask,758,"可选灵宠")
    local body,list=scroll(mask,c.opt,"choices",360,878+extra/2,560,173+extra,math.ceil(#view.all/5)*110)
    for i,item in ipairs(view.all) do
        local x,y=66+107*((i-1)%5),55+110*((i-1)//5)
        mini(body,item,x,y,item==v)
        tap(body,"pick_"..item.uid,x,y,99,99,function()
            choose(c,slot,item,select(2,list:GetScroll()))
        end)
    end
    if offset then list:SetScrollDirect(0,offset) end
    plate(mask,360,1030+extra,195,58,old==v and "#E1D9C5" or "#EBC078","#6E502E")
    text(mask,old==v and "已上阵" or old and "替换" or "上阵",360,1030+extra,180,48,24)
    tap(mask,"confirm",360,1030+extra,195,66,function()
        if old==v or c.busy then return end
        c.busy=true
        local ok,why=c.assign(slot,v.uid)
        c.busy=false
        if not ok then c.opt.notify(why);return end
        dismiss()
        c.refresh()
    end)
    text(mask,"点击空白处返回",360,c.bottom-130,270,40,21,white)
end

local function home(c)
    local p,view=c.root,c.view
    local figures=put(p,UI.Panel{pointerEvents="none"},360,280,720,560)
    c.figures=figures
    for i,x in ipairs({360,119,601}) do
        local v=view.slots[i]
        local y=i==1 and 452 or 402
        local locked=not v and view.level<roster.unlock[i]
        if v then
            local radius=i==1 and 96 or 66
            require("hero_realm_skin").ornament(figures,x,y,radius*2,22,function(_,_,vg)
                for _,scale in ipairs({1,.72}) do
                    nvgBeginPath(vg)
                    nvgEllipse(vg,radius,11,radius*scale,10*scale)
                    nvgFillColor(vg,nvgRGBA(73,49,31,25))
                    nvgFill(vg)
                end
            end)
            local w=math.min(v.s.w,i==1 and 236 or 182)
            actor(figures,v.s,x,y-w*v.s.h/v.s.w/2+(v.s.id=="falcon" and -12 or 3),w)
        else
            circle(figures,x,y-83,83,"#FFF7E9","#655C43")
            circle(figures,x,y-83,74,nil,"#AD9263")
            glyph(figures,locked and 35 or 36,x,y-83,60)
            if not locked and #view.active>0 then dot(figures,x+30,y-112) end
        end
        badge(p,x,y+32,roster.names[i],i==1)
        local name=v and v.s.name or locked and roster.unlock[i].."级开启" or "点击上阵"
        text(p,name,x,y+71,181,40,i==1 and 25 or 21):SetStyle{textStroke={width=3,color="#FFF6DE"}}
        tap(p,"slot_"..i,x,y-43,193,263,function()
            if locked then c.opt.notify("角色达到"..roster.unlock[i].."级开启")
            elseif #view.all==0 then c.opt.notify("尚未获得灵宠")
            else choose(c,i) end
        end)
    end
    plate(p,360,591,650,57,"#F9EFD9","#987958")
    plate(p,360,591,642,49,nil,"#CEB589"):SetStyle{borderWidth=1.5}
    text(p,"收集加成",119,591,119,34,21)
    D.rect(p,188,591,1,26,"#B79869")
    for i,name in ipairs({"攻击","生命","防御"}) do
        local x=233+150*(i-1)
        text(p,name,x,591,59,33,19,brown)
        text(p,string.format("+%g%%",view.bonus),x+68,591,98,33,21,jade)
    end
    tap(p,"bonus",360,591,650,56,function()c.opt.notify("收集同种灵宠只计算一次，天赋需上阵后生效")end)
    local function block(list) return math.max(1,math.ceil(#list/4))*224+60 end
    local height=block(view.active)+block(view.extra)
    local visible=c.bottom-88-632
    local body,list=scroll(p,c.opt,"roster",360,632+visible/2,720,visible,height)
    local function group(rows,y,label,empty)
        section(body,y,label.."（"..#rows.."）")
        if #rows==0 then text(body,empty,360,y+83,625,46,20,brown) end
        local accents,batch={}
        for i,v in ipairs(rows) do
            local col,cy=(i-1)%4,y+140+224*((i-1)//4)
            if col==0 then
                local count=math.min(4,#rows-i+1)
                for k=0,count-1 do accents[k]=cardBack(body,rows[i+k],108+168*k,cy) end
                batch=petRow(body,list,720,cy-19,count)
            end
            card(body,v,108+168*col,cy,accents[col],batch,function()
                c.offset=select(2,list:GetScroll())
                require("hero_pet_detail").show(c,v)
            end)
        end
    end
    group(view.active,33,"已生效","暂无灵宠，可前往图鉴查看")
    group(view.extra,29+block(view.active),"未生效","同种灵宠只生效一只")
    list:SetScrollDirect(0,c.offset or 0)
    c.list=list
end

local function jadeAmount(p,x,y,amount)
    put(p,tile("rewards",7,57),x-29,y,38,38)
    text(p,tostring(amount),x+16,y,82,38,22)
end
local function trade(c,req,tab)
    if c.busy or c.entry then return end
    c.busy=true
    local ok,why=c.trade(req)
    c.busy=false
    if ok and tab then c.tab=tab end
    c.reveal=ok and (req.action=="open" or req.action=="refresh" or req.action=="buy")
    c.mask=nil
    c.refresh()
    if not ok then c.opt.notify(why) end
end

local function recruit(c)
    local p,view=c.root,c.view
    local record=view.record
    if not record then return end
    local round=tonumber(record.round)
    local heading=put(p,UI.Panel{id="pet_heading",pointerEvents="box-none"},90,48+c.top,180,96)
    page.title(heading,"pet")
    local cards={}
    plate(p,137,147+c.top,203,43,"#FFF3DC","#826749")
    jadeAmount(p,107,147+c.top,view.jade)
    circle(p,215,147+c.top,34,jade,"#5D4729")
    text(p,"+",215,145+c.top,30,31,22,white)
    tap(p,"jade",215,147+c.top,52,56,function()c.opt.notify("集齐灵宠图鉴组合可获得引魂玉")end)
    for i,r in ipairs(record.offers) do
        local s=P.items[tonumber(r.item)]
        local p=put(p,UI.Panel{id="pet_offer_"..i,pointerEvents="box-none"},140+220*(i-1),471,200,418)
        cards[i]=p
        local x=100
        local sold=tonumber(r.bought)==1
        local w=math.min(s.w,182,173*s.w/s.h)
        actor(p,s,x,208-w*s.h/s.w/2,w,sold)
        badge(p,x,266,s.name,false)
        local owned=view.best[s.id]~=nil
        text(p,owned and "已获得" or "未获得",x,318,135,40,19,owned and brown or "#A33826")
        tap(p,"candidate_"..i,x,174,200,335,function()
            c.opt.notify(s.name.." · "..roster.focus(s).." · 三维+"..(s.bonus//100).."%")
        end)
        plate(p,x,381,160,56,sold and "#E1D9C5" or "#FBEAC9","#947758")
        if sold then text(p,"已招募",x,381,144,42,21,brown)
        else
            jadeAmount(p,x,381,s.price[2])
            tap(p,"buy_"..i,x,381,170,62,function()
                trade(c,{action="buy",slot=i,id=s.item,round=round})
            end)
        end
    end
    local wishY=833+(c.bottom-1280)*.5
    section(p,wishY-100,"心愿灵宠")
    plate(p,360,wishY,628,127,"#F9F1E1","#9C805F")
    plate(p,133,wishY,83,83,"#F6E6CC","#93734A")
    local wish=P.items[tonumber(record.wish)]
    if wish then actor(p,wish,133,wishY,math.min(74,72*wish.w/wish.h)) else text(p,"+",133,wishY-4,70,62,38,brown) end
    text(p,wish and wish.name or "点击选择心仪灵宠",365,wishY-15,312,47,24)
    text(p,"心愿进度  "..record.misses.."/"..P.cfg.pool.limit,365,wishY+26,288,32,18,brown)
    tap(p,"wish",294,wishY,464,105,function()
        if c.entry then return end
        local overlay=tap(p,"wish_close",360,c.height/2,720,c.height,function()c.mask=nil;c.refresh()end)
        c.mask=overlay
        overlay:SetStyle{backgroundColor={24,28,27,161}}
        local mask=put(overlay,UI.Panel{pointerEvents="box-none"},360,(c.top+c.bottom)/2,720,1280)
        plate(mask,360,640,648,412,"#FFF7EA","#987958")
        section(mask,486,"选择心愿")
        for i,s in ipairs(P.wishes) do
            local x,y=138+148*((i-1)%4),566+143*((i-1)//4)
            actor(mask,s,x,y,math.min(104,85*s.w/s.h))
            text(mask,s.name,x,y+60,136,32,19,s==wish and jade or ink)
            tap(mask,"wish_"..s.id,x,y+18,134,127,function()
                trade(c,{action="wish",id=s==wish and 0 or s.item})
            end)
        end
        text(mask,"再次点击已选灵宠可取消心愿",360,811,500,32,18,brown)
    end)
    circle(p,596,wishY,44,jade,"#84643C")
    text(p,"?",596,wishY-1,36,40,26,white)
    tap(p,"wish_info",596,wishY,64,70,function()c.opt.notify("设置心愿后，每出现"..P.cfg.pool.limit.."只五品灵宠必有心愿灵宠")end)
    local cost=P.cfg.pool.refresh
    local button=put(p,UI.Panel{id="pet_refresh_group",pointerEvents="box-none"},360,c.bottom-247,254,150)
    plate(button,127,44,240,66,jade,"#56472F")
    text(button,"刷新",127,43,190,55,26,white)
    tap(button,"refresh",127,44,245,72,function()trade(c,{action="refresh",round=round})end)
    jadeAmount(button,127,113,cost[2])
    text(p,"刷新将更换当前所有候选灵宠",360,c.bottom-156,526,40,19,brown)
    if c.reveal then
        c.reveal=nil
        entry.play(c,heading,cards,button)
    end
end

local function book(c)
    local view=c.view
    local first,last=105+c.top,c.bottom-277
    local center=(first+last)/2
    plate(c.root,360,center,662,last-first,"#FFF7EA","#9C805F")
    local p,list=scroll(c.root,c.opt,"pet_book_list",360,center,646,last-first-28,#view.books*356)
    local complete=0
    for i,b in ipairs(view.books) do
        local g=b.g
        local n,y=#g.members,25+356*(i-1)
        plate(p,323,y+109,608,239,i%2==1 and "#F1E6D9" or "#E3E9DE","#BEAF93")
        local batch=petRow(p,list,646,y+113,n)
        for k,id in ipairs(g.members) do
            local x=323+(k-(n+1)/2)*605/n
            local s=P.items[id]
            local owned=view.best[s.id]~=nil
            text(p,s.name,x,y+28,140,40,20)
            local icon=actor(p,s,x,y+113,math.min(118,112*s.w/s.h),not owned)
            if batch then batch:AddIcon(icon) end
            tap(p,"book_"..s.id,x,y+90,138,174,function()
                c.opt.notify(s.name.." · "..(owned and "已收集" or P.eligible[id] and "可前往招募" or s.season>0 and "赛季限定" or "限定灵宠"))
            end)
        end
        if b.n==n then complete=complete+1 end
        text(p,g.name.."（"..b.n.."/"..n.."）",323,y+194,430,42,23,brown)
        for j,award in ipairs(g.rewards) do
            D.reward(c.opt.root,p,{itemId=award[1],count=award[2]},72+(j-1)*90,y+283,80,nil,
                "pet_book_reward_"..g.id.."_"..j)
        end
        plate(p,538,y+283,145,46,b.ready and jade or "#FBEAC9","#926335")
        text(p,b.claimed and "已领取" or b.ready and "领取" or "未集齐",538,y+283,130,36,21,b.ready and white or ink)
        if b.ready then
            dot(p,604,y+263)
            tap(p,"claim_"..g.id,538,y+283,156,64,function()
                c.bookOffset=select(2,list:GetScroll())
                trade(c,{action="claim",id=g.id})
            end)
        end
    end
    list:SetScrollDirect(0,c.bookOffset or 0)
    section(c.root,c.bottom-239,"图鉴进度")
    plate(c.root,360,c.bottom-163,650,57,"#F9EFD9","#987958")
    text(c.root,"已收集 "..#view.active.."/"..#roster.species,206,c.bottom-163,250,39,21)
    text(c.root,"集齐组合 "..complete.."/"..#view.books,511,c.bottom-163,250,39,21,jade)
end
local pages={home,recruit,book}
function M.show(c)
    local p=c.root
    if c.list then c.offset=select(2,c.list:GetScroll());c.list=nil end
    p:ClearChildren()
    c.mask=nil
    local tab=c.tab or 1
    if tab~=2 then page.title(p,"pet",c.top) end
    page.action(p,c.helpX,c.top+42,"说明",39)
    tap(p,"help",c.helpX,c.top+51,84,88,function()
        c.opt.notify(({"主战宠物出击，协战天赋加在主战宠物身上","点击价格招募，刷新会替换全部候选","集齐组合即可领奖，每组限领一次"})[tab])
    end)
    local tabY=c.bottom-46
    page.back(p,c.opt,"pet_back",c.opt.back,tabY)
    for i,name in ipairs({"灵宠","招募","图鉴"}) do
        local x=369+(i-2)*162
        page.tab(p,x,tabY,name,i==tab)
        if i==3 and c.view.canClaim then dot(p,x+55,tabY-22) end
        tap(p,"tab_"..i,x,tabY,154,78,function()
            if i==2 and not c.view.record then trade(c,{action="open"},2);return end
            if i~=tab then
                entry.stop(c)
                c.tab,c.reveal=i,i==2
                c.refresh()
            end
        end)
    end
    pages[tab](c)
end
return M
