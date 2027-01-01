-- 复用 TextField 的输入法、剪贴板、选区和 UTF-8 长度限制，只替换多行排版和光标定位。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
return function(field)
    local cached,limit,lines,top,mouseY=nil,0,{},1,0
    local face=Theme.FontFace("sans","normal")
    local size=Theme.FontSize(field.props.fontSize)
    local pitch=math.ceil(size*1.32)
    local function layout(s,width)
        if s==cached and limit==width then return end
        cached,limit,lines=s,width,{}
        local function line(first)
            ---@type number[]
            local widths={0}
            local l={first=first,text="",w=widths}
            lines[#lines+1]=l
            return l
        end
        local l=line(0)
        local n=0
        for _,code in utf8.codes(s) do
            if code==10 then l=line(n+1)
            else
                local ch=utf8.char(code)
                local w=UI.MeasureTextWidth(l.text..ch,size,face)
                if w>width and l.text~="" then
                    l=line(n)
                    w=UI.MeasureTextWidth(ch,size,face)
                end
                l.text=l.text..ch
                l.w[#l.w+1]=w
            end
            n=n+1
        end
    end
    local function rowFor(pos)
        for i=#lines,1,-1 do if lines[i].first<=pos then return i end end
        return 1
    end
    local function nearest(row,x)
        for i=2,#row.w do
            if x<(row.w[i-1]+row.w[i])/2 then return row.first+i-2 end
        end
        return row.first+#row.w-1
    end
    local function offset(row,pos)
        return row.w[math.max(1,math.min(#row.w,pos-row.first+1))]
    end
    for _,name in ipairs({"OnPointerDown","OnClick","DragUpdateSelection_","OnDoubleTap","OnLongPressStart"}) do
        local original=field[name]
        field[name]=function(self,e)
            if e and e.y then mouseY=e.y end
            return original(self,e)
        end
    end
    function field:GetCursorPosFromX(x)
        local l=self:GetAbsoluteLayoutForHitTest()
        layout(self:GetValue(),l.w-42)
        local i=top+math.floor((mouseY-l.y-10)/pitch)
        return nearest(lines[math.max(1,math.min(i,#lines))],x-l.x-21)
    end
    local keyDown=field.OnKeyDown
    function field:OnKeyDown(key)
        if key==KEY_RETURN or key==KEY_KP_ENTER then self:OnTextInput("\n");return end
        if (key==KEY_UP or key==KEY_DOWN) and #lines>0 then
            local pos=self.state.cursorPos
            local i=rowFor(pos)
            local dest=lines[i+(key==KEY_UP and -1 or 1)]
            self:ClearSelection()
            if dest then self:SetState({cursorPos=nearest(dest,offset(lines[i],pos)),cursorBlink=true}) end
            return
        end
        keyDown(self,key)
    end
    function field:Render(ctx)
        local l=self:GetAbsoluteLayout()
        local s=self:GetValue()
        layout(s,l.w-42)
        local pos=self.state.cursorPos
        local cur=rowFor(pos)
        local visible=math.max(1,math.floor((l.h-18)/pitch))
        if self.state.focused then top=math.max(1,math.min(top,cur));top=math.max(top,cur-visible+1)
        else top=1 end
        local a,b=0,0
        if self:HasSelection() then a,b=self:GetSelectionRange() end
        nvgSave(ctx)
        nvgBeginPath(ctx);nvgRoundedRect(ctx,l.x,l.y,l.w,l.h,16)
        nvgFillColor(ctx,nvgRGBA(255,254,251,255));nvgFill(ctx)
        nvgStrokeColor(ctx,self.state.focused and nvgRGBA(67,141,196,255) or nvgRGBA(157,196,220,255))
        nvgStrokeWidth(ctx,3);nvgStroke(ctx)
        nvgIntersectScissor(ctx,l.x+5,l.y+4,l.w-10,l.h-8)
        nvgFontFace(ctx,face);nvgFontSize(ctx,size);nvgTextAlign(ctx,NVG_ALIGN_LEFT+NVG_ALIGN_MIDDLE)
        local x=l.x+21
        for i=top,math.min(#lines,top+visible-1) do
            local r,y=lines[i],l.y+11+(i-top+.5)*pitch
            local left,right=offset(r,a),offset(r,b)
            if right>left then
                nvgBeginPath(ctx);nvgRect(ctx,x+left,y-pitch/2,right-left,pitch)
                nvgFillColor(ctx,nvgRGBA(172,218,247,255));nvgFill(ctx)
            end
            nvgFillColor(ctx,s=="" and nvgRGBA(110,144,167,255) or nvgRGBA(34,70,98,255))
            nvgText(ctx,x,y,s=="" and self.props.placeholder or r.text,nil)
            if i==cur and self.state.focused and self.state.cursorBlink then
                nvgBeginPath(ctx);nvgRect(ctx,x+offset(r,pos),y-size/2,2,size);nvgFill(ctx)
            end
        end
        nvgRestore(ctx)
    end
    return field
end
