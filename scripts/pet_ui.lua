-- 灵宠页面接入。列表、详情、招募与图鉴由 hero_pet_ui 管理。
local UI = require('urhox-libs/UI')
local GD = require('gamedata')
local page = require("hero_fullscreen")
local roster=require("hero_pet_roster")
local screen=require("hero_pet_ui")
local entry=require("hero_recruit_entry")
local geo=require("gameui_layout")
local M = {}
function M.StopEntry()
    entry.stop(M.roster)
    if M.roster then screen.leave(M.roster) end
end
function M.OnShown()
    M.StopEntry()
    M.roster.tab,M.roster.offset,M.roster.list,M.roster.mask=1,0,nil,nil
    M.roster.bookOffset=0
    M.Refresh()
end

-- 主线教学只返回当前界面的真实目标。选择、消耗和二次确认仍由玩家操作。
function M.GuideAction(id)
    local c=M.roster
    if not c or not c.view or c.busy then return end
    if c.entry then return nil,nil,true end
    local view=c.view
    local growth=require("hero_pet_growth")
    local function levelReady(v)
        return growth.canLevel(v,GD.main.heroResources.items)
    end
    if c.mask then
        if id==1668 and c.mask.id=="pet_dismiss" then
            if c.mask.petPicked then return "pet_confirm","确认将这只灵宠上阵" end
            return "pet_pick_*","选择要上阵的灵宠"
        end
        local d=c.mask.petDetail
        if not d or id<1670 then return end
        if d.modal then
            if id~=1671 then return end
            if d.modal:FindById("star_confirm") then
                return "star_confirm","材料会永久消耗，核对后再确认"
            end
            return "material_*","选择未上阵的同名灵宠作为材料"
        end
        if id==1670 then
            if d.tab~=1 then return "detail_tab_1","切回升级页" end
            if levelReady(d.v) then return "detail_upgrade","核对精魄消耗，给灵宠升级" end
            return "detail_close","无法升级，请换一只灵宠"
        end
        if not d.v.canStar then return "detail_close","返回选择有同名材料的灵宠" end
        if d.tab~=2 then return "detail_tab_2","切换到升星页" end
        if not d.material then return "detail_material","点此选择同名材料" end
        return "detail_star","升星会消耗所选灵宠，请核对"
    end
    local recruit=id==1669 or #view.all==0 or id==1671 and not view.canStar
    if recruit then
        if c.tab~=2 then
            return "pet_tab_2",id==1671 and "缺少可用同名材料，可前往招募" or "进入灵宠招募"
        end
        local pool=require("hero_companions")
        for i,offer in ipairs(view.record and view.record.offers or {}) do
            local species=pool.items[tonumber(offer.item)]
            if tonumber(offer.bought)==0 and view.jade>=species.price[2]
                and (id~=1671 or view.best[species.id]) then
                return "pet_buy_"..i,"核对引魂玉消耗，点击价格招募"
            end
        end
        if id==1669 then
            for _,offer in ipairs(view.record and view.record.offers or {}) do
                if tonumber(offer.bought)==0 then return "pet_jade","引魂玉不足，点此查看获取途径" end
            end
            return "pet_refresh","本轮已招募完，核对消耗后可刷新"
        end
        return
    end
    if c.tab~=1 then return "pet_tab_1","返回灵宠列表" end
    if id==1668 then return "pet_slot_1","点选主战位，安排灵宠出战" end
    for _,v in ipairs(view.all) do
        if id==1670 and levelReady(v) or id==1671 and v.canStar then
            return "pet_card_"..v.uid,id==1670 and "点开灵宠详情，准备升级" or "点开有同名材料的灵宠",false,c.list
        end
    end
end
function M.Build(options)
    M.StopEntry()
    -- 主界面按 720 宽布局。保留完整遮罩高度，底栏、图鉴和招募共用安全底边。
    local height=options.sh/1.5
    local bottom=height-geo.bottomInset/1.5
    local top=math.max(0,geo.sysTopInset/1.5-8)
    local helpX=659
    if geo.menuBottomInset>0 then
        local left=geo.menuLeftInset and (geo.menuLeftInset-geo.OX)/1.5 or 520
        helpX=math.min(helpX,left-55)
        if helpX<240 then
            helpX=659
            top=math.max(top,geo.menuBottomInset/1.5)
        end
    end
    M.page=page.mount(UI.Panel{id="pet_fullscreen",position="absolute",left=0,top=0,width=1080,
        height=options.sh,onClick=function()end})
    M.home=UI.Panel{position="absolute",left=0,top=0,width=1080,height=options.sh}
    M.page:AddChild(M.home)
    local ctx={root=M.home,opt=options,height=height,bottom=bottom,top=top,helpX=helpX,
        refresh=function()M.Refresh()end}
    local destroy=M.home.Destroy
    function M.home:Destroy()
        entry.stop(ctx)
        screen.leave(ctx)
        destroy(self)
    end
    ctx.trade=function(req)
        if not req.day then req.day=require("hero_gear_battle").day() end
        local ok,result=GD.ChangeHeroResources("companions",ctx.view.seq+1,req)
        if not ok then return false,tostring(result):match("([^:]+)$") end
        if result.duplicate then return false,"灵宠数据已更新" end
        if result.grants then
            require("hero_reward_ui").enqueue(options.root,true,result)
        elseif req.action=="buy" and result.item then
            require("hero_reward_ui").enqueue(options.root,true,{grants={{itemId=result.item,count=1}}})
        end
        options.changed(false)
        return true,result
    end
    ctx.assign=function(slot,uid)
        local ok,why=GD.ChangePet("formation",{slot=slot,uid=uid})
        if ok then
            options.changed(true)
            options.notify("灵宠阵容已更新","success")
        end
        return ok,why
    end
    M.roster=ctx
    return M.page
end

function M.Refresh()
    local c=M.roster
    if not c or c.mask or c.entry or not GD.main or not GD.main.pets then return end
    c.view=roster.read(GD.main.pets,GD.main.heroResources)
    screen.show(c)
end
return M
