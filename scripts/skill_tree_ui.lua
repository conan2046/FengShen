-- 技能树关系展示：数据和连线仅用于界面预览，不修改技能书、战斗或存档。
local UI = require('urhox-libs/UI')
local IconRowAtlasBatch = require('ui_icon_row_atlas_batch')
local M = {}
local rules = require('skill_tree_rules')
local groups = rules.groups
local ink = {94,48,23,255}
local lineActive = {164,113,48,255}
local lineInactive = {141,129,114,255}
local boardWidth, iconSize, frameSize = 904, 96, 111
local nameOffset = iconSize + (frameSize - iconSize) / 2 + 2
local lineStartOffset = nameOffset + 28 + 2
local state = {}
local layoutFiles={'execute','wind','counter','guard','blood'}

local function line(board, x1, y1, x2, y2, active)
    local left, top = math.floor(math.min(x1,x2)), math.floor(math.min(y1,y2))
    board:AddChild(UI.Panel {position='absolute',left=left,top=top,
        width=math.max(4,math.ceil(math.abs(x2-x1))+4),height=math.max(4,math.ceil(math.abs(y2-y1))+4),
        borderRadius=0,
        backgroundColor=active and lineActive or lineInactive,pointerEvents='none'})
end

local function render(groupIndex, preserveScroll)
    local gd, group = state.options.data, groups[groupIndex]
    local run = gd.session.run
    local tree=gd.main.skillTree
    M.RefreshPoints()
    local previousY = preserveScroll and select(2, state.scroll:GetScroll()) or nil
    state.group = groupIndex
    for i, tab in ipairs(state.tabs) do
        tab:SetStyle {backgroundColor=i==groupIndex and {190,73,42,255} or {241,217,177,255}}
        state.labels[i]:SetStyle {fontColor=i==groupIndex and {255,255,255,255} or ink}
    end
    state.board:ClearChildren()
    local index, owned, equipped = {}, {}, {}
    for _, skill in ipairs(gd.cfg.skills.list) do
        index[skill.familyId] = index[skill.familyId] or {}
        index[skill.familyId][skill.quality] = skill
    end
    if run then
        for _, e in ipairs(run.bag or {}) do owned[e.skillId] = e.uid or true end
        for _, sid in pairs(run.equip or {}) do if gd.skillsById[sid] then equipped[sid] = true end end
    end
    ---@type number[][]
    local positions=state.positions[groupIndex] or group.pos
    local maxY = 0
    for _, p in ipairs(positions) do maxY = math.max(maxY,p[2]) end
    local gradeHeight = maxY * 1.25 + 150
    local boardHeight = #gd.qList * gradeHeight + 30
    state.board:SetStyle {height=boardHeight}
    local nodes, latest, latestOrder = {}, nil, -1
    for qi, q in ipairs(gd.qList) do
        local ybase=(qi-1)*gradeHeight
        local dividerColor={207,173,136,255}
        for _, part in ipairs({{26,boardWidth/2-80},{boardWidth/2+54,boardWidth/2-80}}) do
            state.board:AddChild(UI.Panel {position='absolute',left=part[1],top=ybase+19,
                width=part[2],height=2,borderRadius=0,backgroundColor=dividerColor,pointerEvents='none'})
        end
        nodes[qi]={}
        for i, familyId in ipairs(group.ids) do
            local sk=index[familyId] and index[familyId][q.id]
            if sk then
                local x=boardWidth*positions[i][1]
                local y=ybase+positions[i][2]*1.25
                local level=rules.Level(tree,sk.id)
                local prerequisites=rules.Prerequisites(gd,tree,sk.id)
                nodes[qi][i]={skill=sk,x=x,y=y,q=q,level=level,unlocked=level>0 or prerequisites,
                    owned=not not (level>0 or owned[sk.id] or equipped[sk.id])}
                local order=qi*100000000+(tree.updated[sk.id] or 0)
                if level>0 and order>latestOrder then
                    latest, latestOrder = nodes[qi][i], order
                end
            end
        end
    end
    local function connect(sources, target, dividerY)
        if not target or #sources==0 then return end
        local endY=target.y-2
        local startY=0
        for _, s in ipairs(sources) do startY=math.max(startY,s.y+lineStartOffset) end
        local mid=(startY+endY)/2
        if dividerY then
            -- 跨品质连线绕过居中品质名，避免线条压住文字。
            local s=sources[1]
            local bendY=(startY+dividerY-20)/2
            local crossX=boardWidth/2+74
            local belowY=dividerY+22
            local active=s.level>=rules.maxLevel
            line(state.board,s.x,startY,s.x,bendY,active)
            line(state.board,s.x,bendY,crossX,bendY,active)
            line(state.board,crossX,bendY,crossX,belowY,active)
            line(state.board,crossX,belowY,target.x,belowY,active)
            line(state.board,target.x,belowY,target.x,endY,active)
            return
        end
        for _, s in ipairs(sources) do
            local sy=s.y+lineStartOffset
            line(state.board,s.x,sy,s.x,mid,s.level>=rules.prerequisiteLevel)
            line(state.board,s.x,mid,target.x,mid,s.level>=rules.prerequisiteLevel)
        end
        line(state.board,target.x,mid,target.x,endY,target.unlocked)
    end
    for qi=1,#gd.qList do
        for i=1,4 do
            local sources={}
            for _, edge in ipairs(group.edges) do
                if edge[2]==i and nodes[qi][edge[1]] then sources[#sources+1]=nodes[qi][edge[1]] end
            end
            if i==1 and qi>1 and nodes[qi-1][group.bridge] then sources[#sources+1]=nodes[qi-1][group.bridge] end
            connect(sources,nodes[qi][i],i==1 and qi>1 and (qi-1)*gradeHeight+19 or nil)
        end
    end
    for qi,q in ipairs(gd.qList) do
        state.board:AddChild(UI.Label {position='absolute',left=0,top=(qi-1)*gradeHeight+4,
            width=boardWidth,height=30,text=q.name,textAlign='center',fontSize=21,
            fontColor={166,113,67,255},pointerEvents='none'})
    end
    for qi, row in ipairs(nodes) do
        local ybase=(qi-1)*gradeHeight
        local grade=UI.Panel{position='absolute',left=0,top=ybase,width=boardWidth,height=gradeHeight,pointerEvents='box-none'}
        state.board:AddChild(grade)
        local iconBatch=IconRowAtlasBatch.Attach(UI,grade,boardWidth,gradeHeight,{tree=true,clip=state.scroll})
        for i=1,4 do
            local n=row[i]
            if n then
                local button=UI.Panel {position='absolute',left=n.x-iconSize/2,top=n.y-ybase,
                    width=iconSize,height=iconSize,backgroundColor={0,0,0,0}}
                local frame=UI.Panel {position='absolute',left=(iconSize-frameSize)/2,top=(iconSize-frameSize)/2,
                    width=frameSize,height=frameSize,backgroundImage=n.q.frame,backgroundFit='fill',pointerEvents='none'}
                local icon=UI.Panel {position='absolute',left=0,top=0,width=iconSize,height=iconSize,
                    backgroundImage=n.skill.icon,backgroundFit='fill',borderRadius=8,
                    pointerEvents='none'}
                button:AddChild(frame);button:AddChild(icon)
                button:AddChild(UI.Panel {position='absolute',left=0,top=0,width=iconSize,height=iconSize,
                    borderRadius=8,borderWidth=3,borderColor=n.q.rgba,pointerEvents='none'})
                -- 满足前置只表示可以学习；Lv0 尚未学习，不使用已学习的高亮表现。
                if n.level == 0 then
                    button:AddChild(UI.Panel {position='absolute',left=0,top=0,width=iconSize,height=iconSize,
                        backgroundColor={35,35,35,175},borderRadius=8,pointerEvents='none'})
                end
                if n.level > 0 then
                    button:AddChild(UI.Label {position='absolute',right=0,bottom=0,
                        text='Lv'..n.level,fontSize=19,fontWeight='bold',fontColor={255,255,255,255},
                        textStroke={width=3,color='#000000'},pointerEvents='none'})
                end
                if n.owned then
                    state.options.bindDrag(button,n.skill)
                else
                    button.props.onClick=function(self)
                        local l=self:GetAbsoluteLayoutForHitTest()
                        if l then state.options.showSkill(n.skill.id,l.x+l.w/2,l.y+l.h/2,l.h) end
                    end
                end
                grade:AddChild(button)
                iconBatch:AddIcon(icon,frame,button)
                if gd.session.mode=='main' and tree.points-(state.pendingPoints or 0)>=rules.cost
                    and rules.CanUpgrade(gd,tree,n.skill.id) then
                    -- 原加号中心保持不变：图像放大 2/3，点击区域宽高各为原来的两倍。
                    local plus=UI.Panel {position='absolute',left=n.x+iconSize/2-32,top=n.y-ybase-32,
                        width=72,height=72,backgroundColor={0,0,0,0},
                        justifyContent='center',alignItems='center'}
                    plus:AddChild(UI.Panel {width=60,height=60,backgroundImage=state.options.plusImage,
                        backgroundFit='contain',pointerEvents='none'})
                    plus.props.onClick=function()
                        local ok,result=gd.UpgradeTreeSkill(n.skill.id)
                        if ok then render(state.group,true) else state.options.notify(result) end
                    end
                    grade:AddChild(plus)
                end
                grade:AddChild(UI.Label {position='absolute',left=n.x-115,top=n.y-ybase+nameOffset,
                    width=230,height=28,text=n.skill.name,
                    fontSize=21,fontColor=ink,fontWeight='bold',textAlign='center',pointerEvents='none'})
            end
        end
    end
    local target=previousY or (latest and math.max(0,latest.y-220) or 0)
    state.scroll:SetScrollDirect(0,math.min(target,math.max(0,boardHeight-540)))
end

function M.Build(options)
    state={options=options,tabs={},labels={},positions={}}
    -- 各流派的四个位置在独立 JSON 中编辑，运行时按品质复制并保留连线规则。
    for groupIndex,name in ipairs(layoutFiles) do
        local layout,layoutErr=UI.LoadJSON('ui/skill-tree-layout-'..name..'.ui.json')
        assert(layout,'加载技能树节点布局失败: '..tostring(layoutErr))
        local root=assert(layout:GetRoot())
        local positions={}
        for i=1,4 do
            local node=assert(layout:Find('skill_node_'..i),'技能树布局缺少节点 '..i)
            positions[i]={((tonumber(node.props.left) or 0)+iconSize/2)/boardWidth,
                (tonumber(node.props.top) or 0)/1.25}
        end
        state.positions[groupIndex]=positions
    end
    local page=options.page
    local instance,err=UI.LoadJSON('ui/skill-tree-page.ui.json')
    assert(instance,'加载技能树 UI 失败: '..tostring(err))
    local function find(id) return assert(instance:Find(id),'技能树 UI 缺少 '..id) end
    local contentFrame=UI.Panel{id='skill_content_frame',position='absolute',left=45,top=76,width=988,height=660,
        backgroundImage='image/fengshen_ui/skill_content_panel_128.png',backgroundFit='sliced',
        backgroundSlice={16,16,16,16},borderWidth=3,borderColor={195,151,106,255},borderRadius=18,
        boxShadow={{x=0,y=3,blur=6,color={104,71,39,65}}},pointerEvents='none'}
    if options.renderSlices then contentFrame.RenderSlicedImage=options.renderSlices end
    page:AddChild(contentFrame)
    state.treeFrame=UI.Panel{id='skill_tree_inner_frame',position='absolute',left=65,top=145,width=948,height=558,
        backgroundImage='image/fengshen_ui/skill_content_panel_128.png',backgroundFit='sliced',
        backgroundSlice={16,16,16,16},borderWidth=3,borderColor={197,155,113,255},borderRadius=16,
        boxShadow={{x=0,y=2,blur=5,color={104,71,39,50}}},pointerEvents='none'}
    if options.renderSlices then state.treeFrame.RenderSlicedImage=options.renderSlices end
    page:AddChild(state.treeFrame)
    page:AddChild(assert(instance:GetRoot()))
    find('skill_tree_title'):SetVisible(false)
    state.pointsBadge=find('skill_tree_points')
    state.pointsBadge.props.onClick=function() options.showPointTip(state.pointsBadge) end
    state.pointsIcon=find('skill_tree_points_icon')
    state.pointsLabel=find('skill_tree_points_value')
    local valueBox=find('skill_tree_points_value_box')
    state.pointsFlash=options.attachPointFlash(valueBox)
    local reset=find('skill_tree_reset')
    reset:SetStyle{backgroundImage=options.resetImage}
    reset.props.onClick=options.reset
    for i,g in ipairs(groups) do
        local tab=find('skill_tree_tab_'..i)
        local tabLabel=find('skill_tree_tab_label_'..i)
        tabLabel:SetText(g.name);tab.props.onClick=function() render(i) end
        state.tabs[i]=tab;state.labels[i]=tabLabel
    end
    state.scroll=find('skill_tree_scroll')
    options.setupScroll(state.scroll)
    state.board=find('skill_tree_board')
    page:SetVisible(false)
    return page
end

function M.OnShown() render(state.group or 1) end
function M.SetTreeContentVisible(visible)
    for _, tab in ipairs(state.tabs or {}) do tab:SetVisible(visible) end
    if state.scroll then state.scroll:SetVisible(visible) end
    if state.treeFrame then state.treeFrame:SetVisible(visible) end
end
function M.Refresh() if state.board then render(state.group or 1,true) end end
function M.RefreshPoints()
    if state.pointsLabel and state.options.data.main then
        local count=state.options.data.main.skillTree.points-(state.pendingPoints or 0)
        state.pointsLabel:SetText(tostring(math.max(0,count)))
    end
end
function M.BeginPendingPoints(count)
    state.pendingPoints=(state.pendingPoints or 0)+(count or 0)
    M.RefreshPoints()
end
function M.EndPendingPoints(count)
    state.pendingPoints=math.max(0,(state.pendingPoints or 0)-(count or 0))
    M.RefreshPoints()
end
function M.CancelPendingPoints() state.pendingPoints=0; M.RefreshPoints() end
function M.PointIcon() return state.pointsIcon end
function M.PulsePoints()
    if not state.pointsBadge then return end
    if state.pointsFlash then state.pointsFlash:Play() end
    state.pointsBadge:StopAnimation()
    state.pointsBadge:SetStyle {scale=1}
    state.pointsBadge:Animate {keyframes={[0]={scale=1},[0.45]={scale=1.15},[1]={scale=1}},
        duration=0.24,easing='easeOut',fillMode='backwards'}
end
return M
