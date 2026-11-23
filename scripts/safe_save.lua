-- 在隔离存档目录内暂存并校验，再替换主文件。失败时保留上一份备份。
-- 依赖由宿主注入，便于其他项目替换文件系统与测试故障。
local M = {}

local function read(path, openFile, readMode)
    local f = openFile(path,readMode)
    if not f or not f:IsOpen() then return nil end
    local ok, value = pcall(function() return f:ReadString() end)
    f:Close()
    return ok and value or nil
end

function M.Write(path, text, fs, openFile, readMode, writeMode)
    local staged, backup = path..'.pending', path..'.previous'
    local original = fs:FileExists(path) and read(path,openFile,readMode) or nil
    if fs:FileExists(path) and original == nil then return false,'原存档不可读',true end
    local f = openFile(staged,writeMode)
    if not f or not f:IsOpen() then return false,'无法创建暂存文件',false end
    local called, written = pcall(function() return f:WriteString(text) end)
    f:Close()
    if not called or written ~= true or read(staged,openFile,readMode) ~= text then
        return false,'暂存文件写入或校验失败',false
    end
    if original ~= nil then
        if fs:FileExists(backup) and not fs:Delete(backup) then return false,'无法更新旧存档备份',false end
        if not fs:Copy(path,backup) or read(backup,openFile,readMode) ~= original then
            return false,'旧存档备份失败',false
        end
    end
    local renamed = fs:Rename(staged,path)
    local actual = read(path,openFile,readMode)
    if renamed and actual == text then return true end
    -- 即使系统返回失败也必须核对目标：不再把可能损坏的主档当作可写状态。
    if actual == text then return true end
    if actual == original then return false,'存档替换失败，旧存档保留',false end
    return false,'存档替换未完成；已保留 previous 备份',true
end
return M
