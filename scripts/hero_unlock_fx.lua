-- 新功能先播仙侠解锁横幅，再由 hero_guide 接手。已开放的旧档不补播。
local UI=require("urhox-libs/UI")
local routes=require("hero_guide_routes")
local features=require("hero_forecast_config")
local fx=require("hero_loot_fx")
local M={}
local order={}
local function add(id,fid,name,skill,icon)
    order[#order+1]={id=id,fid=fid,skill=skill,icon=icon,name=name or features[fid].name}
end
local skills=require("hero_skill_config")
local first=require("hero_skill").byId[1050]
add(150,2,first.name,first)
local new={}
for id,skill in pairs(routes.newSkills) do new[skill.id]=id end
for _,sk in ipairs(skills.active) do
    if new[sk.id] then add(new[sk.id],nil,sk.name,sk) end
end
for _,v in ipairs({
    {180,4},{220,18},{230,3},{160,6},{190,8},{210,5},{165,11},{310,54},
    {161,nil,"天魔入侵",nil,"image/monster_atlas_spine/icon/038.png"},
    {250,15},{270,14},{280,13},{348,79},{952,193},{300,46},{166,82},{339,84},
    {369,88},{164,153},{948,178},{163,123},{162,138},{934,165},{939,166},
    {358,87},{1016,38}
}) do add(v[1],v[2],v[3],nil,v[5]) end
table.sort(order,function(a,b)return a.id<b.id end)

function M.priority(id)
    return id==180 or id==220 or id==230
end

function M.observe(s,flags)
    if not s.opened then
        s.opened,s.notices={},{}
        for _,v in ipairs(order) do s.opened[v.id]=flags[v.id] or false end
        return
    end
    for _,v in ipairs(order) do
        local id=v.id
        if flags[id] and not s.opened[id] then
            s.opened[id]=true
            -- 方案随首个神通开放，保留方案入口的手动教学，不再连播两次。
            if not (id==166 and flags[150]) and (tonumber(s.main.heroGuide[tostring(id)]) or 1)>0 then
                -- 首宠、擂台和羽翼紧接任务赠品。只提前到未展示的后续神通之前。
                local pos=#s.notices+1
                if M.priority(id) then
                    for i=s.notice and 2 or 1,#s.notices do
                        if routes.newSkills[s.notices[i].id] then pos=i;break end
                    end
                    if routes.newSkills[s.newGuide] and not s.follow then
                        -- 横幅已播过，等任务教学后只恢复手势。
                        table.insert(s.notices,pos,{id=s.newGuide,resume=true})
                        s.newGuide,s.missingSince=nil,nil
                    end
                end
                table.insert(s.notices,pos,v)
            end
        end
    end
end

local function decoration(panel)
    local w=require("hero_library_widgets")
    require("hero_realm_skin").ornament(panel,360,210,420,340,function(_,_,g)
        nvgBeginPath(g)
        nvgCircle(g,210,170,170)
        nvgFillPaint(g,nvgRadialGradient(g,210,170,46,170,
            nvgRGBA(107,245,214,220),nvgRGBA(31,179,193,0)))
        nvgFill(g)
    end)
    local ring=w.art(panel,"fx_ring",360,210,223)
    ring:Animate{duration=2.1,keyframes={[0]={opacity=0,rotate=-36},[.16]={opacity=1,rotate=-15},
        [1]={opacity=1,rotate=12}}}
    for _,side in ipairs({-1,1}) do
        local cloud=w.cloud(panel,360+side*172,241,151,72,side<0)
        cloud:Animate{duration=.46,keyframes={[0]={opacity=0,translateX=-side*100},
            [1]={opacity=1,translateX=0}}}
        w.art(panel,"fx_mist",360+side*218,182,96,48):SetStyle{opacity=.75}
        for i=1,2 do
            local star=w.art(panel,"fx_star",360+side*(94+i*40),142-i*20,16+i*4,24+i*6)
            star:Animate{duration=.8+i*.22,loop=true,keyframes={
                [0]={opacity=.28},[.5]={opacity=1,translateY=-8},[1]={opacity=.28,translateY=0}}}
        end
    end
    fx.play(panel,"efx_common_featopen_lightdot","animation",true,1.5,1.5)
end

local function show(s,v)
    local veil=UI.Panel{id="hero_unlock_notice",position="absolute",left=0,top=0,width="100%",height="100%",
        backgroundColor={0,0,0,166},zIndex=18990,onClick=function() s.dismissNotice=true end}
    local size=s.root:GetAbsoluteLayout()
    local panel=UI.Panel{position="absolute",left=size.w/2-540,top=size.h*.39-315,
        width=1080,height=630,pointerEvents="none"}
    veil:AddChild(panel)
    s.root:AddChild(veil)
    s.root.heroUnlockNotice=veil
    decoration(panel)
    local function label(key,value,y,size,color)
        panel:AddChild(UI.Label{id=key,text=value,position="absolute",left=0,top=y,width=1080,height=90,
            fontSize=size,fontWeight="bold",fontColor=color,textStroke={width=5,color="#34150F"},
            textAlign="center",verticalAlign="middle",pointerEvents="none"})
    end
    label("hero_unlock_title",v.skill and "获得新神通" or "新功能解锁",35,54,"#FFE6A9")
    local tile=UI.Panel{position="absolute",left=453,top=229,width=174,height=172,pointerEvents="none"}
    panel:AddChild(tile)
    if v.skill then require("hero_skill_ui").parts.icon(tile,v.skill.icon,87,86,232)
    elseif v.fid then require("hero_activity_views").featureIcon(tile,v.fid)
    else tile:SetStyle{backgroundImage=v.icon,backgroundFit="contain"} end
    tile:Animate{duration=.32,keyframes={[0]={opacity=0,translateY=35},[1]={opacity=1,translateY=0}}}
    label("hero_unlock_name",v.name,491,49,"#FFFAE7")
    s.notice,s.startNotice=veil,s.age
end

function M.hide(s)
    if not s or not s.notice then return end
    if s.root.heroUnlockNotice==s.notice then s.root.heroUnlockNotice=nil end
    if s.notice.parent then s.notice:Destroy() end
    s.notice,s.dismissNotice,s.outAt=nil,nil,nil
end

-- 插入更优先的弹窗时保留队首，回到征战再播。没有操作时也会自动收起。
function M.tick(s,canShow)
    local v=s.notices[1]
    if not v or not canShow then M.hide(s);return end
    if not s.flags[v.id] or (tonumber(s.store[tostring(v.id)]) or 1)<0 then
        M.hide(s)
        table.remove(s.notices,1)
        return
    end
    if v.resume then
        table.remove(s.notices,1)
        s.newGuide=v.id
        return
    end
    if not s.notice then show(s,v) end
    local age=s.age-s.startNotice
    if not s.outAt and (age>=1.65 or age>=.35 and s.dismissNotice) then
        s.outAt=s.age
        s.notice:Animate{duration=.24,keyframes={[0]={opacity=1},[1]={opacity=0}}}
    end
    if not s.outAt or s.age-s.outAt<.25 then return true end
    M.hide(s)
    table.remove(s.notices,1)
    s.newGuide=v.id
end
return M
