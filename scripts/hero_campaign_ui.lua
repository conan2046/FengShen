local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local tile=require("hero_icon")
local view=require("hero_reward_view")
local ink={82,41,19,255}
local white={255,247,210,255}
local function put(root,o,x,y,w,h)
    o:SetStyle{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,width=w*1.5,height=h*1.5}
    root:AddChild(o)
    return o
end
local function label(str,n,col,stroke)
    return UI.Label{text=str,fontSize=n,fontWeight="bold",lineHeight=1.1,fontColor=col or ink,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none",
        textStroke=stroke and {width=3,color=stroke}}
end
local function button(parent,id,x,y,w,h,txt,cb)
    local b=put(parent,UI.Panel{id=id,borderRadius=12,borderWidth=3,borderColor={139,53,25,255},
        backgroundGradient={type="linear",direction="to-bottom",from={221,74,35,255},to={151,31,19,255}},
        onClick=cb},x,y,w,h)
    put(b,label(txt,h>=60 and 35 or 22,white,"#792010"),w/2,h/2,w,h)
    return b
end
local function card(parent,x,y,w,h,opt)
    local c=put(parent,UI.Panel{backgroundFit="sliced",backgroundImage="image/fengshen_ui/panel_sliced.png",
        backgroundSlice={90,112,90,112},onClick=function()end},x,y,w,h)
    c.RenderSlicedImage=opt.renderSlices
    return c
end
local function item(parent,id,x,y,size,count,stage,limit,total)
    local v=view.describe(id)
    local panel=put(parent,UI.Panel{id=(count and "boss_first_" or "boss_daily_")..id,
        alignItems="center",justifyContent="center",borderRadius=9,borderWidth=5,
        borderColor=v.border,backgroundColor=v.base},x,y,size,size)
    panel:AddChild(tile("rewards",v.icon,(size-10)*1.5))
    if count then
        put(panel,label(tostring(count),25,white,"#331608"),size-22,size-15,45,32)
    elseif limit then
        put(parent,label(total.."/"..limit,#tostring(limit)>4 and 16 or 21,{164,52,27,255}),x,y+53,106,28)
    else
        put(panel,UI.Panel{backgroundColor={26,14,6,106},borderRadius=4},size/2-3,size/2-3,size-7,size-7)
        put(panel,UI.Panel{backgroundImage=GD.cfg.assets.ui_skill_slot_lock,backgroundFit="contain"},size-18,12,33,33)
        put(parent,label("第"..stage.."关",19,{148,48,28,255}),x,y+53,100,28)
    end
end
local M={}
local entry,overlay
function M.mounted() return entry~=nil end
function M.opened() return overlay~=nil end
function M.clear()
    if overlay then overlay:Destroy();overlay=nil end
    if entry then entry:Destroy();entry=nil end
end

local function powerText(value)
    local units={"万","亿","兆","京","垓"}
    local n=(#value-1)//4
    if #value<=8 or not units[n] then return value end
    local digits=#value-4*n
    return value:sub(1,digits).."."..value:sub(digits+1,digits+2)..units[n]
end

function M.ready(opt,rt,stage,entryOnly)
    if entry then return end
    local buttonEntry
    local function close()
        if buttonEntry~=entry then return end
        if overlay then overlay:Destroy();overlay=nil end
        entry:SetVisible(true)
    end
    local function open()
        if overlay or buttonEntry~=entry or not rt:canEnterBoss() then return end
        local state=require("hero_resource_save").read(GD.main)
        local rows=require("hero_campaign_drops").preview(state,require("hero_gear_battle").day())
        local row=require("hero_campaign").get(stage)
        entry:SetVisible(false)
        local model,src=require("gameui").CreateBossPreview(stage)
        local name
        for _,v in ipairs(require("monster_atlas_spine_catalog")) do
            if src:find(v[2],1,true) then name=v[3];break end
        end
        overlay=UI.Panel{id="hero_campaign_challenge",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
            zIndex=410,backgroundColor={13,8,4,166},onClick=close}
        opt.root:AddChild(overlay)
        local top=card(overlay,360,552,623,843,opt)
        local mid=311.5
        put(top,label("首领挑战  ·  第"..stage.."关",35),mid,41,500,64)
        put(top,UI.Panel{id="boss_close",backgroundImage="image/xmfs_btn_08.png",backgroundFit="contain",onClick=close},583,42,30,30)
        local scene=put(top,UI.Panel{borderRadius=12,overflow="hidden",backgroundImage="image/fengshen_ui/approved_background.png",
            backgroundFit="cover",borderWidth=2,borderColor={182,119,64,255}},mid,301,581,439)
        local banner=put(scene,UI.Panel{backgroundColor={89,44,19,186},borderRadius=5},290.5,44,409,46)
        put(banner,label(name or "魔族首领",29,white),204.5,23,360,44)
        put(scene,model,290.5,248,470,260)
        local p=put(scene,UI.Panel{backgroundImage=GD.cfg.assets.ui_hud_wave,backgroundFit="fill"},290.5,398,273,59)
        put(p,label("战力  "..powerText(row.power),30,{255,223,126,255},"#6C260C"),136.5,29,230,50)
        local rank=put(scene,UI.Panel{overflow="hidden",onClick=function()close();require("gameui").ShowPage("rank")end},533,387,80,80)
        put(rank,UI.Panel{backgroundImage=GD.cfg.assets.ui_tab_rank,backgroundFit="contain",pointerEvents="none"},40,40,76,82)
        put(rank,label("封神榜",21,white,"#50210D"),40,65,80,28)
        local rewards=put(top,UI.Panel{backgroundColor={122,66,23,32},borderRadius=11},mid,623,581,181)
        local heading=put(rewards,UI.Panel{backgroundColor={255,249,221,168}},290.5,30,560,39)
        put(heading,label("首通奖励",26),280,19.5,300,39)
        local grants=require("hero_drops").fixed(require("hero_gear").stage(stage).first,state.actor.profession)
        for i,g in ipairs(grants) do item(rewards,g.itemId,290.5+(i-(#grants+1)/2)*126,112,95,g.count) end
        button(top,"boss_challenge",mid,765,177,66,"挑战",function()
            if buttonEntry==entry and rt:challengeBoss() then M.clear() end
        end)
        local daily=card(overlay,360,1071,625,196,opt)
        put(daily,label("每日战利品随关卡进度解锁",25),312.5,34,566,42)
        put(daily,UI.Panel{backgroundColor={114,59,20,23},borderRadius=6},312.5,113,581,121)
        for i,v in ipairs(rows) do
            item(daily,v.id,312.5+(i-3)*109.6,106,80,nil,v.stage,v.limit,v.total)
        end
    end
    entry=button(opt.root,"hero_boss_entry",608,126,147,48,"挑战首领",open)
    entry:SetStyle{zIndex=250}
    buttonEntry=entry
    if not entryOnly then open() end
end
return M
