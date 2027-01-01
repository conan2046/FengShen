-- 五行聚灵阵和灵田共用库存与存档事务。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Battle=require("hero_gear_battle")
local D=require("hero_dialog")
local J=require("hero_juling")
local C,put=J.cfg,D.put
local M={bg="image/ui_bg/juling.jpg"}
local points={{360,235,"df_ys_37"},{612,480,"df_ys_38"},{540,716,"df_ys_39"},
    {180,716,"df_ys_40"},{108,480,"df_ys_41"}}
local white,red,gold="#FFFFFF","#FF8974","#FFE599"
local function now() return Battle.now()//1000 end
local function state() return GD.main.heroResources.gear.juling end
local function pct(n)
    return string.format("%d.%02d",n//100,n%100):gsub("0+$",""):gsub("%.$","").."%"
end
local function art(p,k,x,y,w,h)
    if k=="df_ys_16" or k=="phb_btn_01" then
        return require("hero_scroll_skin").art(p,k,x,y,w,h)
    end
    local n=put(p,UI.Panel{backgroundImage="atlas:hero_juling:"..k,
        backgroundFit="fill",pointerEvents="none"},x,y,w,h)
    if k=="df_ys_30" then
        n.atlasSliceScale=1.5
        n:SetStyle{backgroundFit="sliced",backgroundSlice={0,33,0,34}}
    elseif k=="df_ys_22" then
        n.atlasSliceScale=1.5
        n:SetStyle{backgroundFit="sliced",backgroundSlice={15,14,17,13}}
    end
    return n
end
local function label(p,s,x,y,w,sz,color,id)
    return put(p,D.label(s,math.floor(sz*1.5),color or white,"#16395A",id),x,y,w,sz+12)
end
local function button(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="juling_"..id,onClick=fn},x,y,w,h)
end
local function amount(n)
    if n<1000000 then return tostring(n) end
    return string.format("%g万",n//1000/10)
end
local function show(n,s,color,sz)
    if sz then
        local font=math.floor(sz*1.5)
        if n.props.fontSize~=font then n:SetStyle{fontSize=font} end
    end
    if n.props.text~=s then n:SetText(s) end
    if color and n.props.fontColor~=color then n:SetStyle{fontColor=color} end
end

local active
function M.activePage() return active end
function M.open(opt,closed,openFarm)
    if active then return end
    if not state() or not state().farmAt then
        local ok=Battle.change{action="juling",op=state() and "migrate" or "start",
            level=state() and tonumber(state().level)}
        if not ok then closed();opt.notify("开阵保存失败，请重试");return end
    end
    local fullScreen=require("hero_fullscreen")
    local screen=UI.Panel{id="juling_main",zIndex=9800,coversScreen=true,onClick=function()end,
        backgroundColor="#142037",backgroundImage=M.bg,backgroundFit="cover"}
    opt.root:AddChild(screen)
    local content,extra,farm
    local page=UI.Panel{position="absolute",left=0,top=0,width="100%",height="100%"}
    local p=put(page,UI.Panel{pointerEvents="box-none"},360,480,720,960)
    local lower=UI.Panel{position="absolute",bottom=0,left=0,width=1080,height=1920,pointerEvents="box-none"}
    page:AddChild(lower)
    fullScreen.watchPage(screen,1280,function(host,h)
        content,extra=host,h-1280
        p:SetStyle{top=extra*.75}
        if farm then farm.layout(extra) end
    end)
    content:AddChild(page)
    active=screen
    require("hero_realm_skin").titlePlate(page,"五行聚灵阵",360,75,266,44)
    art(p,"df_ys_44",360,478,536,536)
    local press=require("hero_juling_fx").formation(p,points)
    art(p,"df_ys_16",360,478,282,40)
    local center=label(p,"",360,478,265,28,white,"juling_qi")
    local gain=label(p,"",360,434,165,23,"#C1FBFF")
    local tip=label(p,"",360,873,676,23,gold)
    local nodes,materials={},{}
    local view,stamp,mask,tipTime,gainTime,busy
    local function message(s)
        tipTime=0
        show(tip,s)
        tip:SetStyle{opacity=1}
    end
    local refresh,selectTab
    local function source(s,i,need,go)
        local F=require("hero_farm")
        local name=i and F.goods[i] or "灵气"
        local action=i and F.names[i].."生产" or "阵法自动聚气"
        local desc=i and ("派遣仆役前往"..F.names[i].."生产，储满后暂停。") or
            ("聚灵阵每"..C.tick.."秒产生灵气，提升阵法等级可增加产量和储量。")
        require("hero_item_access_ui").show({name=name,amount=i and s[F.keys[i]] or s.qi,
            quality=3,description=desc,drawIcon=function(parent,x,y,size)
                art(parent,i and "icon_"..(104+i) or "df_ys_44",x,y,size,size)
            end,routes={{name=i and "灵田" or "聚灵阵",action=action,run=go or function()
                if active==screen then selectTab(i and 2 or 1) end
            end}}},need)
    end
    button(p,"qi_source",360,478,265,40,function()source(view)end)
    local function submit(index)
        if busy or mask or active~=screen then return end
        local at=now()
        refresh(at)
        local req={action="juling",op=index and "root" or "array",level=view.level,index=index}
        if index then
            req.rank=J.rank(view,index)
            if req.rank==#C.levels then message("灵根已满级");return end
            if req.rank>=view.level then message("灵根已达上限，请先升级聚灵阵");return end
            local missing=C.ranks[req.rank].cost-view.qi
            if missing>0 then return source(view,nil,C.ranks[req.rank].cost) end
        elseif not J.ready(state(),at) then
            if view.level==#C.levels then message("聚灵阵已满级");return end
            for i,cost in ipairs(C.levels[view.level].cost) do
                if J.material(view,i)<cost then return source(view,i+1,cost) end
            end
            return
        end
        busy=true
        local ok,result=Battle.change(req)
        busy=false
        if not ok then message("升级未保存，请重试");return end
        refresh(now())
        if result.duplicate then message("进度已更新");return end
        if index then
            local r=C.roots[index]
            message(r.element.."灵根提升  "..r.name.."+"..pct(r.step))
        else message("聚灵阵提升至 "..view.level.." 级") end
    end
    for i,pos in ipairs(points) do
        local x,y=pos[1],pos[2]
        art(p,"df_ys_"..(31+i),x,y-69,110,31)
        art(p,"df_ys_31",x,y+79,210,60)
        nodes[i]={rank=label(p,"",x,y-69,106,19,"#FFF8DD"),
            effect=label(p,"",x,y+65,207,19),cost=label(p,"",x,y+92,205,19)}
        local b=button(p,"root_"..i,x,y,104,104,function()submit(i)end)
        local function release() press(nil) end
        b:SetStyle{onPointerDown=function()press(i)end,onPointerLeave=release,onPointerCancel=release,onPointerUp=release}
    end
    art(lower,"df_ys_22",360,1054,662,254)
    art(lower,"df_ys_16",360,953,282,40)
    local level=label(lower,"",360,953,260,27)
    local ceiling=label(lower,"",360,993,540,22)
    local production=label(lower,"",193,1031,308,21)
    local capacity=label(lower,"",515,1031,338,20)
    local bar=put(lower,UI.Panel{},360,1078,642,50)
    for i,name in ipairs({"木材","灵草","玄铁"}) do
        local x=106+(i-1)*215
        art(bar,"icon_"..(105+i),x-82,25,39,39)
        materials[i]=label(bar,"",x+21,25,164,19)
        button(bar,"material_"..i,x,25,204,50,function()
            local row=C.levels[view.level]
            source(view,i+1,row.cost and row.cost[i])
        end)
    end
    local up=button(lower,"upgrade",360,1138,183,72,function()submit()end)
    require("hero_scroll_skin").art(up,"hz_btn_02",91.5,36,183,72)
    put(up,D.label("升级",44,"#905521"),91.5,35,143,56)
    local dot=art(lower,"common_redpoint",438,1108,36,36)
    local full=label(lower,"已满级",360,1124,305,28,gold)
    if opt.bindPressFeedback then opt.bindPressFeedback(up) end
    local dotTime=0
    function dot:Update(dt)
        dotTime=(dotTime+dt)%3
        self:SetStyle{translateY=-6*math.sin(dotTime*math.pi*2/3)}
    end
    refresh=function(at)
        local last=view
        view,stamp=J.view(state(),at),at
        local lv,qi=view.level,view.qi
        local row=C.levels[lv]
        local max=lv==#C.levels
        if last and qi>last.qi then
            show(gain,"+"..(qi-last.qi))
            gainTime=0
            gain:SetStyle{opacity=1}
        end
        show(center,"灵气 "..qi)
        for i,spec in ipairs(C.roots) do
            local n=nodes[i]
            local rank=J.rank(view,i)
            local data=C.ranks[rank]
            show(n.rank,data.title)
            show(n.effect,spec.name.."+"..pct(rank*spec.step))
            local large=data.cost>=1000000
            local price=(large and "需灵气 " or "所需灵气 ")..data.cost
            show(n.cost,data.cost==0 and "已满级" or price,qi<data.cost and red or white,large and 16 or 18)
        end
        show(level,lv.."级聚灵阵")
        show(ceiling,"灵根等级上限  "..C.ranks[lv].title)
        show(production,"每"..C.tick.."秒产生"..row.rate.."点灵气",nil,row.rate>=1000 and 18 or 21)
        local large=row.cap>=1000000
        show(capacity,(large and "储存 " or "储存上限 ")..qi.."/"..row.cap,qi>=row.cap and red or white,
            large and 16 or row.cap>=10000 and 18 or 20)
        bar:SetVisible(not max)
        up:SetVisible(not max)
        full:SetVisible(max)
        dot:SetVisible(J.ready(state(),at))
        if not max then
            for i,n in ipairs(materials) do
                local have,cost=J.material(view,i),row.cost[i]
                local value=amount(have)
                if have>=1000000 and cost>=1000000 then value=value:gsub("万$","") end
                local s=value.."/"..amount(cost)
                show(n,s,have<cost and red or white,utf8.len(s)>11 and 14 or utf8.len(s)>9 and 16 or 19)
            end
        end
    end
    local function help()
        if mask then return end
        local function dismiss()
            if mask then mask:Destroy();mask=nil end
        end
        local host
        mask,host=fullScreen.pageMask(screen,"juling_info",{5,12,29,191},dismiss)
        local roots={"灵根每阶加成"}
        for _,v in ipairs(C.roots) do
            roots[#roots+1]=v.element.."灵根   "..v.name.." +"..pct(v.step)
        end
        require("hero_help_ui").show(opt,626,function(h)
            local panel=D.card(host,360,636,626,h,opt,"juling_help_card")
            require("hero_realm_skin").heading(panel,"聚灵阵说明","juling_close",dismiss,opt.bindPressFeedback)
            return panel
        end,{
            {"聚气与升阶","消耗灵气提升灵根，等阶受阵法等级限制。","每"..C.tick.."秒聚气，离线有效，储满暂停。",
                "升阵所需的木材、灵草、玄铁由灵田产出。","点右下角的灵田可分配仆役、升级设施。点材料可查数量。"},
            roots
        },{floating=true})
    end
    art(page,"phb_btn_01",57,75,48,48)
    button(page,"help",57,75,84,84,help)

    local function navigate(parent,isFarm)
        fullScreen.back(parent,opt,isFarm and "farm_back" or "juling_back",function()
            if active~=screen or mask or (farm and farm.blocked()) then return end
            active=nil
            screen:Destroy()
            closed()
        end,1230,65,102,97)
        for i,name in ipairs({"聚灵阵","灵田"}) do
            local x=470+(i-1)*158
            local selected=(i==2)==isFarm
            require("hero_scroll_skin").tab(parent,x,1230,name,selected)
            if not selected then
                button(parent,i==2 and "tab_farm" or "tab_array",x,1230,150,76,function()
                    if active~=screen or mask or (farm and farm.blocked()) then return end
                    selectTab(i)
                end)
            end
        end
    end
    selectTab=function(i)
        if not farm then
            farm=require("hero_farm_ui")(content,opt,state,now,art,label,show,screen,source)
            farm.layout(extra)
            navigate(farm.footer,true)
        end
        page:SetVisible(i==1)
        screen:SetStyle{backgroundImage=i==1 and M.bg or farm.bg}
        farm.node:SetVisible(i==2)
        if i==1 then refresh(now()) else farm.refresh(now()) end
    end
    navigate(lower,false)
    function p:Update(dt)
        local at=now()
        if stamp~=at then refresh(at) end
        if gainTime then
            gainTime=gainTime+dt
            gain:SetStyle{opacity=math.min(1,math.max(0,2-gainTime))}
            if gainTime>=2 then gainTime=nil end
        end
        if tipTime then
            tipTime=tipTime+dt
            tip:SetStyle{translateY=-12*tipTime,opacity=math.min(1,math.max(0,3-tipTime)*3)}
            if tipTime>=3 then tipTime=nil end
        end
    end
    if openFarm then selectTab(2) else refresh(now()) end
end
return M
