-- 显示原上升图标，同时裁掉箭头头部底边多出的横向描边。
local UI=require('urhox-libs/UI')
local M={}

function M.Create(size,props)
    props=props or {}
    props.width=size;props.height=size;props.pointerEvents='none'
    local root=UI.Panel(props)
    local scale=size/35
    local width=24*scale
    local left=(size-width)/2
    local cut=13*scale
    local stemLeft=6*scale
    local function section(x,y,w,h,imageX,imageY)
        local clip=UI.Panel{position='absolute',left=x,top=y,width=w,height=h,
            overflow='hidden',pointerEvents='none'}
        clip:AddChild(UI.Panel{position='absolute',left=imageX,top=imageY,width=width,height=size,
            backgroundImage='image/zl_ys_03.png',backgroundFit='fill',pointerEvents='none'})
        root:AddChild(clip)
    end
    section(left,0,width,cut,0,0)
    section(left+stemLeft,cut,12*scale,size-cut,-stemLeft,-cut)
    return root
end

return M
