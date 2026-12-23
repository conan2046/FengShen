-- 虚拟列表行：将同一行的技能／装备符文图标合批；底框先画，角标仍由原控件绘制。
local Mesh=require('ui_atlas_batch')
local M={}

function M.Attach(UI,row,width,height,options)
    options=options or {}
    local underlay=UI.Panel{position='absolute',left=0,top=0,width=width,height=height,pointerEvents='none'}
    local view=UI.Panel{position='absolute',left=0,top=0,width=width,height=height,pointerEvents='none'}
    row:AddChild(underlay);row:AddChild(view)
    local batch,frameBatch,batchSheet,retry,dirty=nil,nil,nil,0,true
    local entries={}
    local oldUnderlayRender=underlay.Render
    local oldUpdate,oldRender,oldDestroy=view.Update,view.Render,view.Destroy
    local lastW,lastH,offscreenTime=nil,nil,0
    local function isVisible(widget)
        local current=widget
        while current and current~=row do
            if not current:IsVisible() or current.props.visibility=='hidden' then return false end
            current=current.parent
        end
        return true
    end
    local function keyFor(path)
        local name=path:match('^image/skill_icons/([^/]+)%.png$')
        if name then return (options.tree and 'tree_' or 'skill_')..name,'icons' end
        name=path:match('^image/equipment_runes_v1/([^/]+)%.png$')
        if name and name~='shortcut' then
            local group,key=require('equipment_icons').GemFrame(name)
            return key,group
        end
        name=path:match('^image/(Skill_Gen_[1-6])%.png$')
        if name then return 'gem_'..name,'skill_gems' end
    end
    local function frameKeyFor(path)
        local name=path:match('^image/(ui_dikuang_icon_0[1-8])%.png$')
        return name and 'frame_'..name
    end
    function underlay:Render(nvg)
        oldUnderlayRender(self,nvg)
        if frameBatch and frameBatch.ready and not frameBatch:Draw(nvg,self:GetAbsoluteLayout()) then frameBatch.ready=false end
    end
    function view:Render(nvg)
        oldRender(self,nvg)
        if batch and batch.ready and not batch:Draw(nvg,self:GetAbsoluteLayout()) then batch.ready=false end
    end
    function view:Update(dt)
        if oldUpdate then oldUpdate(self,dt) end
        if options.clip then
            local r,c=UI.GetVisualRect(row),UI.GetVisualRect(options.clip)
            if r.x+r.w<=c.x or r.x>=c.x+c.w or r.y+r.h<=c.y or r.y>=c.y+c.h then
                offscreenTime=offscreenTime+(dt or 0)
                if batch and offscreenTime>=2 then
                    batch:Destroy();batch=nil;batchSheet=nil;self.atlasBatch_=nil
                    if frameBatch then frameBatch:Destroy();frameBatch=nil;self.frameBatch_=nil end
                    dirty=true
                end
                return
            end
            offscreenTime=0
        end
        if not batch then
            retry=retry-1;if retry>0 then return end;retry=15
            local count,sheet=0,nil
            for _,entry in ipairs(entries) do
                if isVisible(entry.cell) and isVisible(entry.icon) then
                    local key,group=keyFor(entry.icon.props.backgroundImage or '')
                    if key then
                        if sheet and sheet~=group then return end
                        sheet=group;count=count+1
                    end
                end
            end
            if count<2 then return end
            batch=Mesh.New(self,{sheet=sheet,width=width+16,height=height,pad=8,rejectOverlap=true})
            if not batch then return end
            batchSheet=sheet
            frameBatch=Mesh.New(underlay,{sheet='icons',width=width+16,height=height,pad=8,rejectOverlap=true})
            self.frameBatch_=frameBatch
            self.atlasBatch_=batch;dirty=true
        end
        local outer=UI.GetVisualRect(self)
        local sx,sy=outer.w/width,outer.h/height
        if sx<=0 or sy<=0 then batch.ready=false;if frameBatch then frameBatch.ready=false end;dirty=true;return end
        for _,entry in ipairs(entries) do
            local icon,cell=entry.icon,entry.cell
            if (icon.animation_ and icon.animation_.active) or (icon.transitions_ and #icon.transitions_>0)
                or (cell.animation_ and cell.animation_.active) or (cell.transitions_ and #cell.transitions_>0) then
                batch.ready=false;if frameBatch then frameBatch.ready=false end;dirty=true;return
            end
        end
        if outer.w~=lastW or outer.h~=lastH then dirty=true;lastW,lastH=outer.w,outer.h end
        if not dirty then batch:Update();if frameBatch then frameBatch:Update() end;return end
        local frames,qualityFrames={},{}
        for _,entry in ipairs(entries) do
            local icon=entry.icon;local props=icon.props;local rp=icon.renderProps_ or {}
            local key,group
            if isVisible(entry.cell) and isVisible(icon) then key,group=keyFor(props.backgroundImage or '') end
            if key and group~=batchSheet then
                batch:Destroy();batch=nil;batchSheet=nil;self.atlasBatch_=nil
                if frameBatch then frameBatch:Destroy();frameBatch=nil;self.frameBatch_=nil end
                dirty=true;retry=0;return
            end
            entry.active=key~=nil
            local frame=entry.frame
            local frameKey=isVisible(entry.cell) and isVisible(frame) and frameKeyFor(frame.props.backgroundImage or '')
            entry.frameActive=frameKey~=nil
            if frameKey and frameBatch then
                local fr=UI.GetVisualRect(frame)
                if fr.w<=0 or fr.h<=0 then batch.ready=false;frameBatch.ready=false;dirty=true;return end
                local fp,frp=frame.props,frame.renderProps_ or {}
                local tint=frp.imageTint or fp.imageTint or {255,255,255,255}
                local opacity=frp.opacity or fp.opacity or 1
                qualityFrames[#qualityFrames+1]={key=frameKey,x=(fr.x-outer.x)/sx,y=(fr.y-outer.y)/sy,
                    w=fr.w/sx,h=fr.h/sy,color={tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*opacity)}}
            end
            if key then
                local r=UI.GetVisualRect(icon)
                local x,y=(r.x-outer.x)/sx,(r.y-outer.y)/sy
                local w,h=r.w/sx,r.h/sy
                if w<=0 or h<=0 then batch.ready=false;if frameBatch then frameBatch.ready=false end;dirty=true;return end
                local tint=rp.imageTint or props.imageTint or {255,255,255,255}
                local opacity=rp.opacity or props.opacity or 1
                frames[#frames+1]={key=key,x=x,y=y,w=w,h=h,
                    color={tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*opacity)}}
            end
        end
        dirty=false
        if frameBatch then
            if #qualityFrames>=2 then frameBatch:SetFrames(qualityFrames,width);frameBatch:Update() else frameBatch.ready=false end
        end
        if #frames<2 then batch.ready=false;return end
        batch:SetFrames(frames,width);batch:Update()
    end
    function view:Destroy() if batch then batch:Destroy() end;if frameBatch then frameBatch:Destroy() end;oldDestroy(self) end
    function view:AddIcon(icon,frame,cell)
        local entry={icon=icon,frame=frame,cell=cell,frameRender=frame.Render}
        entries[#entries+1]=entry
        local iconRender,iconStyle,iconVisible=icon.Render,icon.SetStyle,icon.SetVisible
        local frameStyle,frameVisible,cellStyle,cellVisible=frame.SetStyle,frame.SetVisible,cell.SetStyle,cell.SetVisible
        function icon:Render(nvg) if not (batch and batch.ready and entry.active) then iconRender(self,nvg) end end
        function frame:Render(nvg) if not (frameBatch and frameBatch.ready and entry.frameActive) then entry.frameRender(self,nvg) end end
        local function invalidate() if batch then batch.ready=false end;if frameBatch then frameBatch.ready=false end;dirty=true end
        function icon:SetStyle(style) invalidate();return iconStyle(self,style) end
        function frame:SetStyle(style) invalidate();return frameStyle(self,style) end
        function cell:SetStyle(style) invalidate();return cellStyle(self,style) end
        function icon:SetVisible(visible) invalidate();return iconVisible(self,visible) end
        function frame:SetVisible(visible) invalidate();return frameVisible(self,visible) end
        function cell:SetVisible(visible) invalidate();return cellVisible(self,visible) end
    end
    return view
end
return M
