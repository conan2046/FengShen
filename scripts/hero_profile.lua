-- 面具和头像框按首通解锁。称号独立永久收藏，切换佩戴不改变数值。
local cfg=require("hero_profile_config")
local M={config=cfg,kinds={"mask","frame","title"}}
local function owned(g,row)
    if row.price and g.profile and g.profile.titles~=nil then
        return tonumber(g.profile.titles) & (1<<(row.id-1))~=0
    end
    return row.cleared<=tonumber(g.cleared)
end
M.owned=owned
function M.restore(g)
    local p=g.profile or {}
    if p.titles~=nil then return end
    -- 旧号未佩戴也算已获得。零同样写入，之后不再随通关进度增加。
    local titles=0
    for i,row in ipairs(cfg.title) do
        if owned(g,row) then titles=titles | (1<<(i-1)) end
    end
    p.titles=titles
    g.profile=p
end
function M.view(g)
    local saved=g.profile or {}
    local view={hurt=0,hurtDef=0,count=0,total=0,red=false}
    for _,k in ipairs(M.kinds) do
        local seen=tonumber(saved[k.."Seen"]) or 0
        local v={wear=tonumber(saved[k]) or 0,unread=0,count=0}
        for i,row in ipairs(cfg[k]) do
            if owned(g,row) then
                v.count=v.count+1
                view.hurt=view.hurt+row.hurt
                view.hurtDef=view.hurtDef+row.hurtDef
                v.unread=v.unread | (1<<(i-1))
            end
        end
        v.unread=v.unread & ~seen
        view[k]=v
        view.count=view.count+v.count
        view.total=view.total+#cfg[k]
        view.red=view.red or v.unread~=0
    end
    return view
end
-- 装备逐件对比共用同一首通纪录，不为每件候选装备重新扫描收藏。
local cachedCleared,cachedTitles,hurt,hurtDef
function M.attributes(g)
    local cleared=tonumber(g.cleared)
    local titles=g.profile and tonumber(g.profile.titles)
    if cleared~=cachedCleared or titles~=cachedTitles then
        local v=M.view(g)
        cachedCleared,cachedTitles,hurt,hurtDef=cleared,titles,v.hurt,v.hurtDef
    end
    if hurt>0 or hurtDef>0 then return {{type=47,up=hurt},{type=48,up=hurtDef}} end
end
function M.validate(g)
    local titles=g.profile.titles
    if titles~=nil then
        assert(math.tointeger(titles) and titles>=0 and titles<1<<#cfg.title,"称号收藏记录无效")
    end
    for _,k in ipairs(M.kinds) do
        local i=g.profile[k] or 0
        local seen=g.profile[k.."Seen"] or 0
        assert(i==0 or cfg[k][i] and owned(g,cfg[k][i]),"尚未获得该外观")
        assert(math.tointeger(seen) and seen>=0 and seen<1<<#cfg[k],"外观查看记录无效")
    end
end
function M.apply(g,req,st,change)
    local k,i=req.kind,req.id
    local list=assert(cfg[k],"外观类型无效")
    if req.op=="exchange" then
        assert(k=="title" and list[i] and list[i].price==req.price,"请重新确认称号券价")
        M.restore(g)
        assert(not owned(g,list[i]),"已拥有该称号")
        local token=require("hero_coupon_config").id
        assert((st.items[tostring(token)] or 0)>=req.price,"广告券不足")
        change(st,token,-req.price)
        g.profile.titles=g.profile.titles | (1<<(i-1))
        return {kind=k,id=i,price=req.price}
    end
    assert(i==0 or list[i] and owned(g,list[i]),"尚未获得该外观")
    local p=g.profile or {}
    if req.op=="wear" then
        assert((p[k] or 0)~=i,"正在使用该外观")
        p[k]=i
    else
        assert(req.op=="read" and i>0,"外观操作无效")
    end
    if i>0 then p[k.."Seen"]=(p[k.."Seen"] or 0) | (1<<(i-1)) end
    g.profile=p
    return {kind=k,id=i}
end
return M
