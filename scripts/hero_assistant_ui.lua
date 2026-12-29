-- 离线指引只在解码副本上查询实际门槛，不领取奖励或替玩家操作。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local Assistant=require("hero_assistant")
local B=require("hero_gear_battle")
local M={}
local ink,navy,sub,teal="#24527C","#173D64","#436B81","#23725B"
local fox="atlas:hero_pets:pet_fox"
local function pic(p,src,x,y,w,h)
    return D.put(p,UI.Panel{backgroundImage=src,backgroundFit="contain",pointerEvents="none"},x,y,w,h or w)
end
local function text(p,s,x,y,w,n,color)
    D.word(p,s,x+w/2,y,w,40,n or 23,color or ink,nil,"left")
end
local function tap(p,id,x,y,w,h,fn)
    return D.put(p,UI.Panel{id="assistant_"..id,onClick=fn},x,y,w,h)
end
local function btn(p,id,title,x,y,w,h,blue,fn)
    D.put(p,S.action("assistant_"..id,title,w,h,blue,fn,22),x,y,w,h)
end
local function head(p,title,y,short)
    for _,x in ipairs(short and {206,458} or {160,504}) do D.rect(p,x,y,short and 68 or 169,2,"#99BACC") end
    D.word(p,title,332,y,172,39,25,navy)
end
local function banner(p,y,h)
    local a=D.put(p,UI.Panel{backgroundColor="#A1D7F7",overflow="hidden",borderRadius=15,
        borderWidth=2,borderColor="#85B8D2",pointerEvents="none"},332,y+h/2,600,h)
    pic(a,"atlas:landscape:cloud",301,61,659,220)
    pic(a,"atlas:landscape:mountain",305,h-76,670,206)
    D.put(a,UI.Panel{backgroundGradient={type="linear",direction="to-right",
        from={239,252,255,255},to={220,248,251,76}},pointerEvents="none"},300,h/2,600,h)
    local size=h>130 and 130 or 106
    pic(a,fox,530,h/2,size,size)
end
M.available=Assistant.available
M.status=Assistant.status

local function inspect()
    return Assistant.inspect(require("hero_resource_save").read(GD.main),GD.main.pets,GD.main.bestLayer,B.day(),B.now())
end
local function icon(p,t,x,y,size)
    if type(t.icon)=="number" or t.icon:match("^relic:") then
        D.put(p,require("hero_icon")("rewards",t.icon,size*1.5),x,y,size,size)
    else pic(p,t.icon,x,y,size) end
end
local function rowsFor(v,rift,page)
    local list={}
    if rift then
        if v.byKey.normal.lock then return {v.byKey.battle,v.byKey.advance} end
        if v.byKey.power.lock then return {v.byKey.normal,v.byKey.battle} end
        list[1]=v.byKey.power
        list[2]=v.byKey.marks.lock and v.byKey.normal or v.byKey.marks
        return list
    end
    for i=(page-1)*2+1,page*2 do list[#list+1]=v.suggestions[i] end
    return list
end
local prereqNames={battle="回征战",normal="去秘境",library="藏经楼",petBook="看图鉴"}
function M.open(p,opt,position,go)
    local v=inspect()
    local state=position or {rift=v.rift.blocked}
    local body,draw,scroll
    local function remember()
        if scroll then state.offset=select(2,scroll:GetScroll()) end
    end
    local function route(key)
        remember()
        v=inspect()
        if key=="guide" then
            state.faq,state.rift,state.fromQuestion=false,true,true
            draw()
            return
        end
        local row=v.byKey[key]
        if row.lock then opt.notify(row.lock);draw();return end
        go(not state.faq and row.arrayReady and "array" or key,state)
    end
    local function showQuestion(key)
        local t=v.byKey[key].topic
        state.faq,state.active,state.group,state.offset=true,t.index,t.group,0
        draw(true)
    end
    local function overview()
        local rift=state.rift
        local s=v.rift
        banner(body,170,163)
        if rift then
            D.link(body,"assistant_rift",s.title,247,207,399,51,24,function()route(s.mode)end)
            text(body,s.summary,57,260,425,33,navy)
            text(body,s.detail,59,305,425,22)
            text(body,"灵韵 "..s.rank.." 级",49,379,265,24)
            D.word(body,s.target>s.rank and "目标 "..s.target.." 级" or "本层灵韵已满足",480,379,270,41,23,ink,nil,"right")
            require("hero_progress_bar")(body,332,419,564,20,s.step>0 and s.progress/s.step or 1)
            text(body,s.step>0 and "本级进度  "..s.progress.." / "..s.step or "已满级",49,461,276,21,sub)
            D.word(body,"总灵韵  "..s.points..(s.need>0 and " / "..s.goal or "").." 点",466,461,298,39,21,sub,nil,"right")
        else
            D.link(body,"assistant_main",v.title,247,207,399,51,24,function()route("battle")end)
            text(body,v.summary,57,260,425,33,navy)
            text(body,v.detail,59,305,425,22)
            text(body,v.left,49,379,275,24)
            D.word(body,v.right,480,379,270,41,23,ink,nil,"right")
            require("hero_progress_bar")(body,332,419,564,20,v.current/math.max(1,v.total))
            text(body,"任务进度  "..v.current.." / "..v.total,49,461,282,21,sub)
            D.word(body,"天命 "..v.st.gear.world.." 级",466,461,298,39,21,sub,nil,"right")
        end
        local pages=math.max(1,math.ceil(#v.suggestions/2))
        state.page=math.min(state.page or 1,pages)
        head(body,rift and "提升途径" or "修行建议",523,not rift and pages>1)
        if not rift and pages>1 then
            D.link(body,"assistant_more","换一组 "..state.page.."/"..pages,552,523,153,52,21,function()
                v=inspect()
                state.page=state.page%pages+1
                draw()
            end)
        end
        local list=rowsFor(v,rift,state.page)
        for i,r in ipairs(list) do
            local t=r.topic
            local y=625+(i-1)*140
            S.art(body,"js_bg_02",332,y,594,127)
            icon(body,t,100,y,88)
            text(body,r.arrayReady and "太虚阵" or t.name,163,y-21,289,26,navy)
            local why=r.arrayReady and "可点亮阵眼或提升阵法" or r.detail
            if rift and r.key=="normal" and not v.byKey.power.lock then why="通关 "..require("hero_rift").seasonFloor.." 层开启蚀梦" end
            text(body,why,163,y+24,289,20,sub)
            tap(body,"explain_"..r.key,248,y,420,121,function()
                if r.arrayReady then route(r.key) else showQuestion(r.key) end
            end)
            btn(body,rift and r.key or "suggest_"..i,r.arrayReady and "看阵法" or t.button,537,y,143,62,i==2,function()route(r.key)end)
        end
        if #list<2 then
            D.word(body,#list==0 and "暂无待办，可在玩法问答中查看各项进度。" or "已看完这一组建议。",332,#list==0 and 682 or 753,568,48,22,sub)
        end
        D.link(body,"assistant_switch",rift and "查看主线与修行建议" or "查看器灵秘境与灵韵",332,875,420,58,23,function()
            v=inspect()
            state.rift=not rift
            draw()
        end)
        head(body,"常见问题",933)
        local quick=rift and {"forge","train","plans"} or {"advance","skill","petTrain"}
        for i,key in ipairs(quick) do
            local x,t=139+(i-1)*193,v.byKey[key].topic
            S.art(body,"jb_bg_01",x,1024,181,94)
            icon(body,t,x-55,1024,49)
            text(body,t.name,x-23,1024,108,22)
            tap(body,"quick_"..t.index,x,1024,181,94,function()showQuestion(key)end)
        end
    end

    local function answers(reveal)
        banner(body,168,124)
        text(body,"修行解惑",57,207,398,31,navy)
        text(body,"选择分类，展开问题查看当前进度。",57,256,421,22)
        state.group=state.group or 1
        for i,name in ipairs(Assistant.groups) do
            local x=82+(i-1)*100
            local selected=state.group==i
            D.word(body,name,x,336,96,49,24,selected and navy or sub)
            if selected then D.rect(body,x,362,68,5,"#CF9131") end
            tap(body,"group_"..i,x,335,98,66,function()
                if state.group==i then return end
                state.group,state.active,state.offset=i,nil,0
                draw()
            end)
        end
        local rows={}
        for _,row in ipairs(v.rows) do
            if row.topic.group==state.group then rows[#rows+1]=row end
        end
        local height,collapsed,extra=704,103,169
        local total=#rows*collapsed-10+(state.active and extra or 0)
        scroll=D.put(body,UI.ScrollView{id="assistant_list",scrollY=true,showScrollbar=false,bounces=false},332,378+height/2,610,height)
        opt.setupScroll(scroll)
        local content=UI.Panel{width=915,height=total*1.5,flexShrink=0,pointerEvents="box-none"}
        scroll:AddChild(content)
        local y,offset=0,(state.offset or 0)/1.5
        for _,row in ipairs(rows) do
            local t=row.topic
            local i=t.index
            local expanded=state.active==i
            local h=collapsed-10+(expanded and extra or 0)
            local card=D.put(content,UI.Panel{pointerEvents="box-none"},305,y+h/2,596,h)
            S.art(card,expanded and "jb_bg_01" or "js_bg_02",298,h/2,596,h)
            icon(card,t,53,46,63)
            text(card,t.question,103,46,419,23,navy)
            local arrow=pic(card,"atlas:hero_camp:arrow",553,46,34,29)
            if expanded then arrow:SetStyle{rotate=180,transformOrigin="center"} end
            tap(card,"topic_"..i,298,46,591,92,function()
                remember()
                if expanded then state.active=nil else state.active=i end
                draw(true)
            end)
            if expanded then
                if reveal then offset=math.min(y,math.max(offset,y+h-height)) end
                D.rect(card,298,86,548,1.5,"#95BFD1")
                for j,line in ipairs(t.lines) do
                    local cy=116+(j-1)*36
                    if (t.key=="forge" and j==2 or t.key=="train" and j==1) and not v.byKey.normal.lock then
                        D.link(card,"assistant_normal_"..i,line,298,cy,544,36,21,function()route("normal")end)
                    else text(card,line,29,cy,540,21) end
                end
                text(card,row.lock or row.detail,29,227,row.lock and not row.pre and 540 or 373,20,row.lock and "#A0471B" or teal)
                if row.pre then
                    D.link(card,"assistant_prerequisite_"..i,prereqNames[row.pre],496,224,146,55,22,function()route(row.pre)end)
                elseif not row.lock then btn(card,"go_"..i,t.button,496,224,146,55,false,function()route(t.key)end) end
            end
            y=y+h+10
        end
        state.offset=math.max(0,math.min(offset,total-height))*1.5
        scroll:SetScrollDirect(0,state.offset)
    end
    draw=function(reveal)
        if body then body:Destroy() end
        scroll=nil
        body=D.put(p,UI.Panel{pointerEvents="box-none"},332,559,664,1118)
        for i,name in ipairs({"卡关指引","玩法问答"}) do
            local x=i==1 and 182 or 482
            S.tab(body,x,121,name,(i==2)==(state.faq==true),false,288,60)
            tap(body,i==1 and "guide" or "faq",x,121,288,60,function()
                remember()
                state.faq=i==2
                v=inspect()
                draw()
            end)
        end
        if state.faq then
            state.fromQuestion=nil
            answers(reveal)
        else overview() end
    end
    draw()
    -- 灵韵问答切到内部指引。点关闭和手动点回问答都只退一层。
    return function()
        if not state.fromQuestion then return false end
        state.faq=true
        v=inspect()
        draw()
        return true
    end
end
return M
