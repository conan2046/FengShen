-- 洞府普通邮箱。行只保留信件编号，详情与领取均重新查找，不使用列表索引结算。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local GD=require("gamedata")
local Mail=require("hero_mail")
local D=require("hero_dialog")
local Skin=require("hero_scroll_skin")
local Access=require("hero_item_access_ui")
local Award=require("hero_reward_ui")
local Gray=require("ui_grayscale")
local grayChest=Gray.atlas("hero_rewards",{{"item_1"}})
local put,word=D.put,D.word
local M={}
---@type table|nil
local current
local function state() return GD.main.heroResources end
local function date(m) return os.date("!%Y/%m/%d",m.sentAt+28800) end
local function shortened(s,w,size)
    local face=Theme.FontFace("sans","normal")
    local function fits(text) return UI.MeasureTextWidth(text,Theme.FontSize(size),face)<=w*1.5-4 end
    if fits(s) then return s end
    local prefix=""
    for _,code in utf8.codes(s) do
        local nextText=prefix..utf8.char(code)
        if not fits(nextText.."…") then break end
        prefix=nextText
    end
    return prefix.."…"
end

local function seal(cell,read)
    require("hero_realm_skin").ornament(cell,501,56,88,110,function(path,box)
        path({21,0,81,0,87,5,87,105,81,110,21,110,0,55},
            read and 0xdceaf0 or 0xf8ebd4,read and 0xc3dbe4 or 0xe4d2ae,1)
        path({86,5,86,105,31,55},read and 0xc9dde8 or 0xf2deb8,read and 0xb5cfdd or 0xdbc6a2,1)
        if not read then
            box(18,42,26,26,13,0xea6040,0xbc4433,3)
            path({31,48,38,55,31,62,24,55},0xffcb77)
        end
    end)
end

local function bind(cell,row)
    if cell.row==row then return end
    cell.row=row
    cell:ClearChildren()
    local read,m=row.read,row.mail
    cell:SetStyle{backgroundColor=read and "#E9F2F6" or "#FFFEF9",
        borderWidth=2,borderColor=read and "#ADC8D7" or "#B7D0DC",borderRadius=14}
    local x=read and 79 or 20
    local w=(row.attached and 393 or 451)-x
    if read then word(cell,"已读",48,32,56,34,24,"#B7633C",nil,"left") end
    word(cell,shortened(m.title,w,26),x+w/2,32,w,41,26,read and "#536D7B" or "#224662",nil,"left")
    D.rect(cell,234,57,430,1.5,read and "#CDDDE4" or "#E3DCCB")
    word(cell,date(m),116,83,192,34,22,"#466C88",nil,"left")
    word(cell,"剩余"..row.days.."天",353,83,184,34,22,row.days<=2 and "#BE5439" or "#466C88",nil,"right")
    if row.attached then
        local chest=put(cell,require("hero_icon")("rewards",1,84),428,31,56,56)
        if row.claimed then
            Gray.bind(chest,grayChest,"item_1")
            chest:SetStyle{opacity=.66}
        end
    end
    seal(cell,read)
end

local function curtain(c,id,layer,alpha)
    local v=UI.Panel{id=id,position="absolute",left=0,top=0,width=c.opt.sw,height=c.opt.sh,
        backgroundColor={9,22,38,alpha},zIndex=layer,onClick=function()end}
    c.opt.root:AddChild(v)
    return v
end
local function closeDetail(c)
    if not c.detail then return end
    Access.closeDetail(c.opt.root)
    c.detail:Destroy()
    c.detail,c.id=nil,nil
end
function M.close()
    local c=current
    if not c then return end
    current=nil
    closeDetail(c)
    c.veil:Destroy()
    c.onClose()
end

local function refresh(c,rows)
    rows=rows or Mail.list(state())
    local list=c.list
    local _,offset=list.scrollView_:GetScroll()
    list:SetData(rows)
    list.scrollView_:SetScroll(0,math.min(offset,math.max(0,#rows*178.5-list.props.height)))
    c.empty:SetVisible(#rows==0)
    c.amount:SetText("当前邮件  "..#rows.."/"..Mail.capacity)
    c.refreshDot()
end

local function submit(c,op,id)
    if current~=c or c.busy or Award.isOpen(c.opt.root) then return false end
    local live=state()
    local last=live and live.sequence and math.tointeger(live.sequence.mail or 0)
    if not last then
        c.opt.notify("邮件状态暂不可用","warning")
        return false
    end
    c.busy=true
    local ok,receipt=GD.ChangeHeroResources("mail",last+1,op,id)
    c.busy=false
    if not ok then
        c.opt.notify(tostring(receipt):gsub("^.-:%d+: ",""),"warning")
        return false
    end
    refresh(c)
    if receipt.duplicate then
        c.opt.notify(op=="claimAll" and "暂无可领取的邮件" or op=="deleteRead" and "暂无可删除的已读邮件" or "邮件状态已更新")
        return false
    end
    if receipt.remote and #receipt.remote>0 then require("hero_mail_online").saved(receipt.remote) end
    if #receipt.grants>0 then
        c.opt.refreshAuto()
        Award.enqueue(c.opt.root,true,receipt)
    end
    return true
end

local function apply(c,op,id,after)
    if current~=c or c.busy or Award.isOpen(c.opt.root) then return false end
    local ids=Mail.permitIds(state(),op,id)
    if #ids==0 then
        local ok=submit(c,op,id)
        if ok and after then after() end
        return ok
    end
    local detail=c.detail
    c.busy=true
    require("hero_mail_online").claim(ids,function(allowed,reason)
        c.busy=false
        if current~=c or c.detail~=detail then return end
        if not allowed then
            refresh(c)
            c.opt.notify(reason,"warning")
            return
        end
        if submit(c,op,id) and after then after() end
    end)
    return false
end

local function attachments(c,p,r,y)
    Skin.art(p,"js_bg_02",312,y,562,116)
    local sc=put(p,UI.ScrollView{id="mail_attachments",scrollX=true,scrollY=false,
        showScrollbar=false,scrollbarInteractive=false},312,y,536,96)
    c.opt.setupScroll(sc)
    local line=UI.Panel{width=math.max(536,#r.mail.grants*94)*1.5,height=144,flexShrink=0}
    sc:AddChild(line)
    for i,g in ipairs(r.mail.grants) do
        local slot=D.prize(line,Mail.iconGrant(g),48+(i-1)*94,48,78,"mail_item_"..i,function(anchor)
            Access.detail(c.opt.root,g.itemId,anchor)
        end)
        if r.claimed then
            D.rect(slot,39,39,74,74,{20,37,48,76})
            put(slot,require("ui_atlas_images").checkmark(),39,35,60,50)
        end
    end
end

local function showDetail(c,id)
    closeDetail(c)
    local r=Mail.find(state(),id)
    if not r then return end
    local m=r.mail
    local owner=curtain(c,"mail_detail_modal",440,123)
    c.detail,c.id=owner,id
    local function close() if c.detail==owner then closeDetail(c) end end
    local h=math.min(842,c.height)
    local p=Skin.card(owner,c.opt.sw/3,c.center,624,h,"mail_detail","qc_bg_02")
    Skin.panelClose(p,"mail_detail_close",close,c.opt.bindPressFeedback)
    word(p,shortened(m.title,480,32),286,70,480,51,32,"#224662",nil,"left")
    word(p,date(m),159,118,226,36,23,"#466C88",nil,"left")
    word(p,shortened(m.sender,282,23),437,118,282,36,23,"#466C88",nil,"right")
    D.rect(p,312,147,532,1.5,"#B0CCDA")
    local bodyH=h-(r.attached and 436 or 300)
    local scroll=put(p,UI.ScrollView{id="mail_text",scrollY=true,showScrollbar=false,
        scrollbarInteractive=false},312,176+bodyH/2,528,bodyH)
    c.opt.setupScroll(scroll)
    local exact=Mail.grantText(m.grants or {},true)
    scroll:AddChild(UI.Label{width=786,fontSize=27,fontFamily="sans",lineHeight=1.48,
        fontColor="#294F6B",text=m.body..(exact~="" and ("\n\n"..exact) or ""),
        whiteSpace="normal",flexShrink=0,pointerEvents="none"})
    if r.attached then attachments(c,p,r,h-186) end
    local claim=r.attached and not r.claimed
    local button=D.button(p,claim and "mail_claim" or "mail_delete",claim and "领取" or "删除",
        312,h-68,not claim,function()
            if current~=c or c.detail~=owner then return end
            apply(c,claim and "claim" or "delete",id,function()
                if claim then showDetail(c,id) else close() end
            end)
        end)
    c.opt.bindPressFeedback(button)
end

local function build(c)
    local opt,h=c.opt,c.height
    local panel=Skin.floatingCard(c.veil,opt.sw/3,c.center,624,h,"mail_panel","邮箱","mail_close",M.close,opt.bindPressFeedback)
    c.panel=panel
    c.amount=put(panel,D.label("",25,"#294F6B"),239,59,400,37)
    c.amount:SetStyle{textAlign="left"}
    local listH=h-250
    Skin.art(panel,"js_bg_02",312,83+listH/2,562,listH+8)
    c.list=put(panel,UI.VirtualList{id="mail_list",width=819,height=listH*1.5,itemHeight=168,itemGap=10.5,
        data={},showScrollbar=false,poolBuffer=1,bindItem=bind,
        createItem=function() return UI.Panel{width=819,height=168} end,
        onItemClick=function(r)
            if current~=c or c.detail or not r then return end
            if not r.read and not apply(c,"read",r.id) then return end
            showDetail(c,r.id)
        end},312,83+listH/2,546,listH)
    opt.setupScroll(c.list.scrollView_)
    c.empty=put(panel,D.label("暂无邮件",28,"#466C88",nil,"mail_empty"),312,83+listH/2,490,58)
    for i,action in ipairs({"deleteRead","claimAll"}) do
        local b=D.button(panel,"mail_"..action,i==1 and "删除已读" or "一键领取",
            i==1 and 169 or 455,h-81,i==1,function()
                if not c.detail then apply(c,action) end
            end)
        opt.bindPressFeedback(b)
    end
    refresh(c)
end

function M.open(opt,onClose,refreshDot)
    if current then return end
    ---@type table
    local c={opt=opt,onClose=onClose,refreshDot=refreshDot}
    current=c
    c.veil=curtain(c,"mail_modal",420,155)
    local watch=require("gameui_layout").watchViewport(function(w,h,area)
        local top,bottom=math.max(area.sysTopInset,area.menuBottomInset)/1.5,area.bottomInset/1.5
        local height=math.min(972.0,h/1.5-top-bottom-84)
        ---@type number
        local center=(h/1.5+top-bottom)/2
        if c.center==center and c.height==height and opt.sw==w then return end
        ---@type string|nil
        local id=c.id
        closeDetail(c)
        if c.panel then c.panel:Destroy() end
        opt.sw,opt.sh,c.center,c.height=w,h,center,height
        c.veil:SetStyle{width=w,height=h}
        build(c)
        if id then showDetail(c,id) end
    end,true)
    watch(true)
    local elapsed=0.0
    function c.veil:Update(dt)
        if current~=c or self~=c.veil then return end
        elapsed=elapsed+dt
        watch(elapsed>=1)
        if elapsed<1 then return end
        elapsed=0.0
        local rows,old=Mail.list(state()),c.list:GetData()
        if c.id and not Mail.find(state(),c.id) then closeDetail(c) end
        for i=1,math.max(#rows,#old) do
            local a,b=rows[i],old[i]
            if not a or not b or a.id~=b.id or a.days~=b.days or a.read~=b.read or a.claimed~=b.claimed then
                refresh(c,rows)
                if c.id and a and a.id==c.id and b and a.claimed~=b.claimed then showDetail(c,c.id) end
                break
            end
        end
    end
end
return M
