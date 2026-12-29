-- 普通房先抽装备再按有效击杀逐怪抽战利品，两者共用存档中的战斗随机状态。
local config=require("hero_campaign_drops_config")
local M={}
local function range(stage)
    local rows=config.ranges
    local lo,hi=1,#rows
    while lo<hi do
        local mid=(lo+hi)//2
        if rows[mid].last<stage then lo=mid+1 else hi=mid end
    end
    assert(stage>=1 and stage<=rows[lo].last,"主线战利品未配置")
    return rows[lo]
end

local function limit(base,bonus)
    if base then return base+base*bonus//10000 end
end
function M.preview(state,day)
    local g=state.gear
    local highest=math.min(g.cleared+1,require("hero_campaign").last)
    local rule=range(highest)
    local daily=g.daily
    local bonus=require("hero_library").privilege(state,14)
    local rows={}
    for _,v in ipairs(config.items) do
        local total=daily and daily.day==day and daily.counts[tostring(v.id)] or 0
        rows[#rows+1]={id=v.id,stage=v.stage,limit=limit(rule.limits[v.id],bonus),total=total}
    end
    return rows
end

function M.settle(st,req,change,balance)
    local g=st.gear
    local rule=range(g.stage)
    if #rule.groups==0 then return end
    local drops=require("hero_drops")
    if not g.daily or g.daily.day~=req.day then g.daily={day=req.day,counts={}} end
    local counts=g.daily.counts
    local bonus=require("hero_library").privilege(st,14)
    for _=1,#req.monsters do
        local rows
        rows,st.random.gear=drops.randomized(rule.groups,st.actor.profession,st.random.gear)
        for _,row in ipairs(rows) do
            local id=row.itemId
            local key=tostring(id)
            local used=counts[key] or 0
            local cap=limit(assert(rule.limits[id],"战利品缺少每日上限"),bonus)
            assert(row.kind=="item","主线额外掉落类型不支持")
            local grant=math.min(row.count,cap-used)
            if id==config.ticket and config.maxOwned>0 then
                grant=math.min(grant,config.maxOwned-balance(st,id))
            end
            if grant>0 then
                change(st,id,grant)
                counts[key]=used+grant
                if st.progress then require("hero_progress").event(st,{type=6,itemId=id,count=grant}) end
            end
        end
    end
end
return M
