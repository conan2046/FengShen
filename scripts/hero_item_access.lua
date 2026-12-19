-- 只列出封神主线能够实际结算的途径。首通复用掉落解析，不消耗随机数。
local stages=require("hero_gear_sources")
local drops=require("hero_drops")
local resources=require("hero_resources")
local rules=require("hero_resources_config").rules
local view=require("hero_reward_view")
local M={}
local rewardsByJob={}

-- 由首通表生成每个组的连续关卡区间，按职业只解析一次每个固定奖励组。
local function nextFirstClear(job,first,id)
    local cache=rewardsByJob[job] or {}
    rewardsByJob[job]=cache
    local best
    for group,spans in pairs(stages) do
        if spans[#spans]>=first then
            local items=cache[group]
            if not items then
                items={}
                for _,grant in ipairs(drops.fixed({group},job)) do
                    if grant.count>0 then items[grant.itemId]=true end
                end
                cache[group]=items
            end
            if items[id] then
                local lo,hi=1,#spans//2
                while lo<hi do
                    local mid=(lo+hi)//2
                    if spans[mid*2]<first then lo=mid+1 else hi=mid end
                end
                local nextStage=math.max(first,spans[lo*2-1])
                if not best or nextStage<best then best=nextStage end
            end
        end
    end
    return best
end

function M.get(state,id)
    local item=view.describe(id)
    item.amount=resources.balance(state,id)
    item.routes={}
    local g=state.gear
    if g then
        if id==rules.crystalItemId then
            local hasGear=#g.pending>0
            item.routes[#item.routes+1]={name="主线战斗",action="装备分解",page=hasGear and "bag" or "battle"}
        end
        local stage=nextFirstClear(state.actor.profession,g.cleared+1,id)
        if stage then
            item.routes[#item.routes+1]={name="主线战斗",action="第"..stage.."关首通",page="battle",stage=stage}
        end
        local pool=require("hero_rune_config").pool
        if id==pool.single[1] or id==pool.coin[1] then
            local day=require("hero_gear_battle").day()
            for _,row in ipairs(require("hero_campaign_drops").preview(state,day)) do
                if row.id==id then
                    local hint=row.limit and ("今日 "..row.total.."/"..row.limit) or ("第"..row.stage.."关起")
                    item.routes[#item.routes+1]={name="主线额外掉落",action=hint,page="battle",stage=row.stage}
                    break
                end
            end
        end
    end
    return item
end
return M
