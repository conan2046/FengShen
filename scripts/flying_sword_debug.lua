-- 临时御剑位置调试：仅驻留本次运行，不修改存档。
local M = {}

function M.Reset(tune)
    tune.x, tune.y, tune.scale = -35, 35, 1.6
    return tune
end

function M.Build(UI, scene, tune)
    local panel = UI.Panel { id='sword_tune_panel', position='absolute', right=10, top=54,
        width=430, height=175, zIndex=99, backgroundColor={20,30,45,235}, borderRadius=10 }
    local label = UI.Label { position='absolute', left=8, top=5, width=414, height=35,
        fontSize=21, fontColor={255,255,255,255}, textAlign='center', pointerEvents='none' }
    local function refresh()
        label:SetText(string.format('飞剑 X:%+d  Y:%+d  大小:%d%%', tune.x, tune.y, math.floor(tune.scale*100+0.5)))
    end
    panel:AddChild(label)
    local function button(id,text,x,y,fn)
        panel:AddChild(UI.Button { id=id, text=text, position='absolute', left=x, top=y,
            width=98, height=50, fontSize=21, onClick=function() fn(); refresh() end })
    end
    button('sword_tune_left','左',6,43,function() tune.x=tune.x-5 end)
    button('sword_tune_right','右',112,43,function() tune.x=tune.x+5 end)
    button('sword_tune_up','上',218,43,function() tune.y=tune.y-5 end)
    button('sword_tune_down','下',324,43,function() tune.y=tune.y+5 end)
    button('sword_tune_smaller','缩小',6,102,function() tune.scale=math.max(0.4,tune.scale-0.1) end)
    button('sword_tune_larger','放大',112,102,function() tune.scale=math.min(3,tune.scale+0.1) end)
    button('sword_tune_reset','重置',218,102,function() M.Reset(tune) end)
    button('sword_tune_close','收起',324,102,function() panel:SetVisible(false) end)
    scene:AddChild(panel)
    panel:SetVisible(false)
    local open = UI.Button { id='sword_tune_open', text='飞剑调试', position='absolute',
        right=10, top=2, width=155, height=48, fontSize=21, zIndex=99,
        onClick=function() refresh(); panel:SetVisible(true) end }
    scene:AddChild(open)
    open:SetVisible(false)
    refresh()
    return {button=open,panel=panel}
end

function M.SetVisible(state, visible)
    if not state then return end
    state.button:SetVisible(visible == true)
    if not visible then state.panel:SetVisible(false) end
end

return M
