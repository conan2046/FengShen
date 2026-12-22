-- 在隔离存档目录内暂存并校验，再替换主文件。失败时保留上一份备份。
-- 依赖由宿主注入，便于其他项目替换文件系统与测试故障。
local M = {}

local function read(path, openFile, readMode, web)
    local f = openFile(path,readMode)
    if not f or not f:IsOpen() then return nil end
    local ok, value = pcall(function()
        -- Web 文件位于 OPFS。整块读取后在内存中处理 WriteString 的结尾零字节。
        if web and f.GetSize and f.Read then
            local size = f:GetSize()
            if size <= 0 then return nil end
            local buffer = f:Read(size)
            if not buffer or buffer:GetSize() ~= size then return nil end
            return buffer:ReadString()
        end
        return f:ReadString()
    end)
    f:Close()
    return ok and value or nil
end

-- 版本迁移保留独立的原始文件，后续常规保存会滚动替换 .previous。
function M.Archive(path, fs, openFile, readMode)
    if not fs:FileExists(path) then return true end
    local original = read(path,openFile,readMode)
    if not original then return false end
    local base = path..".before_hero"
    local target, index = base, 0
    while fs:FileExists(target) do
        if read(target,openFile,readMode)==original then return true end
        index=index+1
        target=base.."."..index
    end
    return fs:Copy(path,target) and read(target,openFile,readMode)==original
end

local function writeVerified(path, text, openFile, readMode, writeMode, web)
    local f = openFile(path,writeMode)
    if not f or not f:IsOpen() then return false end
    local called, written = pcall(function() return f:WriteString(text) end)
    f:Close()
    return called and written == true and read(path,openFile,readMode,web) == text
end

function M.Write(path, text, fs, openFile, readMode, writeMode)
    local web = GetPlatform and GetPlatform() == "Web"
    local staged, backup = path..'.pending', path..'.previous'
    local exists = fs:FileExists(path)
    local original = exists and read(path,openFile,readMode,web) or nil
    if exists and original == nil then return false,'原存档不可读',true end
    -- 资源结算后同帧云同步可能再次请求完全相同的快照，保留上一次有效备份。
    if web and original == text then return true end
    if not writeVerified(staged,text,openFile,readMode,writeMode,web) then
        return false,'暂存文件写入或校验失败',false
    end
    if web and original ~= nil then
        -- 用刚读出的原档生成备份，不再额外查询、删除、重新打开原档做文件复制。
        if not writeVerified(backup,original,openFile,readMode,writeMode,true) then
            return false,'旧存档备份失败',false
        end
    elseif original ~= nil then
        if fs:FileExists(backup) and not fs:Delete(backup) then return false,'无法更新旧存档备份',false end
        if not fs:Copy(path,backup) or read(backup,openFile,readMode) ~= original then
            return false,'旧存档备份失败',false
        end
    end
    local renamed = fs:Rename(staged,path)
    local actual = read(path,openFile,readMode,web)
    if renamed and actual == text then return true end
    -- 即使系统返回失败也必须核对目标：不再把可能损坏的主档当作可写状态。
    if actual == text then return true end
    if actual == original then return false,'存档替换失败，旧存档保留',false end
    return false,'存档替换未完成；已保留 previous 备份',true
end
return M
