-- 缩放后的进化界面资源：固定边缘，仅伸缩中间；切片顺序为上、右、下、左。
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

-- 极短的进度条要缩小两端，避免两个固定端盖互相覆盖；始终使用原始高度。
function M.Render(self,nvg,handle,iw,ih,l,slice,radius,tint,opacity)
    local top,right,bottom,left=slice[1],slice[2],slice[3],slice[4]
    local fx=(left+right)>0 and math.min(1,l.w/(left+right)) or 1
    local fy=(top+bottom)>0 and math.min(1,l.h/(top+bottom)) or 1
    local sx={0,left,iw-right,iw};local sy={0,top,ih-bottom,ih}
    local dx={l.x,l.x+left*fx,l.x+l.w-right*fx,l.x+l.w}
    local dy={l.y,l.y+top*fy,l.y+l.h-bottom*fy,l.y+l.h}
    local alpha=opacity~=nil and opacity or 1
    local color=tint and nvgRGBA(tint[1],tint[2],tint[3],math.floor((tint[4] or 255)*alpha)) or nil
    nvgSave(nvg);nvgIntersectScissor(nvg,l.x,l.y,l.w,l.h)
    for row=1,3 do for col=1,3 do
        local sw,sh=sx[col+1]-sx[col],sy[row+1]-sy[row]
        local dw,dh=dx[col+1]-dx[col],dy[row+1]-dy[row]
        if sw>0 and sh>0 and dw>0 and dh>0 then
            local xscale,yscale=dw/sw,dh/sh
            local x,y=dx[col]-sx[col]*xscale,dy[row]-sy[row]*yscale
            local paint=color and nvgImagePatternTinted(nvg,x,y,iw*xscale,ih*yscale,0,handle,color)
                or nvgImagePattern(nvg,x,y,iw*xscale,ih*yscale,0,handle,alpha)
            nvgBeginPath(nvg)
            nvgRect(nvg,dx[col]-0.5,dy[row]-0.5,dw+1,dh+1)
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
