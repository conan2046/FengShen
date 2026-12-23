-- 套装编号按已确认的选款顺序固定。每个形态独立展示，不依赖升星或角色。
local UI = require("urhox-libs/UI")
local M = {}

-- w、h 是完整动作的联合边界。各部件按预制体绘制顺序存放
-- {动作名, 初始中心相对联合中心的 X、Y 偏移, 初始宽, 初始高}，Y 向下。
-- 套装 19、22 共享源骨架，分别保留各自的两翼变换。
local sets = {
    [1] = {src="sprites/wings/wings_08.skel", w=1079, h=732,
        {"animation", 0, -22.14, 809.23, 669.37}},
    [2] = {src="sprites/wings/wings_04.skel", w=1153, h=773,
        {"animation", 0, -6.3, 944.69, 611.68}},
    [3] = {src="sprites/wings/wings_01.skel", w=971, h=785,
        {"animation", 0, 12.72, 822.58, 756.09}},
    [4] = {src="sprites/wings/wings_03.skel", w=1083, h=801,
        {"animation", 0, -0.65, 829.32, 669.58}},
    [5] = {src="sprites/wings/wings_05.skel", w=931, h=614,
        {"animation", 0, 10.37, 858.92, 559.23}},
    [6] = {src="sprites/wings/wings_06.skel", w=753, h=779,
        {"animation", 0, -12.49, 684.62, 728.51}},
    [7] = {src="sprites/wings/wings_09.skel", w=997, h=784,
        {"animation", 0, -12.55, 859.76, 656.84}},
    [8] = {src="sprites/wings/selected/efx_wings_fashion_xianyi.skel", w=512, h=301,
        {"right", 5.54, 8.211, 393.084, 235.415}, {"left", 5.54, 8.211, 393.084, 235.415}},
    [9] = {src="sprites/wings/selected/efx_wings_fashion_xianyi2.skel", w=436, h=255,
        {"right", 4.578, -1.153, 330.433, 202.846}, {"left", 4.578, -1.153, 330.433, 202.846}},
    [10] = {src="sprites/wings/selected/efx_wings_fashion_xianyi3.skel", w=533, h=300,
        {"right", 1.829, -10.497, 392.66, 223.524}, {"left", 1.829, -9.394, 392.66, 223.524}},
    [11] = {src="sprites/wings/selected/efx_wings_001_l.skel", w=368, h=224,
        {"right", -9.813, -12.039, 260.13, 95.57}, {"left", -6.928, -15.743, 260.13, 95.57}},
    [12] = {src="sprites/wings/selected/efx_wings_804_1.skel", w=472, h=253,
        {"right", 5.662, -22.251, 322.361, 143.389}, {"left", 5.662, -22.251, 322.361, 143.389}},
    [13] = {src="sprites/wings/selected/efx_wings_804_2.skel", w=517, h=278,
        {"right", 6.462, 3.1, 314.781, 191.738}, {"left", 6.462, 3.1, 314.781, 191.738}},
    [14] = {src="sprites/wings/selected/efx_wings_804_3.skel", w=657, h=320,
        {"right", 18.377, -15.124, 420.264, 222.6}, {"left", 18.377, -15.124, 420.264, 222.6}},
    [15] = {src="sprites/wings/selected/efx_wings_season_1_bar_1.skel", w=323, h=254,
        {"right", -1.29, -1, 342.182, 274}, {"left", -1.29, -1, 342.182, 274}},
    [16] = {src="sprites/wings/selected/efx_wings_season_1_bar_2.skel", w=320, h=255,
        {"right", -1.29, -0.5, 338.958, 274}, {"left", -1.29, -0.5, 338.958, 274}},
    [17] = {src="sprites/wings/selected/efx_wings_season_1_bar_3.skel", w=320, h=252,
        {"right", -1.408, -1, 340.365, 274}, {"left", -1.408, -1, 340.365, 274}},
    [18] = {src="sprites/wings/selected/efx_wings_season_1_sor_1.skel", w=319, h=254,
        {"right", -1.404, -0.499, 339.305, 274.5}, {"left", -1.404, -0.499, 339.305, 274.5}},
    [19] = {src="sprites/wings/selected/efx_wings_season_1_sor_2.skel", w=321, h=255,
        {"right", -1.29, -0.5, 340.02, 274}, {"left", -1.29, -0.5, 340.02, 274}},
    [20] = {src="sprites/wings/selected/efx_wings_season_1_sor_3.skel", w=321, h=255,
        {"right", -1.29, -0.5, 339.509, 274}, {"left", -1.29, -0.5, 339.509, 274}},
    [21] = {src="sprites/wings/selected/efx_wings_season_1_dh_1.skel", w=338, h=258,
        {"right", -1.875, 0.061, 355.954, 273}, {"left", 0.6, -1, 355.954, 273}},
    [22] = {src="sprites/wings/selected/efx_wings_season_1_sor_2.skel", w=336, h=255,
        {"right", -16.468, 0.959, 387.622, 235.092}, {"left", -8.735, -0.5, 340.02, 274}},
    [23] = {src="sprites/wings/selected/efx_wings_season_1_dh_3.skel", w=334, h=255,
        {"right", -1.987, -4.848, 354.945, 274}, {"left", 0.488, -2, 354.945, 274}},
    [24] = {src="sprites/wings/selected/efx_wings_fashion_xihuanlong2.skel", w=614, h=373,
        {"right", -7.678, -11.514, 834.103, 567.477}, {"left", -7.678, -11.514, 834.103, 567.477}},
    [25] = {src="sprites/wings/selected/efx_wings_fashion_xihuanlong1.skel", w=544, h=335,
        {"right", -23.738, 7.239, 970.419, 671.767}, {"left", -23.738, 7.239, 970.419, 671.767}},
    [26] = {src="sprites/wings/selected/efx_wings_fashion_xihuanlong3.skel", w=601, h=341,
        {"right", -3.727, -30.514, 679.292, 613.239}, {"left", -3.727, -30.514, 679.292, 613.239}},
    [27] = {src="sprites/wings/selected/efx_wings_fashion_shuanghua1.skel", w=302, h=180,
        {"right", 0.212, 7.87, 280.443, 153.276}, {"left", 0.212, 7.87, 280.443, 153.276}},
}
M.count = #sets

-- showSet(1..27) 选择套装，showSet(0) 清空。单件和双件都由同一宿主管理。
function M.createBySet(width, height)
    local host = UI.Panel{width=width, height=height, flexShrink=0, pointerEvents="none"}
    local current, models = 0, {}
    local function showSet(id)
        if id == current then return models[1], models[2] end
        local row = sets[id]
        assert(id == 0 or row, "未知羽翼套装 "..tostring(id))
        for i = #models, 1, -1 do
            local model = models[i]
            host:RemoveChild(model)
            model:UnloadSpine()
            models[i] = nil
        end
        current = 0
        if not row then return nil end
        local scale = math.min(width / row.w, height / row.h)
        for i, part in ipairs(row) do
            local w, h = part[4]*scale, part[5]*scale
            -- 部件的初始宽高已包含预制体各轴缩放，展示区域始终按整套等比适配。
            local model = UI.Spine{
                src=row.src, animation=part[1], loop=true, pma=false,
                position="absolute", left=(width-w)/2+part[2]*scale,
                top=(height-h)/2+part[3]*scale, width=w, height=h,
                objectFit="fill", pointerEvents="none",
            }
            models[i] = model
            host:AddChild(model)
        end
        current = id
        return models[1], models[2]
    end
    return host, showSet
end

-- 保留首批展示接口，旧调用仍传原始美术文件编号。
local original = {[0]=0, [8]=1, [4]=2, [1]=3, [3]=4, [5]=5, [6]=6, [9]=7}
function M.create(width, height)
    local host, showSet = M.createBySet(width, height)
    return host, function(artId)
        return showSet(assert(original[artId], "未知羽翼资源 "..tostring(artId)))
    end
end

return M
