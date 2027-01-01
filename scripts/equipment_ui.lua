-- 装备掉落对比、天命等级与关卡选择。
local UI = require('urhox-libs/UI')
local GD = require('gamedata')
local E = require('equipment')
local Detail = require('equipment_detail_ui')
local M = {}
local effectNames = {hpBudget='生命',atkBudget='攻击',defBudget='防御',crit='暴击',
    speed='速度',accuracy='命中',evasion='闪避',lifesteal='吸血',slotSkillLevel='对应技能等级',
    slashDamage='烈阳斩伤害',flameDamage='焚天诀伤害',shieldEffect='护盾效果',
    healEffect='治疗效果',damage='伤害',basicDamage='普攻伤害',slashBonusVsBurning='烈阳斩对灼烧伤害',
    basicDamageVsBurning='普攻对灼烧伤害',meteorDamage='陨星坠伤害',bloodDamage='血爆伤害',
    critDamage='暴击伤害',thornsDamage='受击反伤',healSkillLevel='治疗技能等级',
    meteorCritChance='陨星坠暴击率',bloodLifesteal='血爆吸血率',speedWhileShielded='持盾时速度',
    healWhileShielded='持盾时治疗效果',lowHpMoveSpeed='生命<='..tostring(E.rules.lowHpThresholdBp/100)..'%时移动速度',
    shieldDuration='护盾持续时间',flameDuration='焚天诀灼烧持续时间',petDamage='宠物伤害'}

local function label(text, size, color)
    return UI.Label{text=text,fontSize=size or 25,fontColor=color or {241,232,214,255},flexShrink=0}
end
local function button(text, width, handler, id)
    local b=UI.Panel{id=id,width=width,height=54,flexShrink=0,backgroundColor={86,67,42,255},
        borderWidth=1,borderColor={190,157,99,255},justifyContent='center',alignItems='center',onClick=handler}
    local caption=label(text,23)
    b:AddChild(caption)
    if text~='×' then Detail.StyleActionButton(b,caption,text~='取消') end
    return b
end
local function definition(rows, id)
    for _, row in ipairs(rows) do if row.id==id then return row end end
end
function M.OpenLayerSelect(options)
    if not options.changeLayer or not options.layerInfo then return end
    if M.layerOverlay then M.layerOverlay:Destroy() end
    local current,best=options.layerInfo()
    local w=math.min(760,options.sw-48);local h=420
    local overlay=UI.Panel{id='equipment_layer_overlay',position='absolute',left=0,top=0,width=options.sw,height=options.sh,
        zIndex=380,backgroundColor={0,0,0,190}}
    local panel=UI.Panel{position='absolute',left=(options.sw-w)/2,top=(options.sh-h)/2,width=w,height=h,
        backgroundColor={29,27,26,255},padding=24,gap=14,borderWidth=2,borderColor={190,157,99,255}}
    panel:AddChild(label('选择已到达的关卡',30))
    local campaign=require("hero_campaign")
    panel:AddChild(label('当前 '..campaign.label(current)..'    最高 '..campaign.label(best),24))
    panel:AddChild(label('从所选关卡第 1 波开始，最高进度保留。',22))
    local field=UI.TextField{id='equipment_layer_input',value=campaign.label(current),placeholder='输入关卡，如 1-3',maxLength=9,
        width=w-48,height=54,fontSize=26}
    panel:AddChild(field)
    local status=label('',21,{255,170,120,255})
    status.id='equipment_layer_status';status.props.id='equipment_layer_status';panel:AddChild(status)
    local function submit()
        local layer=campaign.parseLabel(field:GetValue())
        if not layer then status:SetText('请输入已到达的关卡，如 1-3');return end
        local ok,message=options.changeLayer(layer)
        if ok then overlay:Destroy();M.layerOverlay=nil else status:SetText(message or '关卡切换失败') end
    end
    field.props.onSubmit=submit
    local actions=UI.Row{height=54,gap=12,flexShrink=0}
    actions:AddChild(button('前往关卡',190,submit,'equipment_layer_confirm'))
    actions:AddChild(button('取消',150,function() overlay:Destroy();M.layerOverlay=nil end))
    panel:AddChild(actions);overlay:AddChild(panel);options.root:AddChild(overlay);M.layerOverlay=overlay
end
local function affixInfo(item,affix)
    local row=definition(E.config.affixes,affix.id)
    if not row then return end
    local name=effectNames[row.effect] or row.effect
    local attr=E.rules.effectAttributes[row.effect]
    local n=attr and math.floor(E.AffixAmount(item,row,affix.value)+0.5) or affix.value
    local value=attr and GD.fmtNum(n) or (row.unit=='bp' and (tostring(n/100)..'%') or tostring(n))
    return name,value,n,attr
end

local comparison=require("hero_compare")
M.World=require("hero_world_ui")
function M.QueueRecommendations(items,origin) comparison.enqueue(items,origin) end
function M.ClearRecommendations() comparison.clear() end
function M.TickRecommendations(options)
    if not options or not options.root or Detail.overlay then return end
    comparison.tick(options,affixInfo)
end
function M.ComparingDrop() return comparison.active() end
return M
