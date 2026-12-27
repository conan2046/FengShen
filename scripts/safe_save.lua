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

local function writeVerified(path, text, openFile, readMode, writeMode, web, staged)
    local f = staged or openFile(path,writeMode)
    if not f or not f:IsOpen() then return false end
    local called, written = pcall(function() return f:WriteString(text) end)
    f:Close()
    return called and written == true and read(path,openFile,readMode,web) == text
end

-- Web 战斗使用同目录、同格式的已提交快照。只有 .combat 可恢复，.pending 永不读档。
-- 主文件在两次归档之间保持不变，替换快照不碰主文件或 .previous。
function M.CombatFile(path,fs,openFile,readMode,writeMode)
    return {path=path,slot=path..".combat",fs=fs,open=openFile,r=readMode,w=writeMode}
end

local function readWeb(job,path)
    return read(path,job.open,job.r,true)
end

local function matches(job,path,text)
    -- 这些路径必须存在。打开失败即校验失败，不在打开前再查询一次 OPFS。
    return text~=nil and readWeb(job,path)==text
end

-- 只提前打开可丢弃的空暂存文件。此时不读取主档、不写入数据，也不改变提交点。
function M.PrepareCheckpoint(job)
    if not job.canPrepare or job.staged then return end
    job.canPrepare=nil -- 打开失败时不逐帧重试，下一笔事务走原路径。
    local ok,f=pcall(job.open,job.path..".pending",job.w)
    if ok and f and f:IsOpen() then job.staged,job.stagedAge=f,0 end
end

function M.CancelPreparation(job)
    local f=job.staged
    job.staged,job.stagedAge,job.canPrepare=nil,nil,nil
    if f then f:Close() end
end

function M.Checkpoint(job,text)
    local tmp=job.path..".pending"
    if not job.pending then
        if job.fs:FileExists(job.slot) then return false,"发现未处理的战斗快照",true end
        -- 归档结束时已经从主文件读回完整内容。保留在内存作比较基准，
        -- 备份和替换之前仍各自核对磁盘，外部修改不能成为新的覆盖基准。
        if job.primary then
            if not job.fs:FileExists(job.path) then return false,"原存档不存在",true end
            job.original=job.primary
        else
            job.original=readWeb(job,job.path)
        end
        if not job.original then return false,"原存档不可读",true end
    elseif job.pending==text and matches(job,job.slot,text) then
        return true
    end
    local staged=job.staged
    job.staged,job.stagedAge=nil,nil
    if staged and not staged:IsOpen() then staged=nil end
    if not writeVerified(tmp,text,job.open,job.r,job.w,true,staged) then
        return false,"战斗快照暂存失败",false
    end
    -- 有些宿主移动成功仍返回 false，按目标内容确定提交结果。
    job.fs:Rename(tmp,job.slot)
    if readWeb(job,job.slot)~=text then
        local unchanged=job.pending and matches(job,job.slot,job.pending)
            or not job.pending and not job.fs:FileExists(job.slot)
        return false,"战斗快照替换失败",not unchanged
    end
    job.pending=text
    job.canPrepare=true
    return true
end

-- 每步只处理一个阶段。备份后若又有击杀，原主档未变，下一步直接归档最新快照。
function M.Step(job)
    if not job.pending then return true end
    if not matches(job,job.path,job.original) then return false,"归档前主存档已变化",true end
    if not job.backed then
        if not writeVerified(job.path..".previous",job.original,job.open,job.r,job.w,true) then
            return false,"旧存档备份失败",false
        end
        job.backed=true
        return true
    end
    if not matches(job,job.slot,job.pending) then return false,"战斗快照已变化",true end
    job.fs:Rename(job.slot,job.path)
    local actual=readWeb(job,job.path)
    if actual~=job.pending then
        local retry=actual==job.original and matches(job,job.slot,job.pending)
        return false,"战斗归档失败，保留快照与备份",not retry
    end
    if job.fs:FileExists(job.slot) then return false,"战斗快照未移除",true end
    job.primary=actual
    job.pending,job.original,job.backed=nil,nil,nil
    return true
end

function M.Flush(job)
    M.CancelPreparation(job)
    while job.pending do
        local ok,reason,block=M.Step(job)
        if not ok then return false,reason,block end
    end
    return true
end

function M.Recover(job,validate)
    if not job.fs:FileExists(job.slot) then return true end
    local original=readWeb(job,job.path)
    local text=readWeb(job,job.slot)
    local called,valid=false,false
    if original and text then called,valid=pcall(validate,text) end
    if not called or not valid then
        return false,"战斗快照或原档无效，保留文件并禁止覆盖",true
    end
    job.original,job.pending=original,text
    return M.Flush(job)
end

function M.Write(path, text, fs, openFile, readMode, writeMode, justVerified)
    local web = GetPlatform and GetPlatform() == "Web"
    local staged, backup = path..'.pending', path..'.previous'
    local exists = justVerified~=nil or fs:FileExists(path)
    local original = justVerified or exists and read(path,openFile,readMode,web) or nil
    if exists and original == nil then return false,'原存档不可读',true end
    -- 资源结算后同帧云同步可能再次请求完全相同的快照，保留上一次有效备份。
    if original == text then return true end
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
