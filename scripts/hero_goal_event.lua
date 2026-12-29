-- 活动共用的领奖流程。各活动独立提供开放日、计数和存档布局。
local drops=require("hero_drops")
local coupon=require("hero_coupon_config").id
local function tab(r) return r.goal and 2 or r.cond and 1 or 3 end
local function grants(row)
    return drops.fixed({row.group},require("hero_skill_config").job,{season=0})
end

return function(event,context,measure,count,mark)
    local rows,prefix=event.cfg.rows,event.prefix
    event.grants,event.coupon,event.byId=grants,coupon,{}
    for _,r in ipairs(rows) do event.byId[r.id]=r end
    local function snapshot(st,pets,write)
        local v=context(st,pets,write)
        if event.cfg.point then v.points=tonumber(st.items[tostring(event.cfg.point)]) or 0 end
        v.coupons=tonumber(st.items[tostring(coupon)]) or 0
        return v
    end
    local function progress(v,r)
        if r.goal then return v.points,r.goal end
        if r.cost then return v.coupons,r.cost end
        return measure(v,r)
    end
    function event.red(st,pets)
        if not event.visible(st) then return false end
        local v=snapshot(st,pets)
        -- 先查礼包和积分，避免频繁重建七日目标的灵宠列表。
        for i=#rows,1,-1 do
            local r=rows[i]
            if (not r.day or r.day<=v.days) and count(v.s,r)<(r.limit or 1) then
                local have,goal=progress(v,r)
                if have>=goal then return true end
            end
        end
        return false
    end
    function event.view(st,pets)
        local v=snapshot(st,pets)
        v.claimed,v.rows,v.red,v.tabs=0,{},{{},{},{}},{}
        v.totals,v.taken={0,0,0},{0,0,0}
        for _,r in ipairs(rows) do
            local n=count(v.s,r)
            local got=n>=(r.limit or 1)
            local have,goal=progress(v,r)
            local ready=not got and have>=goal and (not r.day or r.day<=v.days)
            local k=tab(r)
            v.totals[k]=v.totals[k]+1
            if got then v.claimed=v.claimed+1;v.taken[k]=v.taken[k]+1 end
            if ready then v.tabs[k]=true;v.red[k][r.day or 1]=true end
            v.rows[#v.rows+1]={r=r,tab=k,got=got,ready=ready,have=have,goal=goal,count=n}
        end
        return v
    end
    -- 批领仅覆盖当前任务或累计页，绝不代扣礼包。
    function event.apply(st,req,change,pets)
        assert(event.visible(st),event.name.."尚未开放或已领完")
        local v=snapshot(st,pets,true)
        local selected={}
        if req.kind==prefix.."All" then
            local page=event.persistent and req.index or 1
            assert(math.type(req.index)=="integer" and req.index>=1 and req.index<=(event.persistent and 2 or v.days),"目标尚未开放")
            for _,r in ipairs(rows) do
                if tab(r)==page and (event.persistent or r.day==req.index) and count(v.s,r)==0 then
                    local have,goal=progress(v,r)
                    if have>=goal then selected[#selected+1]=r end
                end
            end
            assert(#selected>0,"暂无可领取任务")
        else
            local r=assert(event.byId[req.id],"目标不存在")
            assert(not r.day or r.day<=v.days,"目标日期尚未开放")
            local n=count(v.s,r)
            assert(n<(r.limit or 1),"已经领取")
            local have,goal=progress(v,r)
            if r.cost and r.cost>0 then
                assert(req.kind==prefix.."Exchange" and req.cost==r.cost,"请重新确认兑换")
                if (r.limit or 1)>1 then assert(req.bought==n,"兑换次数已变化") end
                assert(have>=goal,"广告券不足")
                change(st,coupon,-r.cost)
            else
                assert(req.kind==prefix.."Claim" and have>=goal,"尚未达成")
            end
            selected[1]=r
        end
        local result,byId={},{}
        for _,r in ipairs(selected) do
            local items=grants(r)
            if event.resolve then event.resolve(st,r,items) end
            for _,g in ipairs(items) do
                local id=g.itemId
                if not byId[id] then byId[id]=g;result[#result+1]=g
                else byId[id].count=byId[id].count+g.count end
            end
            mark(v.s,r)
        end
        return result
    end
    return event
end
