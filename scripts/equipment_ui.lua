-- 新版行囊、装备掉落对比与技能宝石选择。
local UI = require('urhox-libs/UI')
local IconRowAtlasBatch = require('ui_icon_row_atlas_batch')
local GD = require('gamedata')
local E = require('equipment')
local Detail = require('equipment_detail_ui')
local M = {}
local icons = require('equipment_icons')
local effectNames = {hpBudget='生命',atkBudget='攻击',defBudget='防御',crit='暴击',
    speed='速度',accuracy='命中',evasion='闪避',lifesteal='吸血',slotSkillLevel='对应技能等级',
    slashDamage='烈阳斩伤害',flameDamage='焚天诀伤害',shieldEffect='护盾效果',
    healEffect='治疗效果',damage='伤害',basicDamage='普攻伤害',slashBonusVsBurning='烈阳斩对灼烧伤害',
    basicDamageVsBurning='普攻对灼烧伤害',meteorDamage='陨星坠伤害',bloodDamage='血爆伤害',
    critDamage='暴击伤害',thornsDamage='受击反伤',healSkillLevel='治疗技能等级',
    meteorCritChance='陨星坠暴击率',bloodLifesteal='血爆吸血率',speedWhileShielded='持盾时速度',
    healWhileShielded='持盾时治疗效果',lowHpMoveSpeed='生命<='..tostring(E.rules.lowHpThresholdBp/100)..'%时移动速度',
    shieldDuration='护盾持续时间',flameDuration='焚天诀灼烧持续时间',petDamage='宠物伤害'}

local function label(text, size, color)
    return UI.Label{text=text,fontSize=size or 25,fontColor=color or {241,232,214,255},flexShrink=0}
end
local function button(text, width, handler, id)
    local b=UI.Panel{id=id,width=width,height=54,flexShrink=0,backgroundColor={86,67,42,255},
        borderWidth=1,borderColor={190,157,99,255},justifyContent='center',alignItems='center',onClick=handler}
    local caption=label(text,23);b._caption=caption;b:AddChild(caption); return b
end
local function definition(rows, id)
    for _, row in ipairs(rows) do if row.id==id then return row end end
end
function M.CloseGemPicker()
    if M.gemBagOverlay then M.gemBagOverlay:Destroy();M.gemBagOverlay=nil end
end
function M.OpenLayerSelect(options)
    if not options.changeLayer or not options.layerInfo then return end
    if M.layerOverlay then M.layerOverlay:Destroy() end
    local current,best=options.layerInfo()
    local w=math.min(760,options.sw-48);local h=420
    local overlay=UI.Panel{id='equipment_layer_overlay',position='absolute',left=0,top=0,width=options.sw,height=options.sh,
        zIndex=380,backgroundColor={0,0,0,190}}
    local panel=UI.Panel{position='absolute',left=(options.sw-w)/2,top=(options.sh-h)/2,width=w,height=h,
        backgroundColor={29,27,26,255},padding=24,gap=14,borderWidth=2,borderColor={190,157,99,255}}
    panel:AddChild(label('选择已到达的关卡',30))
    panel:AddChild(label('当前 '..tostring(current)..' 层    最高 '..tostring(best)..' 层',24))
    panel:AddChild(label('从所选关卡第 1 波开始，最高进度保留。',22))
    local field=UI.TextField{id='equipment_layer_input',value=tostring(current),placeholder='输入关卡',maxLength=9,
        width=w-48,height=54,fontSize=26}
    panel:AddChild(field)
    local status=label('',21,{255,170,120,255})
    status.id='equipment_layer_status';status.props.id='equipment_layer_status';panel:AddChild(status)
    local function submit()
        local text=field:GetValue()
        if not text or not text:match('^%d+$') then status:SetText('请输入已到达的正整数关卡');return end
        local ok,message=options.changeLayer(tonumber(text))
        if ok then overlay:Destroy();M.layerOverlay=nil else status:SetText(message or '关卡切换失败') end
    end
    field.props.onSubmit=submit
    local actions=UI.Row{height=54,gap=12,flexShrink=0}
    actions:AddChild(button('前往关卡',190,submit,'equipment_layer_confirm'))
    actions:AddChild(button('取消',150,function() overlay:Destroy();M.layerOverlay=nil end))
    panel:AddChild(actions);overlay:AddChild(panel);options.root:AddChild(overlay);M.layerOverlay=overlay
end
local function affixInfo(item,affix)
    local row=definition(E.config.affixes,affix.id)
    if not row then return end
    local name=effectNames[row.effect] or row.effect
    local attr=E.rules.effectAttributes[row.effect]
    local n=attr and math.floor(E.AffixAmount(item,row,affix.value)+0.5) or affix.value
    local value=attr and GD.fmtNum(n) or (row.unit=='bp' and (tostring(n/100)..'%') or tostring(n))
    return name,value,n,attr
end

local comparison=require("hero_compare")
M.World=require("hero_world_ui")
function M.QueueRecommendations(items,origin) comparison.enqueue(items,origin) end
function M.ClearRecommendations() comparison.clear() end
function M.TickRecommendations(options)
    if not options or not options.root or Detail.overlay then return end
    comparison.tick(options,affixInfo)
end
function M.ComparingDrop() return comparison.active() end
function M.OpenSocketGemDetail(view,options,action,onUse)
    Detail.Open(view,{root=options.root,sw=options.sw,sh=options.sh,modalTop=options.modalTop,
        setupScroll=options.setupScroll,renderSlices=options.renderSlices,useText=action,onUse=onUse})
end

function M.RenderGemSocket(frame,position,status,gemIcon,level,inactive)
    local art,size,id
    if status=='empty' then
        art,size,id='image/js_ys_01.png',52,'equipment_socket_plus_'..position
    elseif status=='locked' then
        art,size,id=GD.cfg.assets.ui_skill_slot_lock,84,'equipment_socket_lock_'..position
    else
        art,size=gemIcon,80
    end
    local inset=(96-size)/2
    frame:AddChild(UI.Panel{id=id,position='absolute',left=inset,top=inset,width=size,height=size,
        backgroundImage=art,backgroundFit='contain',pointerEvents='none',
        imageTint=inactive and {125,125,125,255} or nil})
    if level then
        frame:AddChild(UI.Label{id='equipment_socket_level_'..position,position='absolute',right=5,bottom=4,
            width=80,height=25,zIndex=10,text='Lv'..level,fontSize=17,textAlign='right',
            fontColor={255,255,255,255},fontWeight='bold',textStroke={width=2,color='#000000'},pointerEvents='none'})
    end
end

local function makeBagCell(onSelect)
    local instance=assert(UI.LoadJSON('ui/bag-cell.ui.json'))
    local cell=assert(instance:GetRoot())
    cell.frame_=assert(instance:Find('quality_frame'))
    cell.icon_=assert(instance:Find('skill_icon'))
    cell.caption_=UI.Label{position='absolute',right=10,bottom=7,width=100,height=28,zIndex=10,
        text='',fontSize=22,textAlign='right',fontColor={255,255,255,255},
        textStroke={width=2,color='#000000'},fontWeight='bold',pointerEvents='none'}
    cell.badge_=UI.Label{position='absolute',right=38,top=5,width=70,height=28,
        text='',fontSize=18,textAlign='right',fontColor={65,48,29,255},fontWeight='bold',pointerEvents='none'}
    cell:AddChild(cell.caption_);cell:AddChild(cell.badge_)
    cell.props.onClick=function() if cell.entry_ then onSelect(cell.entry_) end end
    return cell
end

local function bindBagCell(cell,entry,showGemLevel)
    cell.entry_=entry
    local quality=entry and GD.qById['q'..entry.quality] or GD.qById.q1
    local frame=entry and entry.hero and require("hero_art").frame("helmet",entry.quality).backgroundImage or quality.frame
    if cell.frame_.props.backgroundImage~=frame then
        cell.frame_:SetStyle{backgroundImage=frame}
    end
    local iconPath=entry and entry.icon or ''
    if cell.icon_.props.backgroundImage~=iconPath then
        cell.icon_:SetStyle{backgroundImage=iconPath}
    end
    local caption,badge='',''
    if entry then
        if entry.kind=='equipment' or (entry.kind=='gem' and showGemLevel) then
            caption='Lv'..entry.level
            badge=entry.badge or ''
        else
            caption=tostring(entry.count)
        end
    end
    cell.caption_:SetText(caption)
    cell.badge_:SetText(badge)
end

function M.OpenGemPicker(options,entries,onSelect,emptyMessage,title)
    Detail.Close()
    M.CloseGemPicker()
    table.sort(entries,function(a,b)
        if a.level~=b.level then return a.level>b.level end
        if a.quality~=b.quality then return a.quality>b.quality end
        return a.id<b.id
    end)

    local width=math.min(860,options.sw-48)
    local columns=math.max(1,math.floor((width-40+7)/157))
    local listWidth=columns*157-7
    local rows={}
    for i,entry in ipairs(entries) do
        local row=math.floor((i-1)/columns)+1
        rows[row]=rows[row] or {}
        rows[row][(i-1)%columns+1]=entry
    end
    local height=math.min(options.sh-48,112+math.max(88,math.min(#rows,3)*157))
    local overlay=UI.Panel{id='equipment_gem_bag',position='absolute',left=0,top=0,
        width=options.sw,height=options.sh,zIndex=345,backgroundColor={0,0,0,172},onClick=M.CloseGemPicker}
    local panel=UI.Panel{position='absolute',left=(options.sw-width)/2,top=(options.sh-height)/2,
        width=width,height=height,backgroundColor={29,27,26,255},borderWidth=2,borderColor={190,157,99,255},onClick=function() end}
    panel:AddChild(UI.Label{position='absolute',left=24,top=20,width=width-115,height=50,
        text=title or '可镶嵌符文',fontSize=30,fontColor={226,190,125,255},pointerEvents='none'})
    local close=button('×',55,M.CloseGemPicker,'equipment_gem_bag_close')
    close:SetStyle{position='absolute',right=20,top=14}
    panel:AddChild(close)
    if #rows==0 then
        panel:AddChild(UI.Label{position='absolute',left=24,top=85,right=24,height=52,fontSize=24,
            fontColor={241,232,214,255},textAlign='center',pointerEvents='none',
            text=emptyMessage or '暂无可镶嵌的符文'})
    else
        local list=UI.VirtualList{id='equipment_gem_bag_list',position='absolute',left=(width-listWidth)/2,top=82,
            width=listWidth,height=height-102,itemHeight=150,itemGap=7,showScrollbar=false,data=rows,
            createItem=function()
                ---@type any
                local row=UI.Row{width=listWidth,height=150,gap=7,flexShrink=0}
                local iconBatch=IconRowAtlasBatch.Attach(UI,row,listWidth,150)
                row.cells_={}
                for i=1,columns do
                    local cell=makeBagCell(onSelect)
                    row:AddChild(cell);row.cells_[i]=cell
                    iconBatch:AddIcon(cell.icon_,cell.frame_,cell)
                end
                return row
            end,
            bindItem=function(row,data)
                ---@cast row any
                for i,cell in ipairs(row.cells_) do
                    cell:SetVisible(data[i]~=nil)
                    bindBagCell(cell,data[i],true)
                end
            end}
        if options.setupScroll then options.setupScroll(list.scrollView_) end
        panel:AddChild(list)
    end
    overlay:AddChild(panel);options.root:AddChild(overlay);M.gemBagOverlay=overlay
end

function M.BuildBag(options)
    local path='ui/skill-page.ui.json'
    local file=assert(cache:GetFile(path),'加载技能背包模板失败')
    local contents=file:ReadString();file:Close()
    local doc=cjson.decode(contents)
    local pageNode=doc.children[1]
    pageNode.left=1;pageNode.width=options.pageWidth-2
    if type(pageNode.bottom)=='number' then pageNode.bottom=pageNode.bottom+options.bottomInset end
    local listNode=pageNode.children[2]
    local headerNode=pageNode.children[1]
    headerNode.id='equipment_bag_header'
    headerNode.translateY=-10
    headerNode.children[2].visible=false
    pageNode.children[3].text='点击装备查看详情'
    listNode.createItem=function()
            ---@type any
            local row=UI.Row{width=937,height=150,gap=7,justifyContent='center',alignItems='center'}
            local iconBatch=IconRowAtlasBatch.Attach(UI,row,937,150)
            row.cells_={}
            for i=1,6 do
                local cell=makeBagCell(function(entry)
                    comparison.tick(options,nil,entry.id)
                end)
                local better=require('ui_up_arrow').Create(28,{position='absolute',right=6,top=6,zIndex=10})
                cell:AddChild(better)
                cell.better_=better
                row:AddChild(cell);row.cells_[i]=cell
                iconBatch:AddIcon(cell.icon_,cell.frame_,cell)
            end
            return row
        end
    listNode.bindItem=function(row,data)
            for i,cell in ipairs(row.cells_) do
                local entry=data[i]
                if not cell.bagBound_ or cell.entry_~=entry then
                    cell.bagBound_=true
                    cell.better_:SetVisible(entry ~= nil and entry.kind=='equipment' and entry.better == true)
                    bindBagCell(cell,entry)
                end
            end
        end
    ---@type any
    local instance=assert(UI.UILoader.Load(pageNode,path))
    local page=assert(instance:GetRoot())
    page.RenderSlicedImage=options.renderSlices
    local header=assert(instance:Find('equipment_bag_header'))
    local title=assert(instance:Find('bag_title'))
    local scroll=assert(instance:Find('bag_list'))
    if options.setupScroll then options.setupScroll(scroll.scrollView_) end
    local world=button('世界等级',158,function() M.World.open(options) end,'equipment_bag_world')
    Detail.StyleActionButton(world,world._caption,true,options.renderSlices)
    header:AddChild(world)
    M.bagList=scroll;M.bagTitle=title
    M.RefreshBag()
    return page
end

local function sameBagEntry(previous, entry)
    if previous==entry then return true end
    if not previous or not entry then return false end
    for key,value in pairs(entry) do
        if previous[key]~=value then return false end
    end
    for key in pairs(previous) do
        if entry[key]==nil then return false end
    end
    return true
end

local function updateBagRows(list,rows)
    local current=list:GetData()
    if #current~=#rows then
        local scroll=list.scrollView_
        local x,y=scroll:GetScroll()
        list:SetData(rows)
        if y~=0 then
            scroll:UpdateContentSize()
            local _,height=scroll:GetContentSize()
            scroll:SetScroll(x,math.max(0,math.min(y,height-scroll:GetLayout().h)))
        end
        return
    end

    -- 行数相同时保留高度、滚动和格子，只重绑显示数据有变化的格子。
    local changed=false
    for i,row in ipairs(rows) do
        local currentRow=current[i]
        for column=1,6 do
            if not sameBagEntry(currentRow[column],row[column]) then
                currentRow[column]=row[column]
                changed=true
            end
        end
    end
    if changed then list:Refresh() end
end

function M.RefreshBag()
    if not M.bagList then return end
    local entries={}
    local pending=0
    local view=require("hero_gear_view")
    local model=view.state()
    if model then
        for _,item in ipairs(model.pending) do
            entries[#entries+1]={hero=true,kind="equipment",id=item.id,quality=item.quality,level=item.level,
                icon=icons.Item(item),better=view.delta(model,item.id)>0}
        end
        pending=#model.pending
    end
    table.sort(entries,function(a,b)
        if a.quality~=b.quality then return a.quality>b.quality end
        return a.id<b.id
    end)
    local rows={}
    for i,entry in ipairs(entries) do
        local n=math.floor((i-1)/6)+1
        rows[n]=rows[n] or {};rows[n][(i-1)%6+1]=entry
    end
    while #rows<4 do rows[#rows+1]={} end
    M.bagTitle:SetText('背包 '..pending)
    updateBagRows(M.bagList,rows)
end
return M
