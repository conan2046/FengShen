-- 同层图标的离屏图集合批。保留原控件作为资源未就绪、重叠或失败时的回退。
local Mesh=require('ui_atlas_batch')
local M={}

function M.Attach(UI,bar,width,height,options)
    options=options or {}
    local sheet=options.sheet or 'common'
    local pattern=options.pattern or '^image/fengshen_ui/(nav_.+)%.png$'
    local view=UI.Panel{id=options.id or 'nav_atlas_batch',position='absolute',left=0,top=(options.top or 0)-20,
        width=width,height=height+40,pointerEvents='none'}
    bar:AddChild(view)
    local batch
    local retry=0
    local icons={}
    local oldUpdate,oldRender,oldDestroy=view.Update,view.Render,view.Destroy
    local dirty=true
    local lastW,lastH
    function view:Render(nvg)
        oldRender(self,nvg)
        if batch and batch.ready and not batch:Draw(nvg,self:GetAbsoluteLayout()) then batch.ready=false;dirty=true end
    end
    function view:Update(dt)
        if oldUpdate then oldUpdate(self,dt) end
        local outer=UI.GetVisualRect(self)
        if options.clip then
            local clip=UI.GetVisualRect(options.clip)
            if outer.y+outer.h<=clip.y or outer.y>=clip.y+clip.h then
                if batch then batch:Destroy();batch=nil;self.atlasBatch_=nil;dirty=true end
                return
            end
        end
        if not batch then
            retry=retry-1
            if retry>0 then return end
            retry=15
            batch=Mesh.New(self,{sheet=sheet,width=width+16,height=height+40,pad=8,rejectOverlap=true})
            if not batch then return end
            self.atlasBatch_=batch
        end
        local sx,sy=outer.w/width,outer.h/(height+40)
        if sx<=0 or sy<=0 then batch.ready=false;dirty=true;return end
        if outer.w~=lastW or outer.h~=lastH then
            dirty=true;lastW,lastH=outer.w,outer.h
        end
        if not dirty then batch:Update();return end
        local frames={}
        for _,icon in ipairs(icons) do
            local props=icon.props;local rp=icon.renderProps_ or {}
            local path=props.backgroundImage or ''
            local key=path:match(pattern)
            if key and sheet=='common' then key='image__fengshen_ui__'..key end
            local entry=key and batch.sheet:GetFrameByKey(key)
            if not entry then batch.ready=false;return end
            local r=UI.GetVisualRect(icon)
            local x,y=(r.x-outer.x)/sx,(r.y-outer.y)/sy
            local w,h=r.w/sx,r.h/sy
            local ratio=entry.sourceSize.w/entry.sourceSize.h
            if w/h>ratio then local adjusted=h*ratio;x=x+(w-adjusted)/2;w=adjusted
            else local adjusted=w/ratio;y=y+(h-adjusted)/2;h=adjusted end
            local tint=rp.imageTint or props.imageTint or {255,255,255,255}
            local opacity=rp.opacity or props.opacity or 1
            local color={tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*opacity)}
            frames[#frames+1]={key=key,x=x,y=y,w=w,h=h,color=color}
        end
        if #frames==0 then batch.ready=false;return end
        dirty=false
        batch:SetFrames(frames,width)
        batch:Update()
    end
    function view:Destroy() if batch then batch:Destroy() end;oldDestroy(self) end
    function view:AddIcon(icon)
        icons[#icons+1]=icon
        local render,setStyle=icon.Render,icon.SetStyle
        function icon:Render(nvg) if not batch or not batch.ready then render(self,nvg) end end
        function icon:SetStyle(style) if batch then batch.ready=false end;dirty=true;return setStyle(self,style) end
    end
    return view
end
return M
