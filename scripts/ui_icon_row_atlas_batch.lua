-- 虚拟列表行：将同一行的技能／装备符文图标合批；底框先画，角标仍由原控件绘制。
local Mesh=require('ui_atlas_batch')
local M={}

function M.Attach(UI,row,width,height,options)
    options=options or {}
    local underlay=UI.Panel{position='absolute',left=0,top=0,width=width,height=height,pointerEvents='none'}
    local view=UI.Panel{position='absolute',left=0,top=0,width=width,height=height,pointerEvents='none'}
    row:AddChild(underlay);row:AddChild(view)
    local batch,retry,dirty=nil,0,true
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
        if name then return (options.tree and 'tree_' or 'skill_')..name end
        name=path:match('^image/equipment_runes_v1/([^/]+)%.png$')
        if name then return 'rune_'..name end
    end
    function underlay:Render(nvg)
        oldUnderlayRender(self,nvg)
        if batch and batch.ready then
            for _,entry in ipairs(entries) do
                if entry.active and isVisible(entry.cell) and isVisible(entry.frame) then entry.frameRender(entry.frame,nvg) end
            end
        end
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
                if batch and offscreenTime>=2 then batch:Destroy();batch=nil;self.atlasBatch_=nil;dirty=true end
                return
            end
            offscreenTime=0
        end
        if not batch then
            retry=retry-1;if retry>0 then return end;retry=15
            local count=0
            for _,entry in ipairs(entries) do
                if isVisible(entry.cell) and isVisible(entry.icon) and keyFor(entry.icon.props.backgroundImage or '') then count=count+1 end
            end
            if count<2 then return end
            batch=Mesh.New(self,{sheet='icons',width=width+16,height=height,pad=8,rejectOverlap=true})
            if not batch then return end
            self.atlasBatch_=batch;dirty=true
        end
        local outer=UI.GetVisualRect(self)
        local sx,sy=outer.w/width,outer.h/height
        if sx<=0 or sy<=0 then batch.ready=false;dirty=true;return end
        for _,entry in ipairs(entries) do
            local icon,cell=entry.icon,entry.cell
            if (icon.animation_ and icon.animation_.active) or (icon.transitions_ and #icon.transitions_>0)
                or (cell.animation_ and cell.animation_.active) or (cell.transitions_ and #cell.transitions_>0) then
                batch.ready=false;dirty=true;return
            end
        end
        if outer.w~=lastW or outer.h~=lastH then dirty=true;lastW,lastH=outer.w,outer.h end
        if not dirty then batch:Update();return end
        local frames={}
        for _,entry in ipairs(entries) do
            local icon=entry.icon;local props=icon.props;local rp=icon.renderProps_ or {}
            local key=isVisible(entry.cell) and isVisible(icon) and keyFor(props.backgroundImage or '')
            entry.active=key~=nil
            if key then
                local r=UI.GetVisualRect(icon)
                local x,y=(r.x-outer.x)/sx,(r.y-outer.y)/sy
                local w,h=r.w/sx,r.h/sy
                local tint=rp.imageTint or props.imageTint or {255,255,255,255}
                local opacity=rp.opacity or props.opacity or 1
                frames[#frames+1]={key=key,x=x,y=y,w=w,h=h,
                    color={tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*opacity)}}
            end
        end
        dirty=false
        if #frames<2 then batch.ready=false;return end
        batch:SetFrames(frames,width);batch:Update()
    end
    function view:Destroy() if batch then batch:Destroy() end;oldDestroy(self) end
    function view:AddIcon(icon,frame,cell)
        local entry={icon=icon,frame=frame,cell=cell,frameRender=frame.Render}
        entries[#entries+1]=entry
        local iconRender,iconStyle,iconVisible=icon.Render,icon.SetStyle,icon.SetVisible
        local frameStyle,cellStyle,cellVisible=frame.SetStyle,cell.SetStyle,cell.SetVisible
        function icon:Render(nvg) if not (batch and batch.ready and entry.active) then iconRender(self,nvg) end end
        function frame:Render(nvg) if not (batch and batch.ready and entry.active) then entry.frameRender(self,nvg) end end
        function icon:SetStyle(style) if batch then batch.ready=false end;dirty=true;return iconStyle(self,style) end
        function frame:SetStyle(style) if batch then batch.ready=false end;dirty=true;return frameStyle(self,style) end
        function cell:SetStyle(style) if batch then batch.ready=false end;dirty=true;return cellStyle(self,style) end
        function icon:SetVisible(visible) if batch then batch.ready=false end;dirty=true;return iconVisible(self,visible) end
        function cell:SetVisible(visible) if batch then batch.ready=false end;dirty=true;return cellVisible(self,visible) end
    end
    return view
end
return M
