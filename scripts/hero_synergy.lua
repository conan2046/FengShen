-- 共鸣记录投入的传奇副本与已领取档位。经验、可领等级与属性均由配置重算。
local cfg=require("hero_synergy_config")
local runes=require("hero_rune_config")
local groups,visible={},{}
local M={cfg=cfg}
for group,spec in ipairs(cfg) do
    visible[group]={}
    for _,id in ipairs(spec.variants) do groups[id]=group end
end
-- 经验兼容历史记录，直接消耗只允许当前阵图显示的符文。
for _,s in ipairs(require("hero_skill_config").active) do
    for _,id in ipairs(s.variants) do
        assert(groups[id]==s.slot,"共鸣组与神通不匹配")
        table.insert(visible[s.slot],id)
    end
end
function M.count(st,id)
    local x=st.skills and st.skills.resonance
    return tonumber(x and x.copies[tostring(id)]) or 0
end
function M.available(st,id)
    local item=st.skills and st.skills.runes and st.skills.runes[tostring(id)]
    if not item or tonumber(item.q)~=4 then return 0 end
    local card=runes.tiers[id*10+4].card
    return tonumber(st.items[tostring(card)]) or 0
end
function M.lit(st,id)
    local x=st.skills and st.skills.resonance
    return M.count(st,id)>0 or tonumber(x and x.lit and x.lit[tostring(id)])==1
end
-- 只记录点亮状态。预览与实际转化都取当前库存，飞升后不会重复兑现。
function M.pending(st,g)
    local total,batch=0,{}
    for _,id in ipairs(visible[g]) do
        local n=M.available(st,id)
        if n>0 and M.lit(st,id) then
            total=total+n
            batch[id]=n
        end
    end
    return total,batch
end
function M.progress(st,group)
    local x=st.skills and st.skills.resonance
    local rank=tonumber(x and x.claimed[tostring(group)]) or 0
    local spec=cfg[group]
    local exp,level=0,0
    for _,id in ipairs(spec.variants) do exp=exp+M.count(st,id)*spec.exp end
    for _,v in ipairs(spec.levels) do
        if exp<v.need then return level,exp,v.need,rank end
        exp=exp-v.need
        level=level+1
    end
    return level,0,0,rank
end
function M.dot(st,group)
    local level,_,need,rank=M.progress(st,group)
    if rank<level then return true end
    if need>0 then
        for _,id in ipairs(visible[group]) do
            if M.available(st,id)>0 then return true end
        end
    end
    return false
end
function M.validate(st)
    local x=st.skills.resonance
    if not x then return end
    for key,v in pairs(x.lit or {}) do
        local id=tonumber(key)
        assert(groups[id] and tostring(id)==key and v==1 and st.skills.runes[key].q==4,"共鸣点亮记录无效")
    end
    for key,n in pairs(x.copies) do
        local id=tonumber(key)
        assert(groups[id] and tostring(id)==key and st.skills.runes[key].q==4
            and math.tointeger(n) and n>=1 and n<=100000,"共鸣投入无效")
    end
    for key,rank in pairs(x.claimed) do
        local group=tonumber(key)
        assert(cfg[group] and tostring(group)==key and math.tointeger(rank)
            and rank>0 and rank<=M.progress(st,group),"共鸣档位无效")
    end
end
function M.apply(st,req,change)
    local g=req.group
    assert(cfg[g],"未知共鸣组")
    local lv,_,need,claimed=M.progress(st,g)
    local x=st.skills.resonance or {copies={},claimed={}}
    st.skills.resonance=x
    if req.action=="lightRune" then
        local id=req.id
        assert(groups[id]==g and need>0 and M.available(st,id)>0 and not M.lit(st,id),"符文已点亮或不可激活")
        x.lit=x.lit or {}
        x.lit[tostring(id)]=1
    elseif req.action=="convertRunes" then
        local total,batch=M.pending(st,g)
        assert(need>0 and batch[req.id] and total==req.total,"待转化符文已变化")
        for id,n in pairs(batch) do
            assert(req.batch[id]==n,"待转化符文已变化")
            change(st,runes.tiers[id*10+4].card,-n)
            x.copies[tostring(id)]=M.count(st,id)+n
        end
    elseif req.action=="resonate" then
        local id=req.id
        assert(groups[id]==g and need>0 and M.available(st,id)>0,"需要已激活的同名传奇符文副本")
        change(st,runes.tiers[id*10+4].card,-1)
        x.copies[tostring(id)]=M.count(st,id)+1
    elseif req.action=="activateThrough" then
        assert(req.from==claimed and math.tointeger(req.rank) and req.rank>claimed and req.rank<=lv,"共鸣进度已变化")
        x.claimed[tostring(g)]=req.rank
    else
        assert(req.action=="claimRank" and req.rank==claimed+1 and req.rank<=lv,"请依次领取已达成的共鸣加成")
        x.claimed[tostring(g)]=req.rank
    end
    return {action=req.action,group=g}
end
function M.attributes(st)
    local sums,rows={},{}
    local x=st.skills and st.skills.resonance
    for key,n in pairs(x and x.claimed or {}) do
        local levels=cfg[tonumber(key)].levels
        for i=1,tonumber(n) do
            for _,a in ipairs(levels[i].attrs) do sums[a[1]]=(sums[a[1]] or 0)+a[2] end
        end
    end
    for _,k in ipairs({4,5,6,7,8,12,13,47,71,100,101}) do
        if sums[k] then rows[#rows+1]={type=k,scale=k<=6 and sums[k] or 0,up=k>6 and sums[k] or 0} end
    end
    return rows
end
return M
