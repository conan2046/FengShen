-- 仅供本地预览的装备测试工具；不访问文件、不自动写入玩家存档。
local E=require('equipment')
local M={}

function M.Create(existing)
    local s,reason=E.NewState(existing)
    if not s then return nil,reason end
    if #s.items+8>E.rules.bagCapacity then return nil,'装备背包空间不足，至少需要 8 个空位' end
    s.realm=math.max(s.realm,11)
    s.quality=math.max(s.quality,3)
    s.materials.enhance=s.materials.enhance+1000
    for _,id in ipairs({'attack','life','guard'}) do s.gems[id]=(s.gems[id] or 0)+20 end

    local seed=20261123
    local rng={float=function()
        seed=(seed*16807)%2147483647
        return (seed-1)/2147483646
    end}
    local selected,count={},0
    for _=1,2000 do
        local item,err=E.Generate(s,rng,'local-equipment-test')
        if not item then return nil,err end
        if item.quality>=E.rules.socketsMinQuality and not selected[item.slot] then
            selected[item.slot]=true;count=count+1
            for index,socket in ipairs(item.sockets) do
                if socket.state=='locked' then
                    local ok,message=E.UnlockSocket(s,item.id,index)
                    if not ok then return nil,message end
                end
            end
            local ok,message=E.Equip(s,item.id)
            if not ok then return nil,message end
            if count==1 and item.sockets[1] then
                ok,message=E.Insert(s,item.id,1,'gem','attack')
                if not ok then return nil,message end
            end
            if count==8 then break end
        else
            table.remove(s.items,#s.items)
        end
    end
    if count~=8 then return nil,'无法为全部装备部位生成可镶嵌测试装备' end
    local checked,why=E.NewState(s)
    if not checked then return nil,why end
    return checked
end
return M
