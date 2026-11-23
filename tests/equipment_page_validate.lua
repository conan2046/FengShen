-- 在游戏 UI 根节点上运行隔离装备状态，不写玩家存档。
local root, screen, sample, state
local function click(id)
    local node=root:FindById(id)
    V.assert(node~=nil, '存在控件 '..id)
    if node and node.props.onClick then node.props.onClick();return true end
    return false
end
V.atFrame(120,function()
    local UI=require('urhox-libs/UI')
    local E=require('equipment')
    root=UI.GetRoot()
    V.assert(root~=nil,'游戏 UI 根节点存在')
    if not root then return end
    state=assert(E.NewState());state.realm=11;state.quality=3
    local draws=0
    local rng={float=function() draws=draws+1;return draws==1 and 0.99 or 0.01 end}
    sample=assert(E.Generate(state,rng,'ui-validation'))
    assert(E.Equip(state,sample.id))
    state.materials.enhance=100
    local operations={enhance=E.Enhance,unlockSocket=E.UnlockSocket,remove=E.Remove,
        insert=E.Insert,equip=E.Equip,unequip=E.Unequip,lock=E.ToggleLock,dismantle=E.Dismantle,
        breakthrough=E.Breakthrough,quality=E.UpgradeQuality,meditation=E.ToggleMeditation}
    screen=require('equipment_page')
    screen.Open{root=root,sw=1080,sh=1920,pageTop=1000,pageHeight=760,
        getState=function() return state end,change=function(action,...) return operations[action](state,...) end}
    V.assert(root:FindById('equipment_page_slot_'..sample.slot)~=nil,'装备槽按配置生成')
    V.assert(root:FindById('equipment_page_enhance')~=nil,'默认页有强化入口')
    V.assert(root:FindById('equipment_page_gem')~=nil,'默认页有宝石入口')
end)
V.atFrame(145,function()
    if not root then return end
    if click('equipment_page_enhance') then
        V.assert(root:FindById('equipment_page_enhance')==nil,'强化页隐藏强化入口')
        V.assert(root:FindById('equipment_page_gem')==nil,'强化页隐藏宝石入口')
        click('equipment_page_action')
        V.assert(sample.enhancement==1,'强化按钮作用于装备实例')
        click('equipment_page_return')
    end
end)
V.atFrame(170,function()
    if not root then return end
    if click('equipment_page_gem') then
        V.assert(root:FindById('equipment_page_gem')==nil,'宝石页隐藏宝石入口')
        V.assert(root:FindById('equipment_page_enhance')==nil,'宝石页隐藏强化入口')
        V.assert(root:FindById('equipment_page_socket_4')~=nil,'第四个展示位置存在')
        V.assert(#sample.sockets<=3,'保持当前孔位规则')
        click('equipment_page_return')
        V.assert(root:FindById('equipment_page_enhance')~=nil,'关闭返回装备默认页')
    end
end)
