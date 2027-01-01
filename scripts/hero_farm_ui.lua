local UI=require("urhox-libs/UI")
local Battle=require("hero_gear_battle")
local D=require("hero_dialog")
local skin=require("hero_realm_skin")
local S=require("hero_scroll_skin")
local Theme=require("urhox-libs/UI/Core/Theme")
local progress=require("hero_progress_bar")
local J=require("hero_juling")
local F=require("hero_farm")
local put,C=D.put,F.cfg
local white,ice,gold,mint,red="#FFFFFF","#546C87","#A15E1F","#257365","#AD412E"
local function signed(v) return v>0 and "+"..v or tostring(v) end
local function timeText(sec)
    if sec>=86400 then return (sec//86400).."天"..(sec//3600%24).."小时" end
    if sec>=3600 then return (sec//3600).."小时"..(sec//60%60).."分" end
    if sec>=60 then return (sec//60).."分"..(sec%60).."秒" end
    return sec.."秒"
end
return function(root,opt,state,now,art,label,show,screen,source)
    local p=UI.Panel{id="farm_main",position="absolute",left=0,top=0,width="100%",height="100%"}
    root:AddChild(p)
    local footer=UI.Panel{position="absolute",bottom=0,left=0,width=1080,height=1920,pointerEvents="box-none"}
    p:AddChild(footer)
    local view,stamp,mask,flashAt,refresh
    local function hit(id,x,y,w,h,fn,visual,parent)
        local b=put(parent or p,UI.Panel{id="farm_"..id,onClick=function()
            if not mask then refresh(now());fn() end
        end},x,y,w,h)
        if opt.bindPressFeedback then opt.bindPressFeedback(b,visual) end
        return b
    end
    local face=Theme.FontFace(nil,"bold")
    local function fit(t,s,c,size,w)
        if t.props.text~=s then
            while size>14 and UI.MeasureTextWidth(s,Theme.FontSize(size),face)>w*1.5 do size=size-1 end
            t:SetStyle{fontSize=size}
        end
        show(t,s,c)
    end
    local function ink(parent,s,x,y,w,size,color,left)
        local t=D.label(s,size,color or "#365D80")
        if left then t:SetStyle{textAlign="left"} end
        return put(parent,t,x,y,w,38)
    end
    skin.titlePlate(p,"灵田",360,75,200,36,44)
    art(p,"icon_104",108,141,58,58)
    local idle=label(p,"",220,141,190,17)
    local total=label(p,"",408,141,205,17)
    local recruit=hit("hire",583,141,124,68,function()p.offer(0)end)
    S.actionFace(recruit,62,34,116,50,false)
    put(recruit,D.label("招募",28,"#A35B21"),62,33,108,46)
    art(p,"df_jdt_01",360,198,548,32)
    local fill=art(p,"df_jdt_02",360,198,548,32)
    local renderFill=fill.Render
    -- 只裁切绘制范围，避免每帧修改布局。以结算锚点计时，掉帧或切页后直接对齐。
    function fill:Render(vg)
        if not view then return end
        local elapsed=math.max(0,Battle.now()-view.farmAt*1000)
        local period=C.tick*1000
        local fraction=1-(elapsed%period)/period
        local l=self:GetAbsoluteLayout()
        nvgSave(vg)
        nvgIntersectScissor(vg,l.x,l.y,l.w*fraction,l.h)
        renderFill(self,vg)
        nvgRestore(vg)
    end
    local clock=D.progressText(label(p,"",360,198,280,16))
    local dot
    local notice=label(footer,"",360,1171,665,17,gold)
    local function message(s)
        flashAt=now()
        show(notice,s,"#FFE59B")
    end
    local function submit(req)
        req.action,req.level="juling",view.level
        local ok=Battle.change(req)
        refresh(now())
        if not ok then message("操作未保存，请重试");return end
        if req.op=="hire" then message("招募成功，点击加号分配仆役")
        elseif req.op=="field" then message(F.names[req.index].."升至 "..view["field"..req.index].." 级")
        else message("已调整"..F.names[req.index].."仆役人数") end
    end
    local function dismiss()
        if mask then mask:Destroy();mask=nil end
    end
    local function dialog(title,w,h)
        local host
        mask,host=require("hero_fullscreen").pageMask(screen,"farm_modal",{5,12,29,180},dismiss)
        local panel=S.card(host,360,640,w,h,"farm_card")
        S.heading(panel,title,"farm_close",dismiss,opt.bindPressFeedback)
        return panel
    end
    local function line(panel,s,y)
        local w=panel.props.width/1.5
        return put(panel,D.label(s,24,"#365D80"),w/2,y,w-40,40)
    end
    function p.offer(i)
        local hire=i==0
        if hire and view.workers>=F.maxWorkers then message("仆役人数已达上限");return end
        local lv=view["field"..i]
        local nextRow=not hire and C[i][lv+1]
        if not hire and not nextRow then message("设施已满级");return end
        local panel=dialog(hire and "招募仆役" or "升级"..F.names[i],517,518)
        local cost=hire and C.hire or F.row(view,i).cost
        local key=hire and "food" or "wood"
        local name=hire and "食物" or "木材"
        line(panel,hire and "招募 1 名仆役，可派往任意空闲工位" or "升级后可增加储量和仆役工位",104)
        S.art(panel,"bb_ys_03",258,124,478,4)
        S.art(panel,"sy_ys_01",107,298,148,41)
        for n=0,2 do S.art(panel,"jb_ys_04",350,166+52*n,279,38) end
        art(panel,hire and "icon_105" or "icon_106",107,210,108,108)
        local function showCost()
            local index=hire and 1 or 2
            source(view,index,cost,function()dismiss();message("请派遣仆役前往"..F.names[index])end)
        end
        require("hero_item_access_ui").hit(panel,key,107,210,108,108,nil,showCost)
        put(panel,D.label(name,28,"#FFFFFF"),107,298,130,38)
        local function stat(y)
            local t=D.label("",30,white,"#35587D")
            t:SetStyle{textAlign="left"}
            put(panel,t,352,y,244,37)
            return function(s,c)
                fit(t,s,c or white,24,228)
            end
        end
        local first,second,price=stat(166),stat(218),stat(270)
        if hire then
            first("仆役总数 "..view.workers.." → "..(view.workers+1))
            second("闲置仆役 "..F.idle(view).." → "..(F.idle(view)+1))
        else
            first("储量上限 "..F.row(view,i).cap.." → "..nextRow.cap)
            second("仆役工位 "..F.row(view,i).slots.." → "..nextRow.slots)
        end
        function mask.sync()
            price(name.."消耗 "..view[key].." / "..cost,view[key]<cost and "#FFCEAB" or white)
        end
        mask.sync()
        S.button(panel,"farm_cancel","取消",132,414,true,dismiss)
        S.button(panel,"farm_confirm",hire and "招募" or "升级",384,414,false,function()
            if not mask then return end
            refresh(now())
            if view[key]<cost then return showCost() end
            dismiss()
            submit(hire and {op="hire",count=view.workers} or {op="field",index=i,rank=lv})
        end)
    end
    art(p,"phb_btn_01",57,75,48,48)
    hit("help",57,75,84,84,function()
        require("hero_help_ui").show(opt,600,function(h)
            local host
            mask,host=require("hero_fullscreen").pageMask(screen,"farm_modal",{5,12,29,180},dismiss)
            return S.titledCard(host,360,640,600,h,"farm_card","灵田说明","farm_close",dismiss,nil,opt.bindPressFeedback)
        end,{
            {"生产与耗粮","每 "..C.tick.." 秒结算一次，离线期间照常生产。",
                "兽场每人产 1 食物，招募 1 人消耗 "..C.hire.." 食物。",
                "每人耗粮为林场 "..C.eat[2].."，药园 "..C.eat[3].."，矿场 "..C.eat[4].."。",
                "缺粮时三处停工，兽场补足一轮后自动复工。",
                "已满仓的设施停止生产，不再耗粮。"},
            {"分配与升级","点加号派遣闲置仆役，点减号收回仆役。",
                "消耗木材升级设施，可扩大仓库、增加工位。","木材、灵草和玄铁可在聚灵阵页直接使用。"}
        })
    end)
    local function assign(i,d)
        local n=view["men"..i]
        if d==-1 and n==0 then message("这里没有仆役可以收回");return end
        if d==1 then
            if n>=F.row(view,i).slots then message("工位已满，请先升级"..F.names[i]);return end
            if F.idle(view)==0 then message("暂无闲置仆役，可招募或从其他设施调回");return end
            if F.demand(view)+C.eat[i]>F.row(view,1).cap then message("请先升级兽场扩大粮仓");return end
        end
        submit{op="assign",index=i,delta=d,count=n}
    end
    local rows={}
    -- 行内控件使用相对坐标，屏幕高度变化只调整行间距。
    for i=1,4 do
        local box=put(p,UI.Panel{pointerEvents="box-none"},360,107,720,214)
        local row={box=box}
        rows[i]=row
        art(box,"df_ys_30",360,107,696,211)
        art(box,"df_ys_29",360,174,650,42)
        art(box,"icon_"..(104+i),102,78,106,106)
        hit("stock_"..i,102,78,106,106,function()
            source(view,i,nil,function()message("请派遣仆役前往"..F.names[i])end)
        end,nil,box)
        row.wood=art(box,"icon_106",522,127,30,30)
        local set,minus,plus=require("hero_detail_ui").stepper(box,476,632,174,26)
        row.setMen=set
        for _,d in ipairs({-1,1}) do
            local kind=d<0 and "minus" or "plus"
            hit(kind.."_"..i,554+78*d,174,62,62,function()assign(i,d)end,d<0 and minus or plus,box)
        end
        local up=hit("up_"..i,565,85,133,64,function()p.offer(i)end,nil,box)
        S.actionFace(up,66.5,32,130,56,false)
        row.up=put(up,D.label("升级",30,"#A35B21"),66.5,30,110,46)
        row.bar=progress(box,309,117,278,34)
        row.name=ink(box,"",291,38,240,31,"#284E74",true)
        row.rate=ink(box,"",291,75,240,26,nil,true)
        row.cost=ink(box,"",587,127,99,24)
        row.status=ink(box,"",558,41,211,29,mint)
        row.count=D.progressText(label(box,"",309,117,270,17))
        row.info=label(box,"",246,174,375,16)
    end
    local function layout(extra)
        for i,row in ipairs(rows) do
            row.box:SetStyle{top=(237+(i-1)*226+extra*i/5)*1.5}
        end
    end
    refresh=function(at)
        view,stamp=J.view(state(),at),at
        local remain=C.tick-math.max(0,at-view.farmAt)
        local lack,use=F.shortage(view)
        local stopped=lack and view.men1==0
        show(idle,"闲置仆役  "..F.idle(view))
        show(total,"已派遣 "..(view.workers-F.idle(view)).." / "..view.workers)
        fill:SetVisible(not stopped)
        show(clock,stopped and "缺粮停工" or remain..(lack and " 秒后补粮" or " 秒后结算"))
        if not dot then dot=art(footer,"common_redpoint",535,1206,30,30) end
        dot:SetVisible(J.ready(state(),at))
        for i,r in ipairs(rows) do
            local lv,n,stock=view["field"..i],view["men"..i],view[F.keys[i]]
            local cfg=F.row(view,i)
            local net=i==1 and n-use or n
            local full=stock>=cfg.cap
            local max=not C[i][lv+1]
            show(r.name,F.names[i].."  "..lv.."级")
            local rate=n
            if i>1 then rate=lack and 0 or math.min(n,math.max(0,cfg.cap-stock))
            elseif full and net>0 then rate=use end
            show(r.rate,F.goods[i].." "..signed(rate).." / "..C.tick.."秒",rate==0 and ice or "#365D80",rate>=100 and 15 or 17)
            r.setMen(n.." / "..cfg.slots)
            show(r.up,max and "满级" or "升级")
            r.wood:SetVisible(not max)
            fit(r.cost,max and "" or tostring(cfg.cost),view.wood<cfg.cost and red or "#365D80",24,96)
            fit(r.info,i==1 and "每轮耗粮 "..(lack and 0 or use).."   食物净产 "..signed(rate-(lack and 0 or use))
                or lack and n>0 and not full and "本轮停工，不消耗食物"
                or "每名仆役每轮消耗 "..C.eat[i].." 食物",white,24,366)
            r.bar(stock/cfg.cap)
            fit(r.count,stock.." / "..cfg.cap,white,25,262)
            local status,col
            if n==0 and net==0 and not full then status,col="待派遣",ice
            elseif net<0 then
                local batches=stock//(-net)
                if lack then status,col=n>0 and "正在补粮" or "请派人产粮",red
                else
                    status,col=timeText((batches-1)*C.tick+remain).."后耗尽",red
                    for j=2,4 do
                        local free=F.row(view,j).cap-view[F.keys[j]]
                        if free>0 and free<batches*view["men"..j] then status,col="消耗中",gold end
                    end
                end
            elseif full then status,col="已储满",gold
            elseif net==0 then status,col=(i==1 and "收支平衡" or "停工中"),ice
            elseif i>1 and lack then status,col="缺粮停工",red
            else
                local rounds=(cfg.cap-stock+net-1)//net
                if i>1 and view.food+rounds*(view.men1-use)<0 then
                    status,col="生产中",mint
                else status,col=timeText((rounds-1)*C.tick+remain).."后储满",mint end
            end
            fit(r.status,status,col,24,200)
        end
        if mask and mask.sync then mask.sync() end
        if not flashAt or at-flashAt>2 then
            local hint=F.idle(view)==view.workers and "点击各处的加号派遣仆役，建议先去兽场产粮"
                or stopped and "食物不足，请将仆役调往兽场"
                or lack and "兽场正在产粮，凑齐 "..use.." 食物后自动复工"
                or "木材、灵草、玄铁可直接用于升级聚灵阵"
            show(notice,hint,lack and "#FFB99D" or white)
        end
    end
    function p:Update()
        local at=now()
        if at~=stamp then refresh(at) end
    end
    return {node=p,footer=footer,bg="image/ui_bg/lingtian.jpg",layout=layout,refresh=refresh,blocked=function()return mask~=nil end}
end
