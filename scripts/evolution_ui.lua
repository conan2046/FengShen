-- 技能进化页与引导。与正式主线共享背包；GM引导不修改层数、属性或怪物。
local UI=require('urhox-libs/UI')
local GD=require('gamedata')
local E=require('evolution')
local ImageSlices=require('evolution_image_slices')
local Theme=require('urhox-libs/UI/Core/Theme')
local M={selected={},slot=1}
local ink={77,60,39,255};local green={76,128,63,255};local gold={178,133,44,255}
local muted={155,135,104,255}
local ART='image/evolution/'
-- The prototype uses CSS px. UI.Init uses pixel sizing: Theme converts pt to px.
local function pt(px)return px*0.75 end
local function label(text,size,color)
    return UI.Label{text=text,fontSize=pt(size or 22),fontColor=color or ink,fontFamily='sans',
        flexShrink=0,lineHeight=1.25,whiteSpace='nowrap'}
end
local function image(name,width,height,props)
    props=props or{};props.width=width;props.height=height;props.flexShrink=0
    props.backgroundImage=ART..name..'.png';props.backgroundFit='fill'
    return ImageSlices.Attach(UI.Panel(props),name)
end
local function button(id,text,fn,width,kind,height,size)
    kind=kind or'Feed';local normal=ART..'Button_'..kind..'_Normal.png'
    local states=kind=='Feed'or kind=='Evolve'or kind=='Add'
    local color=kind=='Evolve'and{255,243,182,255}or{96,65,27,255}
    local result=UI.Button{id=id,text=text,width=width or'100%',height=height or 58,fontSize=pt(size or 24),
        textColor=color,fontColor=color,disabledTextColor={141,130,104,255},fontFamily='sans',onClick=fn,
        backgroundImage=normal,hoverBackgroundImage=normal,
        pressedBackgroundImage=states and(ART..'Button_'..kind..'_Pressed.png')or normal,
        disabledBackgroundImage=states and(ART..'Button_'..kind..'_Disabled.png')or normal,
        letterSpacing=(kind=='Feed'or kind=='Evolve')and 12 or 0,
        backgroundFit='fill',backgroundColor={0,0,0,0},hoverBackgroundColor={0,0,0,0},
        pressedBackgroundColor={0,0,0,0},disabledBackgroundColor={0,0,0,0},backgroundGradient=false,
        borderWidth=0,borderRadius=0,padding=0,boxShadow=false,hoverBoxShadow=false,pressedBoxShadow=false,flexShrink=0}
    M.options.bindPressFeedback(result)
    return ImageSlices.Attach(result,'Button_'..kind..'_Normal')
end
local function place(parent,child,x,y,width,height)
    local style={position='absolute',left=x,top=y};if width then style.width=width end;if height then style.height=height end
    child:SetStyle(style);parent:AddChild(child);return child
end
local function formatNumber(n)
    local text=tostring(math.floor(n));return text:reverse():gsub('(%d%d%d)','%1,'):reverse():gsub('^,','')
end
local function run()return GD.session.mode=='main'and GD.session.run end
local function target()
    local r=run();return r and GD.skillsById[(r.equip or{})[M.slot]]
end
local function toast(text,kind)M.options.notify(text,kind or 'warning')end
local function icon(skill,size)
    local p=UI.Panel{width=size,height=size,flexShrink=0}
    p:AddChild(UI.Panel{position='absolute',left=0,top=0,width=size,height=size,backgroundImage=GD.qById[skill.quality].frame,backgroundFit='fill',pointerEvents='none'})
    local inset=5 -- .book-art uses a fixed CSS inset at every book size.
    p:AddChild(UI.Panel{position='absolute',left=inset,top=inset,width=size-inset*2,height=size-inset*2,backgroundImage=skill.icon,backgroundFit='cover',borderRadius=8,pointerEvents='none'})
    return p
end
local function normalized(skill)
    return GD.skillDescription(skill):gsub('([%d%.]+)倍',function(v)return string.format('%g%%',tonumber(v)*100)end):gsub('。；','。')
end
local function tokens(text)
    local result,pos={},1
    for at,n in text:gmatch('()([%d%.]+%%?)')do
        if at>pos then result[#result+1]={text=text:sub(pos,at-1)}end
        result[#result+1]={text=n,number=true};pos=at+#n
    end
    if pos<=#text then result[#result+1]={text=text:sub(pos)}end
    return result
end
local function effectFlow(skill,width,state)
    local r=run();local p=E.Progress(state,skill)
    local current=E.Effective(r,skill,state)
    local nextState=E.NewState(state);E.Progress(nextState,skill,true).level=math.min(20,p.level+1)
    local before,after=tokens(normalized(current)),tokens(normalized(E.Effective(r,skill,nextState)))
    local parts={}
    for i,t in ipairs(before)do
        local part={text=t.text,color={140,120,85,255},number=t.number}
        if t.number and after[i]and after[i].text~=t.text and p.level<20 then
            part.color={121,86,45,255};part.nextText=after[i].text
            local previous=parts[#parts]
            if previous and not previous.number then
                for _,prefix in ipairs({'自身攻击力的','自身最大生命的','自身命中值的','自身防御力的','提高'})do
                    if previous.text:sub(-#prefix)==prefix then
                        previous.text=previous.text:sub(1,-#prefix-1);part.prefix=prefix;break
                    end
                end
            end
        end
        parts[#parts+1]=part
    end
    local box=UI.Panel{width=width,flexDirection='column',flexShrink=0};local row,w,lines=nil,0,0
    local function newRow()row=UI.Row{width=width,height=26,gap=0,flexShrink=0};box:AddChild(row);w=0;lines=lines+1 end
    local function measure(text,size)return UI.MeasureTextWidth(text,Theme.FontSize(pt(size or 19)),Theme.FontFace('sans','normal'))end
    local function addText(text,color)
        local cw=measure(text)
        row:AddChild(UI.Label{text=text,width=cw,height=26,fontSize=pt(19),fontFamily='sans',fontColor=color,flexShrink=0});w=w+cw
    end
    newRow()
    for _,part in ipairs(parts)do
        if part.number then
            local pairWidth=measure(part.prefix or'')+measure(part.text)+(part.nextText and(measure('提升到',17)+6+measure(part.nextText))or 0)
            if w>0 and w+pairWidth>width then newRow()end
            if part.prefix then addText(part.prefix,{140,120,85,255})end
            addText(part.text,part.color)
            if part.nextText then
                local cw=measure('提升到',17)+6
                row:AddChild(UI.Label{text='提升到',width=cw,height=26,paddingLeft=3,fontSize=pt(17),fontFamily='sans',fontColor={161,129,84,255},flexShrink=0});w=w+cw
                addText(part.nextText,green)
            end
        else
            for _,cp in utf8.codes(part.text)do
                local ch=utf8.char(cp)
                if ch=='\n' then newRow()else
                    local cw=measure(ch);if w+cw>width then newRow()end
                    addText(ch,part.color)
                end
            end
        end
    end
    box:SetStyle{height=lines*26};return box
end
function M.Build(options)
    M.options=options;M.page=options.page
    -- HTML #game is a 1080 x 1020 feature viewport, anchored to the screen bottom.
    M.originX=(options.sw-1080)/2;M.originY=options.sh-1020
    M.page:SetStyle{left=20,top=M.originY+16,width=1040,height=852,padding=0,paddingHorizontal=0,paddingVertical=0,gap=0}
    place(M.page,label('技能进化',38,{53,41,28,255}),48,35,650,55)
    place(M.page,label('吞噬多余技能书积累经验，经验满后进化技能',19,{140,121,91,255}),50,91,760,28)
    local badge=image('Badge_Unlocked_Default',137,44,{justifyContent='center',alignItems='center'})
    badge:AddChild(label('第1层已解锁',18,{97,115,59,255}));place(M.page,badge,855,41)
    local body=UI.Panel{position='absolute',left=47,right=47,top=133,bottom=39,flexDirection='row',gap=26}
    M.page:AddChild(body)
    local left=UI.Panel{width=246,flexShrink=0,minHeight=0};body:AddChild(left)
    place(left,label('已上阵技能',23),0,0,185,32)
    M.skillCount=place(left,label('',18,{148,127,93,255}),185,3,40,26)
    left:AddChild(image('Divider_Columns_Default',2,'100%',{position='absolute',right=0,top=0,pointerEvents='none'}))
    M.left=UI.ScrollView{id='evolution_skills',position='absolute',left=0,right=22,top=49,bottom=36,
        scrollY=true,scrollX=false,showScrollbar=false}
    options.setupScroll(M.left)
    M.leftContent=UI.Panel{width=212,flexDirection='column',gap=11,paddingTop=2,paddingLeft=2};M.left:AddChild(M.leftContent);left:AddChild(M.left)
    local scrollHint=label('上下滑动查看',16,{170,148,113,255});scrollHint:SetStyle{textAlign='center'}
    place(left,scrollHint,0,655,224,25)
    M.right=UI.Panel{width=674,flexGrow=1,flexBasis=0,minWidth=0,minHeight=0};body:AddChild(M.right)
    M.Refresh();return M.page
end
function M.Refresh()
    if not M.page then return end
    local r=run();M.leftContent:ClearChildren();M.right:ClearChildren()
    if not r then M.right:AddChild(label('请返回主线培养技能'));return end
    r.skillEvolution=r.skillEvolution or E.NewState();GD.main.skillEvolution=r.skillEvolution
    if not target()then for i,id in ipairs(r.equip)do if GD.skillsById[id]then M.slot=i;break end end end
    local count=0
    for slot,id in ipairs(r.equip)do
        local skill=GD.skillsById[id]
        if skill then
            count=count+1;local selectedSlot=slot
            local row=image(M.slot==slot and'Button_Skill_Selected'or'Button_Skill_Normal',212,112,
                {id='evolution_skill_'..slot,flexDirection='row',alignItems='center',gap=11,paddingHorizontal=12})
            row:AddChild(icon(skill,73));local text=UI.Panel{flexDirection='column',justifyContent='center',gap=0,minWidth=0}
            local progress=E.Progress(r.skillEvolution,skill)
            local name=label(skill.name,25);name:SetStyle{height=35,lineHeight=1.4}
            local level=label('Lv.'..progress.level,19,{138,112,69,255});level:SetStyle{height=32.3,lineHeight=1.7}
            text:AddChild(name);text:AddChild(level);row:AddChild(text)
            if progress.level<E.config.maxLevel and progress.exp>=E.Need(progress.level)then
                local ready=UI.Panel{id='evolution_ready_'..slot,position='absolute',right=8,bottom=12,width=28,height=28,
                    backgroundColor={73,126,62,255},borderColor={238,205,119,255},borderWidth=1,borderRadius=14,
                    justifyContent='center',alignItems='center',pointerEvents='none'}
                ready:AddChild(label('升',22,{255,243,182,255}));row:AddChild(ready)
            end
            row.props.onClick=function()M.slot=selectedSlot;M.selected={};M.Refresh();if M.guideStep==2 then M.Guide(3)end end
            M.options.bindPressFeedback(row)
            M.leftContent:AddChild(row)
        end
    end
    M.leftContent:SetStyle{height=math.max(1,count)*123};M.skillCount:SetText(count..'/7')
    local s=target();if not s then M.right:AddChild(label('尚未上阵技能，请先到技能页装备'));return end
    local p=E.Progress(r.skillEvolution,s);local full=p.exp>=E.Need(p.level);local max=p.level>=20
    local total,n=0,0
    ---@type any[], table<any, any>
    local items,selectedGroups={},{}
    for _,item in ipairs(E.Materials(r,GD.skillsById,M.selected))do
        if item.selected then
            local group=selectedGroups[item.skill.id]
            if not group then group={skill=item.skill,exp=0,uids={}};selectedGroups[item.skill.id]=group;items[#items+1]=group end
            group.exp=group.exp+item.exp;group.uids[#group.uids+1]=item.uid;total=total+item.exp;n=n+1
        end
    end
    local top=UI.Row{position='absolute',left=4,right=4,top=4,height=124,gap=20};top:AddChild(icon(s,122))
    local info=UI.Panel{width=524,flexShrink=0,gap=7}
    local heading=UI.Row{height=40,width=524,alignItems='center',justifyContent='space-between',flexShrink=0}
    heading:AddChild(label(s.name,32,{53,41,28,255}))
    local levels=UI.Row{gap=12,alignItems='center',flexShrink=0};levels:AddChild(label('Lv.'..p.level,23,{130,105,54,255}))
    if not max then levels:AddChild(label('->',26,{187,163,122,255}));levels:AddChild(label('Lv.'..(p.level+1),23,green))end
    heading:AddChild(levels);info:AddChild(heading)
    local desc=UI.ScrollView{id='evolution_description',height=77,width=524,scrollY=true,scrollX=false,showScrollbar=false,flexShrink=0}
    M.options.setupScroll(desc)
    desc:AddChild(effectFlow(s,516,r.skillEvolution));info:AddChild(desc);top:AddChild(info);M.right:AddChild(top)
    place(M.right,image('Divider_Details_Default',674,1),0,140)
    local experienceHeading=UI.Row{id='evolution_experience_heading',height=30,gap=14,alignItems='center'}
    experienceHeading:AddChild(label('进化经验',21))
    place(M.right,experienceHeading,2,150,264,30)
    local hint=max and'已达等级上限'or full and'经验已满 · 可进化'or(total>0 and('本次 +'..formatNumber(total)..' 经验')or'')
    local previewText=label(hint,19,{75,141,100,255});previewText:SetStyle{textAlign='right'};place(M.right,previewText,272,150,400,30)
    local track=image(full and'Progress_Track_Full'or'Progress_Track_Normal',670,35,{id='evolution_exp_track'})
    local inner=UI.Panel{position='absolute',left=3,right=3,top=3,height=29,borderRadius=13,overflow='hidden',pointerEvents='none'};track:AddChild(inner)
    local ratio=max and 1 or math.min(1,p.exp/E.Need(p.level));local innerW=664
    local fill=image(full and'Progress_Fill_Full'or'Progress_Fill_Normal',math.max(0,innerW*ratio),29,{id='evolution_exp_fill',position='absolute',left=0,top=0})
    inner:AddChild(fill)
    local pending=not full and not max and math.min(1-ratio,total/E.Need(p.level))or 0
    if pending>0 then
        local preview=UI.Panel{id='evolution_exp_preview',position='absolute',left=innerW*ratio,top=0,width=innerW*pending,height=29,overflow='hidden'}
        preview:AddChild(image('Progress_Preview_Stripes',innerW,29,{position='absolute',left=0,top=0}));inner:AddChild(preview)
    end
    local xp=label(max and'等级已满'or(formatNumber(math.min(p.exp,E.Need(p.level)))..' / '..formatNumber(E.Need(p.level))),18,{255,255,255,255})
    xp:SetStyle{textAlign='center',textShadow={offsetX=0,offsetY=1,blur=2,color={7,48,62,255}},pointerEvents='none'};place(track,xp,0,5,670,26);place(M.right,track,2,190)
    place(M.right,label(max and'当前技能已达到Lv.20'or full and('进化后保留 '..formatNumber(math.max(0,p.exp-E.Need(p.level)))..' 经验')or
        ('还需 '..formatNumber(math.max(0,E.Need(p.level)-p.exp))..' 经验'..(total>=E.Need(p.level)-p.exp and' · 本次吞噬后可进化'or'')),16,muted),2,230,670,24)
    local material=image('Panel_Materials_Default',674,305,{id='evolution_material_panel',position='absolute',left=0,top=258})
    M.right:AddChild(material)
    place(material,label('已放入技能书',22),15,13,410,39)
    local add=UI.Panel{id='evolution_add',width=88,height=39,opacity=(full or max) and .45 or 1,
        onClick=function()if not full and not max then M.OpenPicker()end end}
    local face=require("hero_dialog").symbol(add,"plus",13,13,24)
    place(add,label("添加",18,ink),43,8,44,25):SetStyle{pointerEvents="none"}
    if not full and not max then M.options.bindPressFeedback(add,face) end
    place(material,add,571,13)
    local materialScroll=UI.ScrollView{id='evolution_materials',position='absolute',left=15,right=15,top=52,bottom=42,
        scrollY=true,scrollX=false,showScrollbar=false};material:AddChild(materialScroll)
    M.options.setupScroll(materialScroll)
    if #items==0 then
        local empty=UI.Panel{width=644,height=211,justifyContent='center',alignItems='center',gap=6}
        if max or full then empty:AddChild(label(max and'满'or'升',36,{155,136,60,255}))
        else
            local pick=UI.Panel{width=48,height=48,pointerEvents="none"}
            empty:AddChild(pick)
            require("hero_dialog").symbol(pick,"plus",16,16,30)
        end
        empty:AddChild(label(max and'技能已满级'or full and'经验已满，可以进化'or'添加多余技能书，积累进化经验',17,muted))
        if full or max then empty:AddChild(label(max and'感谢一路培养，当前技能已达Lv.20'or('点击下方「进化」，升至Lv.'..(p.level+1)),17,muted))end
        materialScroll:AddChild(empty)
    else
        local grid=UI.Panel{width=644,height=math.ceil(#items/4)*102,flexDirection='column',gap=7,paddingTop=7,paddingLeft=4}
        for first=1,#items,4 do
            local row=UI.Row{height=95,gap=13,flexShrink=0};grid:AddChild(row)
            for j=first,math.min(first+3,#items)do
                local item=items[j];local cell=UI.Panel{width=149.25,height=95,alignItems='center',flexShrink=0}
                cell:AddChild(icon(item.skill,74));cell:AddChild(label(item.exp..'经验',15,{139,114,82,255}))
                local quantity=label('×'..#item.uids,18,{255,255,255,255});quantity:SetStyle{textAlign='right',pointerEvents='none',textShadow={offsetX=0,offsetY=1,blur=1,color={0,0,0,255}}}
                place(cell,quantity,61,49,44,24)
                local remove=UI.Button{id='evolution_remove_'..item.uids[1],text='',width=29,height=29,backgroundImage=ART..'Icon_Remove_Normal.png',
                    pressedBackgroundImage=ART..'Icon_Remove_Pressed.png',backgroundFit='fill',backgroundColor={0,0,0,0},borderWidth=0,padding=0,
                    onClick=function()for _,uid in ipairs(item.uids)do M.selected[uid]=nil end;M.Refresh()end}
                M.options.bindPressFeedback(remove);place(cell,remove,103,-3);row:AddChild(cell)
            end
        end
        materialScroll:AddChild(grid)
    end
    local summary=label((full or max)and'已锁定书籍不会进入材料列表'or(n>0 and(n..'本 · 合计 '..formatNumber(total)..' 经验')or'按品质从低到高排列'),17,{137,110,67,255})
    summary:SetStyle{position='absolute',left=15,bottom=10,height=27};material:AddChild(summary)
    if n>0 and not full and not max then
        local clear=label('清空',16,muted);clear:SetStyle{position='absolute',right=14,bottom=8,height=24}
        clear.props.onClick=function()M.selected={};M.Refresh()end;M.options.bindPressFeedback(clear);material:AddChild(clear)
    end
    local action=button('evolution_action',max and'已满级'or full and'进化'or'吞噬',function()
        if max then return end
        local ok,result,undo
        if full then ok,result,undo=E.Advance(r,s)else ok,result,undo=E.Consume(r,s,M.selected,GD.skillsById)end
        if not ok then toast(result);M.selected={};M.Refresh();return end
        if not GD.SaveNow()then undo();toast('保存失败，材料与经验已恢复');M.Refresh();return end
        M.selected={};M.Refresh();M.options.changed();toast(full and('进化成功：Lv.'..result)or('吞噬成功，经验+'..result),'success')
    end,552.67,full and'Evolve'or'Feed',72.53,35)
    action:SetDisabled(max or(not full and n==0));action:SetStyle{position='absolute',left=60.66,top=575};M.right:AddChild(action)
    local note=label(max and'当前等级上限 Lv.20'or full and'进化保留溢出经验，下一波生效'or'屏蔽锁定书籍 · 点击吞噬后消耗材料',16,muted)
    note:SetStyle{textAlign='center'};place(M.right,note,0,656.53,674,23.47)
    if M.options.refreshDot then M.options.refreshDot()end
end
function M.OpenPicker()
    local r=run();if not r or not target()then return end
    if M.picker then M.picker:Destroy()end
    -- 高于战斗舞台和奖励提示（500），避免结算新增节点触发同层重排后穿透。
    local overlay=UI.Panel{id='evolution_picker',position='absolute',left=M.originX,top=M.originY,width=1080,height=1020,zIndex=600,backgroundColor={16,32,43,201}}
    local box=image('Panel_MaterialPicker_Default',860,810,{position='absolute',left=110,top=105})
    overlay:AddChild(box)
    place(box,label('选择吞噬材料',32),37,37,730,47)
    place(box,label('仅显示未锁定书籍 · 已装备书籍不参与 · 按品质升序',18,{155,130,92,255}),37,95,780,27)
    local function closePicker()
        overlay:Destroy();M.picker=nil;M.Refresh();if M.guideStep==4 then M.Guide(5)end
    end
    local close=UI.Button{id='evolution_picker_close',text='',width=32,height=32,backgroundImage=ART..'Icon_Close_Default.png',
        backgroundColor={0,0,0,0},backgroundFit='fill',borderWidth=0,padding=0,onClick=closePicker}
    M.options.bindPressFeedback(close)
    place(box,close,791,43)
    local scroll=UI.ScrollView{id='evolution_picker_scroll',position='absolute',left=37,right=37,top=142,bottom=116,
        scrollY=true,scrollX=false,showScrollbar=false};box:AddChild(scroll)
    M.options.setupScroll(scroll)
    local items=E.Materials(r,GD.skillsById,M.selected)
    ---@type any[], table<any, any>
    local groups,bySkill={},{}
    local total,n=0,0
    for _,item in ipairs(items)do
        local key=item.skill.id;local group=bySkill[key]
        if not group then group={skill=item.skill,exp=item.exp,items={},chosen=0};groups[#groups+1]=group;bySkill[key]=group end
        group.items[#group.items+1]=item
        if item.selected then group.chosen=group.chosen+1;n=n+1;total=total+item.exp end
    end
    local grid=UI.Panel{width=786,height=math.max(1,math.ceil(#groups/5))*186,flexDirection='column',gap=18,paddingTop=7,paddingLeft=7};scroll:AddChild(grid)
    if #groups==0 then
        grid:AddChild(label('暂无可吞噬的技能书',22,muted))
    end
    for first=1,#groups,5 do
        local row=UI.Row{height=168,gap=12,flexShrink=0};grid:AddChild(row)
        for j=first,math.min(first+4,#groups)do
            local group=groups[j]
            local cell=image('Button_PickerItem_Normal',145,168,
                {id='evolution_material_'..group.items[1].uid})
            place(cell,icon(group.skill,101),22,10)
            local quantity=label('×'..#group.items,18,{255,255,255,255});quantity:SetStyle{textAlign='right',pointerEvents='none'}
            place(cell,quantity,52,84,68,25)
            local q=GD.qById[group.skill.quality]
            local caption=label(q.name..' · '..group.exp..'经验',14,{115,90,53,255});caption:SetStyle{textAlign='center'};place(cell,caption,2,116,141,21)
            local state=label(group.chosen>0 and('已放入 '..group.chosen..' 本')or'点击放入1本',14,{115,90,53,255})
            state:SetStyle{textAlign='center'};place(cell,state,2,138,141,21)
            if group.chosen>0 then
                place(cell,require('ui_atlas_images').selectionFrame(),0,0,145,168)
                place(cell,require('ui_atlas_images').checkmark(27),115,2)
            end
            cell.props.onClick=function()
                local nextUid
                for _,item in ipairs(group.items)do if not M.selected[item.uid]then nextUid=item.uid;break end end
                if nextUid then M.selected[nextUid]=true else
                    for _,item in ipairs(group.items)do M.selected[item.uid]=nil end
                end
                M.OpenPicker()
            end
            M.options.bindPressFeedback(cell)
            row:AddChild(cell)
        end
    end
    local actions=UI.Row{position='absolute',left=37,right=37,bottom=37,height=59,gap=16,alignItems='center'}
    local summary=label('已放入'..n..'本 / '..formatNumber(total)..'经验',21);summary:SetStyle{flexGrow=1,flexBasis=0};actions:AddChild(summary)
    actions:AddChild(button('evolution_low_first','低品质优先',function()
        M.selected={};local p=E.Progress(r.skillEvolution,target());local total=0
        for _,item in ipairs(E.Materials(r,GD.skillsById))do if total>=E.Need(p.level)-p.exp then break end;M.selected[item.uid]=true;total=total+item.exp end
        M.OpenPicker()
    end,176,'PickerLowQuality',58,20))
    actions:AddChild(button('evolution_picker_done','选好了',closePicker,145,'PickerConfirm',58,20));box:AddChild(actions)
    M.options.root:AddChild(overlay);M.picker=overlay
    if M.guideStep==3 or M.guideStep==4 then M.Guide(4)end
end
local guideText={
    {'技能进化已开启','从第1层开启新的成长方式。在技能页点击「进化」进入页面。','下一步',520,600,'tab_evolution'},
    {'选择要进化的技能','这里仅显示已上阵技能。一行一个，向上滑动可查看下方技能；点击切换培养目标。','下一步',340,235,'evolution_skills'},
    {'放入多余技能书','点击「添加」选择吞噬材料。已装备、已锁定的书籍不会进入可选列表。','下一步',455,140,'evolution_add'},
    {'材料按品质从低到高','可逐本放入，也可使用「低品质优先」。选择材料只作预览，尚未扣除。选好后返回页面。','下一步',510,150,'evolution_picker_scroll'},
    {'先吞噬，满后再进化','经验未满时点击「吞噬」积累经验；经验满后，按钮变为「进化」，手动点击升一级。','知道了',450,450,'evolution_action'}
}
local function guideCopy(parent,text)
    local line,width,y='',0,76
    for _,cp in utf8.codes(text)do
        local ch=utf8.char(cp);local w=UI.MeasureTextWidth(ch,Theme.FontSize(pt(20)),Theme.FontFace('sans','normal'))
        if width+w>414 then
            local carry='';local at=utf8.offset(line,-1);local last=at and line:sub(at)or''
            if last=='「'or last=='（'or last=='《'or ('，。；：！？、」）》'):find(ch,1,true)then carry=last;line=line:sub(1,at-1)end
            place(parent,label(line,20,{88,67,36,255}),28,y,414,34);y=y+34;line=carry
            width=UI.MeasureTextWidth(carry,Theme.FontSize(pt(20)),Theme.FontFace('sans','normal'))
        end
        line=line..ch;width=width+w
    end
    place(parent,label(line,20,{88,67,36,255}),28,y,414,34)
end
function M.CloseGuide()
    if M.guide then M.guide:Destroy();M.guide=nil end
    if not M.guideGM and GD.main then
        GD.main.skillEvolution.guideDone=true
        if not GD.SaveNow()then GD.main.skillEvolution.guideDone=false end
    end
    M.guideStep=nil
end
function M.Guide(step)
    if M.guide then M.guide:Destroy()end
    M.guideStep=step;local entry=guideText[step]
    local overlay=UI.Panel{id='evolution_guide_overlay',position='absolute',left=M.originX,top=M.originY,width=1080,height=1020,zIndex=610,pointerEvents='box-none'}
    -- Draw in the existing UI NanoVG frame. The hole follows the live target layout,
    -- including ScrollView clipping and viewport offsets; it never uses screen pixels.
    function overlay:Render(vg)
        local target=UI.GetRoot():FindById(entry[6]);if not target then return end
        local l=target:GetAbsoluteLayout();local a=self:GetAbsoluteLayout()
        if l.w<=0 or l.h<=0 then return end
        local radius=(step==1 or step==2 or step==4)and 0 or(step==3 and 6 or 12)
        nvgSave(vg);nvgIntersectScissor(vg,a.x,a.y,a.w,a.h)
        nvgBeginPath(vg);nvgRect(vg,a.x,a.y,a.w,a.h)
        nvgRoundedRect(vg,l.x,l.y,l.w,l.h,radius);nvgPathWinding(vg,2)
        nvgFillColor(vg,nvgRGBA(10,23,37,170));nvgFill(vg)
        nvgBeginPath(vg);nvgRect(vg,l.x-36,l.y-36,l.w+72,l.h+72)
        nvgRoundedRect(vg,l.x,l.y,l.w,l.h,radius);nvgPathWinding(vg,2)
        nvgFillPaint(vg,nvgBoxGradient(vg,l.x-8,l.y-8,l.w+16,l.h+16,radius+8,18,nvgRGBA(255,219,103,255),nvgRGBA(255,219,103,0)));nvgFill(vg)
        nvgBeginPath(vg);nvgRoundedRect(vg,l.x-2.5,l.y-2.5,l.w+5,l.h+5,radius+2.5)
        nvgStrokeWidth(vg,5);nvgStrokeColor(vg,nvgRGBA(255,227,148,255));nvgStroke(vg);nvgRestore(vg)
    end
    local box=UI.Panel{id='evolution_guide',position='absolute',left=entry[4],top=entry[5],width=470,height=240,
        backgroundGradient={type='linear',direction='to-bottom',from={255,248,222,255},to={237,219,179,255}},
        borderWidth=4,borderColor={182,140,63,255},borderRadius=16,
        boxShadow={{x=0,y=8,blur=30,color={0,0,0,119}},{x=0,y=0,blur=0,spread=2,color={251,231,182,255}}}}
    place(box,label(entry[1],27,{88,67,36,255}),24,24,414,39)
    -- Child positions exclude the border, matching CSS border-box coordinates.
    local copy=UI.Panel{position='absolute',left=-4,top=-4,width=470,height=240,pointerEvents='none'};guideCopy(copy,entry[2]);box:AddChild(copy)
    local nextButton=UI.Button{id='evolution_guide_next',text=entry[3],width=108,height=51,fontFamily='sans',fontSize=pt(20),
        backgroundColor={232,197,118,255},hoverBackgroundColor={232,197,118,255},pressedBackgroundColor={232,197,118,255},
        backgroundGradient=false,borderWidth=2,borderColor={164,123,52,255},borderRadius=7,padding=0,boxShadow=false,
        textColor={98,71,30,255},onClick=function()
        if step==1 then M.options.showPage('evolution');M.Guide(2)
        elseif step==2 then M.Guide(3)
        elseif step==3 then M.OpenPicker();if not M.picker then M.Guide(5)end
        elseif step==4 then if M.picker then M.picker:Destroy();M.picker=nil end;M.Refresh();M.Guide(5)
        else M.CloseGuide()end
    end}
    M.options.bindPressFeedback(nextButton);place(box,nextButton,24,157)
    local skip=UI.Button{id='evolution_guide_skip',text='跳过引导',width=112,height=43,fontFamily='sans',fontSize=pt(17),
        textColor={162,139,101,255},backgroundColor={0,0,0,0},hoverBackgroundColor={0,0,0,0},pressedBackgroundColor={0,0,0,0},backgroundGradient=false,borderWidth=0,padding=0,boxShadow=false,onClick=function()M.CloseGuide()end}
    M.options.bindPressFeedback(skip);place(box,skip,326,157)
    overlay:AddChild(box);M.options.root:AddChild(overlay);M.guide=overlay
end
function M.OpenGuide(gm)
    if M.guide then M.guide:Destroy();M.guide=nil end
    M.guideGM=gm==true
    if gm then E.testUnlocked=true end
    M.options.refreshTabs();M.options.showPage('skill');M.Guide(1)
end
function M.OnShown()M.Refresh();if M.guideStep==1 then M.Guide(2)end end
function M.Tick(dt)
    if not GD.main or not M.page then return end
    local unlocked=E.Unlocked(run())
    if M.lastUnlocked~=unlocked then M.lastUnlocked=unlocked;M.options.refreshTabs()end
    if M.options.guideEnabled~=false and run()and(GD.main.bestLayer or 0)>=E.config.unlockLayer and not GD.main.skillEvolution.guideDone and not M.guide and GD.main.newPlayerGuideDone then M.OpenGuide(false)end
end
return M
