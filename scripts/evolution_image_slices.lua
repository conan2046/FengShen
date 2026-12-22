-- 共用九宫绘制与进化界面切片表。切片顺序为上、右、下、左。
local M={}
local slices={
    Button_Evolve_Normal={20,20,20,20}, Button_Evolve_Pressed={20,20,20,20}, Button_Evolve_Disabled={20,20,20,20},
    Button_Feed_Normal={20,20,20,20}, Button_Feed_Pressed={20,20,20,20}, Button_Feed_Disabled={20,20,20,20},
    Button_PickerConfirm_Normal={16,16,16,16},
    Divider_Columns_Default={20,0,20,0}, Divider_Details_Default={0,16,0,16},
    Panel_MaterialPicker_Default={34,34,34,34}, Panel_Materials_Default={16,16,16,16},
    Progress_Fill_Full={0,14,0,14}, Progress_Fill_Normal={0,14,0,14},
    Progress_Preview_Stripes={0,16,0,16}, Progress_Track_Full={0,17,0,17}, Progress_Track_Normal={0,17,0,17},
}

-- 目标比两端之和更小时等比缩小两端，共用同一个分界点。
function M.axis(start,length,first,last)
    if first+last>length and first+last>0 then
        local mid=start+length*first/(first+last)
        return {start,mid,mid,start+length}
    end
    return {start,start+first,start+length-last,start+length}
end

function M.Render(self,nvg,handle,iw,ih,l,slice,radius,tint,opacity)
    local top,right,bottom,left=slice[1] or 0,slice[2] or 0,slice[3] or 0,slice[4] or 0
    local sx={0,left,iw-right,iw};local sy={0,top,ih-bottom,ih}
    local dx=M.axis(l.x,l.w,left,right)
    local dy=M.axis(l.y,l.h,top,bottom)
    M.Draw(nvg,handle,iw,ih,sx,sy,dx,dy,tint,opacity)
end

-- 相邻矩形共用一条边，直接拼接。关闭矩形自身的抗锯齿，避免分数缩放时
-- 每个切口都混入背景色；透明底框也只绘制一次。纹理采样与后续控件不变。
function M.Draw(nvg,handle,iw,ih,sx,sy,dx,dy,tint,opacity,center)
    local alpha=opacity~=nil and opacity or 1
    local color=tint and nvgRGBA(tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*alpha)) or nil
    nvgSave(nvg)
    nvgShapeAntiAlias(nvg,0)
    for row=1,3 do for col=1,3 do
        local sw,sh=sx[col+1]-sx[col],sy[row+1]-sy[row]
        local dw,dh=dx[col+1]-dx[col],dy[row+1]-dy[row]
        local u,v=sx[col],sy[row]
        if center and col==2 and row==2 then
            u,v,sw,sh=sx[1]+center[1],sy[1]+center[2],center[3],center[4]
        end
        if sw>0 and sh>0 and dw>0 and dh>0 then
            local xscale,yscale=dw/sw,dh/sh
            local x,y=dx[col]-u*xscale,dy[row]-v*yscale
            local paint=color and nvgImagePatternTinted(nvg,x,y,iw*xscale,ih*yscale,0,handle,color)
                or nvgImagePattern(nvg,x,y,iw*xscale,ih*yscale,0,handle,alpha)
            nvgBeginPath(nvg)
            nvgRect(nvg,dx[col],dy[row],dw,dh)
            nvgFillPaint(nvg,paint);nvgFill(nvg)
        end
    end end
    nvgRestore(nvg)
end

function M.Attach(widget,name)
    local slice=slices[name]
    if slice then
        widget:SetStyle{backgroundFit='sliced',backgroundSlice=slice}
        widget.RenderSlicedImage=M.Render
    end
    return widget
end
return M
