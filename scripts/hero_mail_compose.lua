-- 个人信息里的发奖后台。编辑的内容只属于当前弹窗，确认前不触发任何投递。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local Skin=require("hero_scroll_skin")
local Online=require("hero_mail_online")
local P=require("hero_mail_payload")
local View=require("hero_reward_view")
local put,word,rect=D.put,D.word,D.rect
local ink,sub,warn="#224662","#527492","#AC4728"
local pale,edge="#FFFEFB","#9DC4DC"
local options={103,100,102,101,105}
local M={}
local function noop() end
local function mask(parent,id,alpha,click)
    local n=UI.Panel{id=id,position="absolute",left=0,top=0,width=1080,height=1920,
        backgroundColor={8,27,45,alpha},zIndex=20,onClick=click or noop}
    parent:AddChild(n)
    return n
end
local function text(p,s,x,y,w,size,col,align)
    return word(p,s,x,y,w,40,size or 26,col or ink,nil,align or "left")
end
local function hot(p,id,x,y,w,h,click)
    return put(p,UI.Panel{id=id,onClick=click},x,y,w,h)
end
local function input(p,id,x,y,w,h,value,hint,max,change)
    local f=UI.TextField{id=id,value=value,placeholder=hint,maxLength=max,fontSize=26,fontFamily="sans",
        paddingLeft=22,paddingRight=20,backgroundColor={255,254,251,255},textColor={34,70,98,255},
        borderRadius=17,borderColor={157,196,220,255},borderWidth=3,focusedBorderWidth=3,
        focusedBorderColor={66,140,195,255},onChange=change}
    return put(p,f,x,y,w,h)
end
local function reset(f,s)
    f:ClearSelection()
    f:SetState{cursorPos=utf8.len(s)}
    f:SetValue(s)
end
local function cross(p,id,x,y,click)
    local b=hot(p,id,x,y,56,58,click)
    text(b,"×",28,28,50,34,sub,"center")
    return b
end
local function closeSub(c)
    UI.ClearFocus()
    if c.sub then c.sub:Destroy();c.sub=nil end
end
local function close(c)
    if not c.live then return end
    closeSub(c)
    c.live=false
    c.root:Destroy()
    c.owner.mailEditor=nil
end
local function action(c,p,id,name,x,y,secondary,fn)
    local b=put(p,Skin.action(id,name,190,72,secondary,fn,29),x,y,190,72)
    c.opt.bindPressFeedback(b)
end
local function prize(p,id,x,y)
    D.prize(p,{itemId=id,count=""},x,y,60)
end
local rebuild
local function picker(c,index)
    closeSub(c)
    local function dismiss()
        closeSub(c)
        if not c.rows[index].itemId then table.remove(c.rows,index);rebuild(c) end
    end
    c.sub=mask(c.root,"ops_picker",82,dismiss)
    local box=put(c.sub,UI.Panel{onClick=noop,backgroundColor="#F7FCFF",borderRadius=17,
        borderColor="#78AACD",borderWidth=4},360,514,550,490)
    local choices=put(box,UI.Panel{},275,283,518,380)
    local function filter(_,q)
        choices:ClearChildren()
        local n=0
        for _,id in ipairs(options) do
            local name=View.describe(id).name
            if q=="" or name:find(q,1,true) or tostring(id):find(q,1,true) then
                local used
                for i,r in ipairs(c.rows) do if r.itemId==id then used=i end end
                local b=hot(choices,"ops_item_"..id,259,38+76*n,518,76,function()
                    if used and used~=index then c.opt.notify("已添加该奖励");return end
                    c.rows[index].itemId=id
                    closeSub(c);rebuild(c)
                end)
                if used==index then rect(b,259,38,516,74,"#DCF1FD") end
                prize(b,id,44,38)
                text(b,name,194,38,205,25,ink)
                text(b,"ID "..id,375,38,106,22,sub,"right")
                if used then text(b,used==index and "已选" or "已添加",473,38,86,22,"#1B7562","center") end
                if n>0 then rect(b,259,0,514,1,"#C3D9E5") end
                n=n+1
            end
        end
        if n==0 then text(choices,"未找到道具，请更换关键词",259,38,485,23,sub,"center") end
        local h=107+math.max(1,n)*76
        local _,dy=c.scroll:GetScroll()
        local bottom=math.max(624,709+(index-1)*90-dy/1.5)
        box:SetStyle{top=(bottom-h)*1.5,height=h*1.5}
    end
    local f=input(box,"ops_filter",275,49,516,64,"","输入道具名或编号筛选",24,filter)
    f:SetStyle{paddingRight=81}
    cross(box,"ops_filter_clear",501,49,function() reset(f,"") end)
    filter(f,"")
end
local function reward(c,p,r,i,y)
    local b=hot(p,"ops_pick_"..i,147,y,290,78,function() picker(c,i) end)
    rect(b,145,39,288,77,pale,edge,16)
    if r.itemId then
        prize(b,r.itemId,45,39)
        text(b,View.describe(r.itemId).name,160,39,153,25)
    else text(b,"选择奖励",135,39,210,24,sub) end
    require("hero_realm_skin").ornament(b,261,40,21,13,function(path)
        path({0,0,21,0,10,12},0x487a9b)
    end)
    local f=input(p,"ops_count_"..i,401,y,101,62,r.amount,"",5,function(_,v) r.amount=v end)
    c.centerInput(f)
    for _,d in ipairs({-1,1}) do
        local step=hot(p,(d<0 and "ops_minus_" or "ops_plus_")..i,401+d*73,y,50,62,function()
            reset(f,tostring(math.max(1,math.min(99999,(tonumber(r.amount) or 0)//1+d))))
        end)
        rect(step,25,31,49,62,"#E3F3FF",edge,8)
        text(step,d==1 and "+" or "−",25,31,46,31,ink,"center")
    end
    local del=hot(p,"ops_remove_"..i,524,y,52,67,function()
        table.remove(c.rows,i);rebuild(c)
    end)
    text(del,"移除",26,33,49,23,warn,"center")
end
local function review(c)
    UI.ClearFocus()
    local draft={to=c.to:GetValue(),title=c.title:GetValue(),body=c.body:GetValue():gsub("\r\n?","\n"),grants={}}
    local mode=P.audience(draft.to)
    if mode=="invalid" then c.opt.notify("请核对收件人 ID","warning");return end
    if not P.textOK(draft.title,draft.body) then c.opt.notify("请填写标题和正文，标题不能换行","warning");return end
    for _,r in ipairs(c.rows) do
        if not r.itemId or not r.amount:match("^[1-9]%d*$") or #r.amount>5 then
            c.opt.notify("请选择奖励并填写正整数数量","warning");return
        end
        draft.grants[#draft.grants+1]={itemId=r.itemId,count=tonumber(r.amount)}
    end
    if #draft.grants==0 then c.opt.notify("请添加奖励","warning");return end
    local all=mode=="all"
    local function back() if not c.busy then closeSub(c) end end
    local layer=mask(c.root,"ops_confirmation",158)
    c.sub=layer
    local p=Skin.floatingCard(layer,360,640,630,818,"ops_review","发送确认","ops_review_close",back,c.opt.bindPressFeedback)
    local tone=all and warn or "#1A725D"
    rect(p,315,134,550,132,all and "#FFF0DB" or "#DFF3EE",all and "#EFC287" or "#A6D8C8",16)
    text(p,all and "全服发送 · 发送时已建号的全部玩家" or "指定玩家　ID "..draft.to,315,100,506,28,tone)
    text(p,all and "离线玩家在有效期内登录可补收。" or "仅投递至该账号，同一批次只能领取一次。",315,140,506,23,tone)
    if all then text(p,"发送后新建的账号不补发。",315,173,506,23,tone) end
    rect(p,315,220,546,1.5,"#BDD4E2")
    local sc=put(p,UI.ScrollView{id="ops_preview_copy",scrollY=true,showScrollbar=false},315,338,544,203)
    c.opt.setupScroll(sc)
    for i,s in ipairs({draft.title,draft.body}) do
        sc:AddChild(UI.Label{text=s,width=800,fontSize=i==1 and 30 or 25,fontWeight=i==1 and "bold" or "normal",
            fontColor=ink,fontFamily="sans",lineHeight=1.5,flexShrink=0,whiteSpace="normal",pointerEvents="none"})
    end
    text(p,"每人可领",165,465,242,22,sub)
    text(p,"有效期 30 天",463,465,242,22,sub,"right")
    rect(p,315,541,544,104,"#CBE6F6")
    for i,g in ipairs(draft.grants) do D.prize(p,g,101+(i-1)*104,541,80,"ops_gift_"..i) end
    local reason
    local item=draft.grants[1]
    if all then reason="测试期间禁止全服发送，请返回填写本人 ID。"
    elseif draft.to~=Online.recipient() then reason="测试期间仅允许发送给本人。"
    elseif #draft.grants~=1 or item.itemId~=P.item or item.count~=P.count then reason="测试期间只能发送 1 枚封神石。" end
    local status=text(p,"",315,632,546,22,warn,"center")
    action(c,p,"ops_back","返回修改",180,714,true,back)
    local blocked
    local send=hot(p,"ops_confirm",450,714,190,72,function()
        if c.busy or reason or Online.blocked() then return end
        c.busy=true
        Online.send(draft,function(ok,msg)
            c.busy=false
            if not c.live or c.sub~=layer then return end
            if ok then close(c) end
            c.opt.notify(msg,ok and "success" or "warning")
        end)
    end)
    local last
    local function update()
        local why=reason or (c.busy and "正在发送，请稍候") or Online.blocked()
        if why==last and blocked~=nil then return end
        last=why
        status:SetText(why or "测试期间仅限本人收取 1 枚封神石。")
        blocked=why~=nil
        send:ClearChildren()
        Skin.actionFace(send,95,36,190,72,false,blocked)
        Skin.actionLabel(send,all and "全服已锁定" or c.busy and "发送中" or "确认发送",95,36,182,54,28,false,blocked)
    end
    update()
    function p:Update() update() end
end

rebuild=function(c)
    UI.ClearFocus()
    local host=c.attachments
    host:ClearChildren()
    local n=#c.rows
    local y=43
    for i,r in ipairs(c.rows) do reward(c,host,r,i,y);y=y+90 end
    local more=n<#options
    if more then
        local add=hot(host,"ops_add",275,y-1,548,60,function()
            local i=#c.rows+1
            c.rows[i]={amount="1"}
            rebuild(c)
            picker(c,i)
        end)
        rect(add,274,30,546,59,"#EAF6FF",edge,14)
        text(add,"+  添加奖励",274,30,490,24,"#34668C","center")
    end
    c.content:SetStyle{height=math.max(800,552+90*n+(more and 86 or 0))*1.5}
    c.total:SetText(n.." 种奖励　每人各领一次")
end

function M.open(owner,centerInput)
    if owner.mailEditor or not Online.admin() then return end
    local c={owner=owner,opt=owner.opt,centerInput=centerInput,live=true,rows={{itemId=P.item,amount="1"}}}
    owner.mailEditor=c
    c.root=mask(owner.root,"ops_editor",114)
    local function exit() if not c.busy then close(c) end end
    local p=Skin.floatingCard(c.root,360,642,630,1078,"ops_panel","发奖后台","ops_close",exit,c.opt.bindPressFeedback)
    local sc=put(p,UI.ScrollView{id="ops_form",scrollY=true,showScrollbar=false,scrollbarInteractive=false},315,467,556,806)
    c.opt.setupScroll(sc)
    c.scroll=sc
    local form=UI.Panel{width=834,height=1200,flexShrink=0}
    sc:AddChild(form)
    c.content=form
    text(form,"收件人 ID",144,22,274,28)
    local badge=rect(form,467,22,165,40,"#DFF3EE",nil,12)
    local scope=text(form,"",467,22,165,22,ink,"center")
    local hint=text(form,"",277,132,544,21,sub)
    local clear=cross(form,"ops_clear",515,79,function() reset(c.to,"") end)
    local function audience(_,v)
        local mode=P.audience(v)
        local all=mode=="all"
        scope:SetText(all and "全服已有玩家" or mode=="one" and "指定玩家" or "请核对 ID")
        scope:SetStyle{fontColor=mode=="one" and "#176C5C" or warn}
        badge:SetStyle{backgroundColor=mode=="one" and "#DFF3EE" or "#FFEBD5"}
        hint:SetText(all and "离线玩家可补收，发送后新建的账号不补发。" or mode=="one" and
            "填写一个玩家 ID，留空则发给全服已有玩家。" or "ID 只能填写正整数，不会按全服处理。")
        hint:SetStyle{fontColor=mode=="one" and sub or warn}
        clear:SetVisible(not all)
    end
    c.to=input(form,"ops_to",278,79,544,63,Online.recipient(),"留空发给全服已有玩家",nil,audience)
    c.to:SetStyle{paddingRight=90}
    clear:SetStyle{zIndex=2}
    audience(nil,c.to:GetValue())
    local function letterField(id,name,y,h,max,s)
        text(form,name,155,y,296,28)
        local counter=text(form,"",441,y,217,21,sub,"right")
        local function count(_,v) counter:SetText((utf8.len(v) or 0).." / "..max) end
        count(nil,s)
        return input(form,id,278,y+28+h/2,544,h,s,"输入"..name,max,count)
    end
    c.title=letterField("ops_title","邮件标题",178,63,P.titleLimit,"在线发奖测试")
    c.body=require("ui_multiline_field")(letterField("ops_body","邮件正文",301,149,P.bodyLimit,
        "道友安好：\n　　这是一封在线发奖测试邮件。随信附上封神石一枚，请查收。"))
    text(form,"奖励附件",157,520,300,28)
    text(form,"选择道具及每人数量",413,520,268,21,sub,"right")
    c.attachments=put(form,UI.Panel{pointerEvents="box-none"},278,776,550,460)
    rect(p,315,887,550,1.5,"#B7CEDD")
    text(p,"有效期 30 天",152,919,214,22,sub)
    c.total=text(p,"",443,919,285,22,sub,"right")
    action(c,p,"ops_cancel","取消",180,992,true,exit)
    action(c,p,"ops_preview","预览发送",450,992,false,function() if not c.sub then review(c) end end)
    rebuild(c)
end
function M.close(owner)
    if owner.mailEditor then close(owner.mailEditor) end
end
return M
