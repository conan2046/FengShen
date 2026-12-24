-- 普通与 S1 挑战共用。只消费已入账的展示行，不改奖励、随机流和存档。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local mount=require("hero_realm_skin").ornament
local put,rect=D.put,D.rect
local gold,copper={255,212,121,255},{182,130,67,255}

-- 以确认稿的三行为基准，增减行数只移动下沿和关闭提示。
local function decoration(root,extra)
    mount(root,360,635+extra/2,720,882+extra,function(_,_,c)
        local function shade(y,h,u,v)
            nvgBeginPath(c);nvgRect(c,0,y,720,h)
            nvgFillPaint(c,nvgLinearGradient(c,0,y,0,y+h,nvgRGBA(10,30,49,u),nvgRGBA(10,30,49,v)));nvgFill(c)
        end
        shade(0,153,0,238)
        shade(685+extra,194,238,0)
    end)
    rect(root,360,613+extra/2,720,532+extra,{10,30,49,253},nil,0)
    mount(root,360,285,720,240,function(_,_,c)
        local function halo(x,y,w,h,r,g,b,a)
            nvgSave(c);nvgTranslate(c,x,y);nvgScale(c,w/h,1)
            nvgBeginPath(c);nvgCircle(c,0,0,h)
            nvgFillPaint(c,nvgRadialGradient(c,0,0,0,h,nvgRGBA(r,g,b,a),nvgRGBA(r,g,b,0)))
            nvgFill(c);nvgRestore(c)
        end
        halo(360,166,328,73,253,143,30,95)
        halo(360,157,214,87,255,180,53,50)
        for _,p in ipairs({{1220,262,1.7},{1264,269,2.4},{1245,282,2.2},{1315,287,1.2},{1284,294,1.45},{1271,306,1.2},{1245,319,2.1},{1233,328,1.4},{1245,339,1.25},{812,332,1.7},{768,339,2.1},{787,352,1.4},{749,363,1.7},{850,368,1.3},{850,384,1.5},{866,391,1.2},{787,390,1.6},{880,402,1.4},{889,402,1.1}})do
            local x,y,r=360+(p[1]-1029)*.82,180+(p[2]-414)*.54,p[3]
            halo(x,y,r*3.6,r*3.6,255,161,31,64)
            nvgBeginPath(c);nvgCircle(c,x,y,r)
            nvgFillColor(c,nvgRGBA(255,235,152,math.min(255,math.floor(120*r))))
            nvgFill(c)
        end
    end)
    mount(root,360,613+extra/2,720,664+extra,function(path,box,c)
        local function cloud(x,y,s)
            nvgSave(c);nvgTranslate(c,x,y);nvgScale(c,s,s)
            nvgBeginPath(c);nvgMoveTo(c,0,3)
            nvgBezierTo(c,18,1,38,5,49,-5)
            nvgBezierTo(c,56,-11,63,-11,68,-8)
            nvgBezierTo(c,74,-28,106,-31,110,-10)
            nvgBezierTo(c,131,-15,133,7,153,5)
            nvgBezierTo(c,111,13,103,0,93,3)
            nvgBezierTo(c,87,3,85,-3,90,-6)
            nvgBezierTo(c,96,-10,102,-4,98,-2)
            nvgBezierTo(c,106,-2,100,-14,90,-11)
            nvgBezierTo(c,78,-9,79,5,89,7)
            nvgBezierTo(c,100,10,102,9,106,12)
            nvgBezierTo(c,77,9,64,19,22,15)
            nvgBezierTo(c,53,14,57,9,57,7)
            nvgBezierTo(c,44,8,23,5,0,3)
            nvgClosePath(c);nvgFillPaint(c,nvgLinearGradient(c,0,-22,0,17,nvgRGBA(255,241,180,255),nvgRGBA(216,148,69,255)));nvgFill(c)
            nvgRestore(c)
        end
        for i=1,2 do
            nvgSave(c);if i==2 then nvgTranslate(c,720,0);nvgScale(c,-1,1) end
            cloud(34,66,1.1)
            path({0,66,52,65,61,67},0xf3c476)
            path({192,71,213,65,206,71,213,77},0xfbd993)
            nvgTranslate(c,0,extra)
            path({0,598,312,597,337,598,312,599},0xca924b)
            path({324,598,339,594,346,598,339,602},0xeab262)
            path({45,608,282,604,312,605},0xb2874c)
            nvgRestore(c)
        end
        nvgTranslate(c,0,extra)
        path({347,598,360,588,373,598,360,608},nil,0xe3a54f,1.7)
        path({353,598,360,593,367,598,360,603},0xffda87)
    end)
    for i=1,2 do
        put(root,UI.Label{text="战斗胜利",fontSize=65,fontWeight="bold",lineHeight=1.14,textAlign="center",verticalAlign="middle",
        fontColor=i==1 and {163,81,19,255} or {255,233,161,255},textStroke={width=i==1 and 4.5 or 3.4,color=i==1 and "#251d24" or "#6F3515"}},
        360,i==1 and 347 or 344,376,108)
    end
    local function banner(s,x,y,w,n)
        for _,i in ipairs({-1,1}) do
            rect(root,x+i*(w/2+55),y,92,1,copper)
            mount(root,x+i*(w/2+9),y,14,14,function(path) path({0,7,7,1,14,7,7,13},0xffd479)end)
        end
        D.word(root,s,x,y,w,n*1.55,n*1.26,gold,"#211725")
    end
    banner("获得奖励",360,424,154,27)
end

local function cell(grid,i,row,inspect,itemIcon)
    local x,y=62+124*((i-1)%5),59.5+119*((i-1)//5)
    local slot=put(grid,UI.Panel{id="hero_reward_item_"..i,onClick=function(anchor)
        inspect(row,anchor)
    end},x,y,108,108)
    local size=row.spirit and 107 or 81
    if not row.spirit then rect(slot,54,54,98,98,row.base,row.border,12) end
    put(slot,itemIcon(row,size*1.5,row.spirit and 107 or 98),54,54,size,size)
    if row.amount~="" then
        D.word(slot,row.amount,56,90,88,34,25,D.white,"#27150B","right")
    end
end

return function(parent,rows,advance,inspect,itemIcon,setupScroll)
    D.prepare()
    local w,h=UI.GetWidth()/1.5,UI.GetHeight()/1.5
    local cover=put(parent,UI.Panel{id="hero_reward_sheet",zIndex=620,onClick=advance,
        backgroundColor={5,10,19,190}},w/2,h/2,w,h)
    local root=put(cover,UI.Panel{pointerEvents="box-none"},w/2,h/2,720,1280)
    local lines=math.max(1,math.ceil(#rows/5))
    local height=math.min(4,lines)*119
    local extra=height-357
    decoration(root,extra)
    local grid=UI.Panel{id="rift_victory_rewards",width=930,height=lines*119*1.5,flexShrink=0,pointerEvents="box-none"}
    if lines>4 then
        local scroll=put(root,UI.ScrollView{id="rift_victory_scroll",scrollY=true,scrollX=false,
            showScrollbar=false},360,467.5+height/2,620,height)
        setupScroll(scroll)
        scroll:AddChild(grid)
    else
        put(root,grid,360,467.5+height/2,620,height)
    end
    for i,row in ipairs(rows) do cell(grid,i,row,inspect,itemIcon) end
    if #rows==0 then D.word(grid,"本次未掉落物品",310,59,460,50,27,D.white,"#211725") end
    cover.actionHint=D.word(root,"点击空白处关闭",360,941+extra,390,36,29,D.white,"#211725")
    return cover
end
