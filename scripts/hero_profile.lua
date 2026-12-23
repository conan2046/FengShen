-- 永久获得由首通纪录推导。存档只保存佩戴和已查看，切换外观不改变数值。
local cfg=require("hero_profile_config")
local M={config=cfg,kinds={"mask","frame","title"}}
local function owned(g,row)
    return row.cleared<=tonumber(g.cleared)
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
local cachedCleared,hurt,hurtDef
function M.attributes(g)
    local cleared=tonumber(g.cleared)
    if cleared~=cachedCleared then
        local v=M.view(g)
        cachedCleared,hurt,hurtDef=cleared,v.hurt,v.hurtDef
    end
    if hurt>0 or hurtDef>0 then return {{type=47,up=hurt},{type=48,up=hurtDef}} end
end
function M.validate(g)
    for _,k in ipairs(M.kinds) do
        local i=g.profile[k] or 0
        local seen=g.profile[k.."Seen"] or 0
        assert(i==0 or cfg[k][i] and owned(g,cfg[k][i]),"尚未获得该外观")
        assert(math.tointeger(seen) and seen>=0 and seen<1<<#cfg[k],"外观查看记录无效")
    end
end
function M.apply(g,req)
    local k,i=req.kind,req.id
    local list=assert(cfg[k],"外观类型无效")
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
