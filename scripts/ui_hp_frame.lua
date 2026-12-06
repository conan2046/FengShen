-- 血条使用一张源图：左右端固定，中段只横向拉伸；同宽度共享离屏网格。
local Mesh=require('ui_atlas_batch')
local M={}
local batches={}
local edge,height=13,26

local function update(width)
    local state=batches[width]
    if not state then state={retry=0};batches[width]=state end
    local frame=time.frameNumber
    if state.lastFrame==frame then return state.batch end
    state.lastFrame=frame
    if not state.batch then
        state.retry=state.retry-1
        if state.retry>0 then return end
        state.retry=15
        local batch=Mesh.New(nil,{sheetPath='image/hp_frame_slices.json',width=width+16,height=height,pad=8,rejectOverlap=true})
        if not batch then return end
        if not batch:SetFrames({
            {key='left',x=0,y=0,w=edge,h=height},
            {key='center',x=edge,y=0,w=width-edge*2,h=height},
            {key='right',x=width-edge,y=0,w=edge,h=height},
        },width) then batch:Destroy();return end
        state.batch=batch
    end
    state.batch:Update()
    return state.batch
end

function M.Attach(widget,width)
    local oldUpdate,oldRender=widget.Update,widget.Render
    widget:SetStyle{backgroundFit='sliced',backgroundSlice={0,edge,0,edge}}
    function widget:Update(dt)
        if oldUpdate then oldUpdate(self,dt) end
        self.hpFrameBatch_=update(width)
    end
    function widget:Render(nvg)
        local batch=batches[width] and batches[width].batch
        if not (batch and batch.ready and batch:Draw(nvg,self:GetAbsoluteLayout())) then oldRender(self,nvg) end
    end
end
return M
