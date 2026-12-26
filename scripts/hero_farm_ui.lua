local UI=require("urhox-libs/UI")
local Battle=require("hero_gear_battle")
local D=require("hero_dialog")
local skin=require("hero_realm_skin")
local J=require("hero_juling")
local F=require("hero_farm")
local put,C=D.put,F.cfg
local white,ice,gold,mint,red="#FFFFFF","#C0EAFF","#FFE59B","#91FFC5","#FFA38D"
local function signed(v) return v>0 and "+"..v or tostring(v) end
local function timeText(sec)
    if sec>=86400 then return (sec//86400).."天"..(sec//3600%24).."小时" end
    if sec>=3600 then return (sec//3600).."小时"..(sec//60%60).."分" end
    if sec>=60 then return (sec//60).."分"..(sec%60).."秒" end
    return sec.."秒"
end
return function(root,opt,state,now,art,label,show)
    local p=put(root,UI.Panel{id="farm_main",backgroundImage="image/ui_bg/lingtian.jpg",
        backgroundFit="cover",backgroundColor="#254566"},360,640,720,1280)
    local view,stamp,mask,flashAt,refresh
    local function hit(id,x,y,w,h,fn)
        local b=put(p,UI.Panel{id="farm_"..id,onClick=function()
            if not mask then refresh(now());fn() end
        end},x,y,w,h)
        if opt.bindPressFeedback then opt.bindPressFeedback(b) end
        return b
    end
    local function bar(x,y,w,h)
        put(p,UI.Panel{backgroundColor="#112F52",borderRadius=12,borderWidth=1.5,borderColor="#80B4D6",
            pointerEvents="none"},x,y,w,h)
        local f=put(p,UI.Panel{backgroundColor="#258CA8",borderRadius=10,pointerEvents="none"},x-w/2+3,y,1,h-4)
        return function(r)
            f:SetVisible(r>0)
            f:SetStyle{width=math.max(1,(w-4)*1.5*math.min(1,r))}
        end
    end
    skin.titlePlate(p,"灵田",360,75,200,44)
    art(p,"df_ys_22",360,176,662,108)
    art(p,"icon_104",80,168,58,58)
    local idle=label(p,"",218,153,226,22,gold)
    local total=label(p,"",218,194,218,19,ice)
    local recruit=hit("hire",381,175,116,68,function()p.offer(0)end)
    art(recruit,"hz_btn_02",58,34,116,52)
    put(recruit,D.label("招募",35,"#905521"),58,33,108,46)
    local clock=label(p,"",562,157,226,20)
    local countdown=bar(563,195,192,16)
    local dot
    local notice=label(p,"",360,1171,665,21,gold)
    local function message(s)
        flashAt=now()
        show(notice,s,gold)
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
    local function dialog(title,h)
        mask=put(p,UI.Panel{id="farm_modal",backgroundColor={5,12,29,180},onClick=dismiss},360,640,720,1280)
        local panel=D.card(mask,360,640,600,h,opt,"farm_card")
        skin.heading(panel,title,"farm_close",dismiss,opt.bindPressFeedback)
        return panel
    end
    local function line(panel,s,y,col)
        return put(panel,D.label(s,31,col or "#52341C"),300,y,558,42)
    end
    function p.offer(i)
        local hire=i==0
        if hire and view.workers>=F.maxWorkers then message("仆役人数已达上限");return end
        local lv=view["field"..i]
        local nextRow=not hire and C[i][lv+1]
        if not hire and not nextRow then message("设施已满级");return end
        local panel=dialog(hire and "招募仆役" or "升级"..F.names[i],412)
        local cost=hire and C.hire or F.row(view,i).cost
        local key=hire and "food" or "wood"
        local name=hire and "食物" or "木材"
        if hire then
            line(panel,"招募 1 名仆役，可派往任意有空位的设施",115)
            line(panel,"闲置仆役   "..F.idle(view).." → "..(F.idle(view)+1),175,"#23645D")
        else
            line(panel,"储存上限   "..F.row(view,i).cap.." → "..nextRow.cap,115)
            line(panel,"仆役上限   "..F.row(view,i).slots.." → "..nextRow.slots,175,"#23645D")
        end
        local price=line(panel,"",245)
        function mask.sync()
            price:SetText(name.."   "..view[key].." / "..cost)
            price:SetStyle{fontColor=view[key]>=cost and "#23645D" or "#B33B24"}
        end
        mask.sync()
        D.button(panel,"farm_cancel","取消",175,336,true,dismiss)
        D.button(panel,"farm_confirm",hire and "招募" or "升级",425,336,false,function()
            if not mask then return end
            refresh(now())
            dismiss()
            if view[key]<cost then message(name.."不足，还需 "..(cost-view[key]));return end
            submit(hire and {op="hire",count=view.workers} or {op="field",index=i,rank=lv})
        end)
    end
    art(p,"phb_btn_01",57,75,48,48)
    hit("help",57,75,84,84,function()
        local panel=dialog("灵田说明",518)
        for i,s in ipairs({
            "每 "..C.tick.." 秒结算一次，离线期间照常生产。",
            "兽场每人产 1 食物，招募 1 人消耗 "..C.hire.." 食物。",
            "每人耗粮   林场 "..C.eat[2].."，药园 "..C.eat[3].."，矿场 "..C.eat[4].."。",
            "缺粮时先等兽场补足。满仓后停止生产和耗粮。",
            "点减号收回仆役，再点加号派往其他设施。",
            "消耗木材升级设施，可扩大仓库、增加工位。",
            "木材、灵草和玄铁可在聚灵阵页直接使用。"
        }) do line(panel,s,52+i*57) end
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
    for i=1,4 do
        local y=350+(i-1)*229
        art(p,"df_ys_22",360,y,662,212)
        art(p,"icon_"..(104+i),92,y-37,76,76)
        local row={}
        rows[i]=row
        row.name=label(p,"",216,y-62,180,24,gold)
        row.rate=label(p,"",211,y-19,174,18)
        row.men=label(p,"",404,y-41,116,21)
        for _,d in ipairs({-1,1}) do
            local kind=d<0 and "minus" or "plus"
            local b=hit(kind.."_"..i,404+85*d,y-41,58,72,function()assign(i,d)end)
            D.symbol(b,kind,29,36,42)
        end
        local up=hit("up_"..i,598,y-52,133,64,function()p.offer(i)end)
        art(up,"hz_btn_02",66.5,32,133,58)
        row.up=put(up,D.label("升级",35,"#905521"),66.5,31,110,46)
        row.cost=label(p,"",598,y-2,176,18)
        row.info=label(p,"",278,y+23,448,18,ice)
        row.bar=bar(252,y+67,382,34)
        row.count=label(p,"",252,y+67,364,19)
        row.status=label(p,"",564,y+67,223,18,mint)
    end
    refresh=function(at)
        view,stamp=J.view(state(),at),at
        local remain=C.tick-math.max(0,at-view.farmAt)
        local use=F.cost(view)
        local lack=view.food+view.men1<use
        show(idle,"闲置仆役  "..F.idle(view))
        show(total,"已派遣 "..(view.workers-F.idle(view)).." / "..view.workers)
        show(clock,remain.." 秒后结算")
        countdown((C.tick-remain)/C.tick)
        if not dot then dot=art(p,"common_redpoint",535,1206,30,30) end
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
            show(r.rate,F.goods[i].." "..signed(rate).."/"..C.tick.."秒",rate==0 and ice or white,rate>=100 and 16 or 18)
            show(r.men,n.."/"..cfg.slots,white,cfg.slots>=1000 and 16 or 20)
            show(r.up,max and "满级" or "升级")
            show(r.cost,max and "" or "木材 "..cfg.cost,view.wood<cfg.cost and red or white)
            show(r.info,i==1 and "每轮耗粮 "..(lack and 0 or use).."   食物净产 "..signed(rate-(lack and 0 or use))
                or "每名仆役每轮消耗 "..C.eat[i].." 食物")
            r.bar(stock/cfg.cap)
            show(r.count,stock.." / "..cfg.cap)
            local status,col
            if net<0 then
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
            elseif i>1 and lack then status,col="等待补粮",red
            else
                local rounds=(cfg.cap-stock+net-1)//net
                if i>1 and view.food+rounds*(view.men1-use)<0 then
                    status,col="生产中",mint
                else status,col=timeText((rounds-1)*C.tick+remain).."后储满",mint end
            end
            show(r.status,status,col)
        end
        if mask and mask.sync then mask.sync() end
        if not flashAt or at-flashAt>2 then
            show(notice,lack and "食物不足，请将仆役调往兽场" or "木材、灵草、玄铁可直接用于升级聚灵阵",lack and red or white)
        end
    end
    function p:Update()
        local at=now()
        if at~=stamp then refresh(at) end
    end
    return {node=p,refresh=refresh,blocked=function()return mask~=nil end}
end
