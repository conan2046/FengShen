-- 神通方案只编辑本地预设。查看、关闭与取消不写资源段。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local skin=require("hero_scroll_skin")
local ink,deep,muted,green="#224467","#224467","#496E90","#0D806E"
local function text(p,s,x,y,w,n,c,align)
    return D.word(p,s,x,y,w,n*1.65,n,c or ink,nil,align)
end
local function split(p,y,w,x) D.rect(p,x,y,w,1,"#A4CDE1") end
local function banner(p,x,y,w,h)
    local host=D.put(p,UI.Panel{pointerEvents="box-none"},x,y,w,h)
    skin.art(host,"jb_bg_01",w/2,h/2,w,h)
    return host
end
local put,rect=D.put,D.rect
local GD=require("gamedata")
local S=require("hero_skill")
local R=require("hero_rune")
local U=require("hero_skill_ui")
local P=U.parts
local Skin=require("hero_realm_skin")
local Page=require("hero_fullscreen")
local Plans=require("hero_skill_plans")
local M={}
local function pane(ctx,title,h,back)
    return P.popup(ctx,title,h*1.5,back,true)
end
local function active(ctx,owner)
    return ctx.modal==owner and ctx.root:FindById("shentong_modal")==owner
end
local function drawSkill(st,p,id,x,y,d,passive,rune)
    local s=S.byId[id]
    if not s then
        if passive then P.passiveIcon(p,x*1.5,y*1.5,d*1.5,nil,not id,false,false)
        else
            rect(p,x,y,d,d,"#CFDFEB","#7395B6",10)
            if id==nil then Page.glyph(p,35,x,y,d*.57)
            else text(p,id==0 and "空" or "失效",x,y,d,24,muted) end
        end
        return
    end
    if passive then P.passiveIcon(p,x*1.5,y*1.5,d*1.5,s,false,false,false)
    else P.tile(p,s.icon,x*1.5,y*1.5,d*1.5,false,false) end
    local spec=R.cfg.runes[rune]
    if spec then
        local cy=(y+d/2-4)*1.5
        require("hero_rune_fx").badge(p,x*1.5,cy,53,math.max(1,(R.info(st,rune))))
        P.icon(p,spec.icon,x*1.5,cy,33)
    end
end
local function name(id)
    return S.byId[id] and S.byId[id].name or (not id and "未解锁" or id==0 and "待装配" or "已失效")
end
local function runeName(id)
    return R.cfg.runes[id] and R.cfg.runes[id].nameCN or (id and id>0 and "已失效" or "未佩戴")
end
local function detail(ctx,st,id,rune,i,back)
    local s=S.byId[id]
    local card=pane(ctx,name(id),560,back)
    drawSkill(st,card,id,303,142,96,not s.slot,rune)
    local desc=s.slot and s.desc or S.passiveText(s,st,i)
    P.paragraph(card,desc,454,390,754,129)
    if s.slot then
        local spec=R.cfg.runes[rune]
        local q,lv=0,0
        if spec then q,lv=R.info(st,rune) end
        text(card,spec and (spec.nameCN..(q>0 and "  "..lv.."级" or "  未获得 · 初始效果")) or "未佩戴符文",303,343,485,24,deep)
        if spec then P.paragraph(card,R.tier(rune,math.max(q,1)).definitionCN,454,650,760,186) end
    end
end
local function commit(ctx,state,op,value)
    local req={action="plan",previous=state.version,op=op,index=state.index,name=value}
    local ok,msg=GD.ChangeHeroResources("skills",state.version+1,req)
    if not ok or msg.duplicate then
        ctx.tip(ok and "神通已变化，请重新打开" or tostring(msg):gsub("^.-:%d+: ",""))
        return
    end
    if op=="restore" or op=="apply" then ctx.refresh() end
    local fresh=U.show(ctx.root,ctx,false)
    M.open(fresh,op~="restore" and state.index or nil)
    ctx.tip(({create="方案已保存",save="方案已覆盖",rename="名称已更新",delete="方案已删除",
        apply="方案已应用",restore="已恢复上次搭配"})[op])
end
local function confirm(ctx,state,op)
    local p=pane(ctx,op=="delete" and "删除方案" or "覆盖保存",370,state.back)
    local owner=ctx.modal
    local label="「"..state.p.skillPlanName.."」"
    text(p,op=="delete" and "确定删除"..label.."？" or "用当前搭配覆盖"..label.."？",303,129,520,27,deep)
    text(p,op=="delete" and "当前装配保持不变" or "原方案将被替换，当前装配保持不变",303,197,515,22,muted)
    D.button(p,"plan_cancel","取消",177,291,true,state.back)
    D.button(p,"plan_ok",op=="delete" and "删除" or "覆盖",429,291,false,function()
        if active(ctx,owner) then commit(ctx,state,op) end
    end)
end
local function edit(ctx,state)
    local existing=state.p
    local p=pane(ctx,existing and "管理方案" or "新建方案",432,state.back)
    local owner=ctx.modal
    local field=put(p,UI.TextField{id="plan_name",value=existing and existing.skillPlanName or "",
        placeholder="请输入方案名称",fontSize=28,maxLength=6},303,140,464,68)
    text(p,"名称限 1 至 6 个字",303,214,490,22,muted)
    local function save()
        if active(ctx,owner) then commit(ctx,state,existing and "rename" or "create",field:GetValue()) end
    end
    field.props.onSubmit=save
    D.button(p,"plan_ok","保存",429,297,false,save)
    D.button(p,"plan_cancel","取消",177,297,true,state.back)
    if existing then
        local n=put(p,UI.Panel{id="plan_delete",onClick=function()confirm(ctx,state,"delete")end},303,379,203,52)
        text(n,"删除本方案",101,26,194,22,"#A43F1A")
    end
end

local function compare(ctx,state)
    local p=pane(ctx,"确认应用",902,state.back)
    local owner=ctx.modal
    local head=banner(p,303,131,532,112)
    text(head,state.using,126,40,230,29,muted)
    text(head,state.p.skillPlanName,407,40,230,29,deep)
    text(head,"当前使用",126,80,210,20,muted)
    text(head,"即将应用",407,80,210,20,green)
    Skin.arrow(p,130)
    local sc=put(p,UI.ScrollView{id="plan_diff",scrollY=true,showScrollbar=false},303,450,606,520)
    ctx.access.setupScroll(sc)
    local body=UI.Panel{width=909,height=math.max(520,#state.rows*103)*1.5,flexShrink=0}
    sc:AddChild(body)
    for index,row in ipairs(state.rows) do
        local y=55+(index-1)*103
        local passive=row.kind=="passive"
        if index>1 then split(body,y-53,520,303) end
        drawSkill(state.st,body,row.before,77,y,62,passive)
        drawSkill(state.st,body,row.after,373,y,62,passive)
        Skin.arrow(body,y)
        for j,skill in ipairs{row.before,row.after}do
            local x=202+(j-1)*290
            text(body,name(skill),x,y-(passive and 0 or 15),166,23,j==2 and green or ink)
            if not passive then
                local caption=j==1 and runeName(row.oldRune) or row.newRune and runeName(row.newRune) or "保持原符文"
                text(body,caption,x,y+18,165,19,muted)
            end
        end
    end
    split(p,712,524,303)
    local hint=text(p,"仅列变化项，应用后可恢复上一次搭配",303,751,524,21,muted)
    D.button(p,"plan_cancel","取消",177,826,true,state.back)
    D.button(p,"plan_confirm","确认应用",429,826,false,function()
        if active(ctx,owner) then state.equip("apply",p,owner,hint) end
    end)
end
local red="#AB422C"
local function recommendIcon(host,row,id,x,y)
    local art=require("hero_art")
    local slot,quality,path
    if row.kind=="mark" then
        quality=require("hero_rift_config").marks[id].quality+2
    elseif row.kind=="power" then
        local spirits=require("hero_spirit")
        local def=spirits.cfg.items[id]
        slot,quality=spirits.slots[def.slot],def.quality
        path=art.icon(slot,def.art)
    else
        local pet=require("hero_companions").items[id]
        quality,path=pet.q,pet.art
    end
    local style=art.frame(slot or "helmet",quality)
    style.pointerEvents="none"
    put(host,UI.Panel(style),x,y,65,65)
    if path then
        put(host,UI.Panel{backgroundImage=path,backgroundFit="contain",pointerEvents="none"},x,y,51,51)
    else put(host,require("hero_marks_art")(id,78),x,y,52,52) end
end
local function candidates(ctx,row,back)
    local h=235+#row.options*89
    local p=pane(ctx,row.title.."推荐",h,back)
    text(p,"当前　"..row.current,303,109,531,23,green)
    text(p,#row.options>1 and "以下任选一件即可" or "对照当前阵位",303,151,531,21,muted)
    for i,v in ipairs(row.options) do
        local y=i*89+139
        if i>1 then split(p,y-44,512,303) end
        recommendIcon(p,row,v.id,93,y)
        text(p,v.name,286,y,275,23,ink,"left")
        text(p,v.match and "已装配" or v.owned and "已拥有" or "缺少",487,y,132,22,v.owned and green or red)
    end
end
local function recommendations(ctx,state)
    local Rec=require("hero_recommend")
    local hint=Rec.lock(state.st)
    if hint then ctx.tip(hint);return end
    local index=Rec.index(state.st,GD.main.pets)
    local views={}
    for i,spec in ipairs(Rec.plans) do views[i]=Rec.compare(index,spec) end
    local list,show
    local function scroll(p,id,y,h,content,offset)
        local sc=put(p,UI.ScrollView{id=id,scrollY=true,showScrollbar=false},303,y,552,h)
        ctx.access.setupScroll(sc)
        local body=UI.Panel{width=828,height=math.max(h,content)*1.5,flexShrink=0}
        sc:AddChild(body)
        if offset and offset>0 then
            local update=sc.Update
            function sc:Update(dt)
                if update then update(self,dt) end
                if self:GetAbsoluteLayout().h>0 then self:SetScroll(0,offset);self.Update=update end
            end
        end
        return body,function()return select(2,sc:GetScroll()) end
    end
    local tab=0
    list=function()
        local p=pane(ctx,"神通推荐",981,ctx.sourcePage=="recommend" and ctx.back or state.back)
        for i,title in ipairs({"常规","蚀梦"}) do
            local x=303+(i-1.5)*259
            skin.tab(p,x,119,title,i-1==tab,false,243,56)
            put(p,UI.Panel{id="recommend_tab_"..i,onClick=function()tab=i-1;list()end},x,119,247,63)
        end
        text(p,"查看金吒搭配，按当前装配和库存对比",303,190,540,23,muted)
        local n=0
        for i,v in ipairs(views) do
            if v.plan.season==tab then
                n=n+1
                local y=277+(n-1)*117
                skin.art(p,"js_bg_02",303,y,554,110)
                drawSkill(state.st,p,v.rows[2].id,84,y-4,67,false,v.rows[2].rune)
                text(p,v.plan.name,265,y-20,261,25,deep,"left")
                text(p,"已装配 "..v.matched.."/"..#v.rows.."　缺 "..v.missing.." 项",265,y+20,261,20,muted,"left")
                D.button(p,"recommend_"..i,"对比",483,y,true,function()show(i,false)end,true)
            end
        end
        text(p,"仅供参考，不改变当前搭配或已存方案",303,931,540,20,muted)
    end
    show=function(i,missing,offset)
        local v=views[i]
        local p=pane(ctx,v.plan.name,981,list)
        local rows={}
        for _,row in ipairs(v.rows) do if not missing or row.missing then rows[#rows+1]=row end end
        for j,title in ipairs({"全部 "..#v.rows,"缺少 "..v.missing}) do
            local x=303+(j-1.5)*259
            skin.tab(p,x,119,title,(j==2)==missing,false,243,56)
            put(p,UI.Panel{id="recommend_filter_"..j,onClick=function()show(i,j==2)end},x,119,247,63)
        end
        text(p,"推荐搭配",163,187,230,23,deep)
        text(p,"当前搭配",439,187,228,23,green)
        local body,getOffset=scroll(p,"recommend_rows",549,664,#rows*105+8,offset)
        if #rows==0 then text(body,"所需搭配已集齐",276,262,497,26,green) end
        for n,row in ipairs(rows) do
            local y=54+(n-1)*105
            if n>1 then split(body,y-52,533,276) end
            if row.options then recommendIcon(body,row,row.id,46,y)
            else drawSkill(state.st,body,row.id,46,y-5,64,row.kind=="passive",row.rune) end
            local label=row.title
            if row.options and #row.options>1 then label=label.." · "..#row.options.." 选 1" end
            text(body,label,189,y-20,189,19,muted,"left")
            text(body,row.name,193,y+18,202,22,ink,"left")
            text(body,row.current,414,y-20,215,21,muted)
            local status=row.status or (row.match and "已装配" or row.missing and "缺少" or "已拥有")
            text(body,status,414,y+18,190,21,row.missing and red or green)
            text(body,"›",535,y,23,30,muted)
            put(body,UI.Panel{id="recommend_row_"..n,onClick=function()
                local saved=getOffset()
                local function back() show(i,missing,saved) end
                if row.options then candidates(ctx,row,back)
                else detail(ctx,state.st,row.id,row.rune,row.slot,back) end
            end},276,y,550,102)
        end
        split(p,889,530,303)
        text(p,"点条目查看详情　·　第四被动保持不变",303,929,555,21,muted)
    end
    list()
end
function M.open(ctx,index,showRecommended)
    local st=require("hero_resource_save").read(GD.main)
    local book=st.skills and st.skills.plans or {list={}}
    local current=Plans.current(st)
    index=index or current or 1
    local saved=book.list[tostring(index)]
    local m=saved or Plans.capture(st)
    local using=current and book.list[tostring(current)].skillPlanName or "当前搭配"
    local state={index=index,p=saved,version=st.sequence.skills or 0,using=using,st=st,
        rows=Plans.diff(st,m),back=function() M.open(ctx,index) end}
    function state.equip(op,p,owner,hint)
        if not active(ctx,owner) then return end
        if ctx.planReady and not ctx.planReady() then
            hint:SetText("交战中，脱战后自动切换。关闭可取消")
            function p:Update()
                if not active(ctx,owner) then self.Update=nil;return end
                if ctx.planReady() then self.Update=nil;commit(ctx,state,op) end
            end
            return
        end
        p.Update=nil
        commit(ctx,state,op)
    end
    if showRecommended and not require("hero_recommend").lock(st) then return recommendations(ctx,state) end
    local p=pane(ctx,"神通方案",982,ctx.sourcePage=="plans" and ctx.back or nil)
    for i=1,Plans.count do
        local x=303+(i-2.5)*142
        local item=book.list[tostring(i)]
        local title=item and item.skillPlanName or "空方案"
        if utf8.len(title)>4 then title=title:sub(1,utf8.offset(title,4)-1).."…" end
        skin.tab(p,x,115,title,i==index,false,135,55)
        if i==current then P.icon(p,45,(x+53)*1.5,132,49) end
        put(p,UI.Panel{id="plan_slot_"..i,onClick=function()M.open(ctx,i)end},x,112,136,76)
    end
    local locked=require("hero_recommend").lock(st)~=nil
    skin.tab(p,516,115,"推荐",false,locked,135,55)
    put(p,UI.Panel{id="plan_recommend",onClick=function()recommendations(ctx,state)end},516,112,136,76)
    local v=banner(p,303,223,564,102)
    text(v,saved and m.skillPlanName or "空方案 "..index,132,39,214,30,deep,"left")
    text(v,not saved and "预览当前搭配" or index==current and "当前使用" or "正在预览",146,79,238,21,
        index==current and green or muted,"left")
    if saved then D.button(v,"plan_edit","改名",463,51,true,function()edit(ctx,state)end,true) end
    local function inspect(id,rune,i,x,y,passive)
        if S.byId[id] then
            put(p,UI.Panel{id="plan_detail_"..id,onClick=function()
                detail(ctx,st,id,rune,i,state.back)
            end},x,y,100,passive and 131 or 164)
        end
    end
    P.band(p,"主动神通",454.5,315*1.5)
    for i=1,5 do
        local x,id=303+(i-3)*106,m.active[tostring(i)]
        local rune=m.chosen[tostring(id)]
        drawSkill(st,p,id,x,392,81,false,rune)
        text(p,name(id),x,468,102,22,ink)
        local caption=not id and S.cfg.active[(i-1)*3+1].level.."级" or id==0 and "" or
            rune and runeName(rune) or R.open(st) and "保持原符文" or "符文未开"
        text(p,caption,x,502,103,19,rune and rune>0 and green or muted)
        inspect(id,rune,i,x,430,false)
    end
    P.band(p,"被动神通",454.5,563*1.5)
    for i=1,4 do
        local x,id=303+(i-2.5)*131,m.passive[tostring(i)]
        drawSkill(st,p,id,x,644,83,true)
        local _,_,need,gate=S.slot(st,i)
        local caption=id and name(id) or (need and "神器"..need.."级" or gate.."级解锁")
        text(p,caption,x,711,117,23,ink)
        inspect(id,nil,i,x,668,true)
    end
    skin.art(p,"jb_bg_01",303,790,530,84)
    local count=0
    for _,row in ipairs(state.rows)do if row.kind=="active" then count=count+1 end end
    local changed="应用将更换 "..count.." 个主动神通和 "..(#state.rows-count).." 个被动神通"
    local line=current and "当前使用   "..using or next(book.list) and "当前搭配已调整" or "尚未保存方案"
    text(p,line,book.last and 234 or 303,773,book.last and 355 or 480,22,green)
    if book.last then
        local revert=put(p,UI.Panel{id="plan_undo",onClick=function()
            local card=pane(ctx,"恢复上次",370,state.back)
            local owner=ctx.modal
            text(card,"恢复应用前的神通和符文？",303,125,530,27,deep)
            local hint=text(card,"应用后手动调整的搭配可能被替换",303,195,516,22,muted)
            D.button(card,"plan_cancel","取消",177,291,true,state.back)
            D.button(card,"plan_ok","恢复",429,291,false,function()state.equip("restore",card,owner,hint)end)
        end},488,770,144,43)
        text(revert,"恢复上次",72,22,142,22,deep)
    end
    text(p,not saved and "存入当前神通和符文，随时切换" or #state.rows==0 and "当前搭配已保存" or changed,303,807,496,20,muted)
    if not saved then
        D.button(p,"plan_create","存入当前",303,900,false,function()edit(ctx,state)end)
    else
        D.button(p,"plan_save","覆盖保存",171,900,true,function()confirm(ctx,state,"save")end)
        if #state.rows>0 then
            D.button(p,"plan_apply","应用方案",435,900,false,function()compare(ctx,state)end)
        else text(p,index==current and "使用中" or "搭配相同",435,900,175,25,green) end
    end
end
return M
