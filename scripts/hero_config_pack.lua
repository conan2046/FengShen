-- 首屏只读入口字段。纯数据包下载成功后才打开文件，整包校验完再填入共享配置。
local M={}
local packs={}
local function read(path)
    if cache then
        local file=assert(cache:GetFile(path),"配置未下载 "..path)
        local text=file:ReadString()
        file:Close()
        return text
    end
    -- 独立 Lua 数据校验，不经过 Maker 虚拟资源目录。
    local file=assert(io.open("assets/"..path,"rb"))
    local text=file:read("a")
    file:close()
    return text
end

-- 两张源表的数值均为安全整数，超大倍率在源表即为十进制字符串。
local function unpackValue(v)
    if type(v)=="number" then return assert(math.tointeger(v)) end
    if type(v)=="table" then
        for i=1,#v do v[i]=unpackValue(v[i]) end
    else
        assert(type(v)=="string","配置字段类型异常")
    end
    return v
end

local function expand(p,deadline)
    if p.loaded then return end
    if not p.work then
        local text=read(p.path)
        assert(#text==p.bytes,"数据包大小不匹配 "..p.name)
        p.work={next=text:gmatch("[^\30]+"),tables={},counts={}}
    end
    local w=p.work
    while true do
        local part=w.next()
        if not part then break end
        local data=cjson.decode(part)
        local key,rows=data[2],data[3]
        assert(data[1]==p.name and p.schema[key],"数据包分表不匹配")
        local columns,index=p.schema[key].fields,w.tables[key] or {}
        for _,values in ipairs(rows) do
            local id=assert(math.tointeger(values[1]))
            assert(not index[id] and #values==#columns,"配置编号重复或列数不符")
            local row={}
            for i,field in ipairs(columns) do
                if field~="_" then row[field]=unpackValue(values[i]) end
            end
            index[id]=row
        end
        w.tables[key]=index
        w.counts[key]=(w.counts[key] or 0)+#rows
        if deadline and time:GetElapsedTime()>=deadline then return end
    end
    for key,spec in pairs(p.schema) do assert(w.counts[key]==spec[1],"配置行数不符 "..key) end
    for key,rows in pairs(w.tables) do p.config[key]=rows end
    setmetatable(p.config,nil)
    p.loaded,p.work,p.warm=true,nil,nil
end

function M.bind(name,config,schema,bytes)
    for _,spec in pairs(schema) do
        spec.fields={}
        for field in spec[2]:gmatch("%S+") do table.insert(spec.fields,field) end
    end
    local p={name=name,config=config,schema=schema,bytes=bytes,path="hero_"..name..".dat"}
    packs[name]=p
    return setmetatable(config,{
        __index=function(t,k)
            if schema[k] then expand(p);return rawget(t,k) end
        end,
        __pairs=function(t) expand(p);return next,t,nil end,
    })
end

local function pack(name)
    if not packs[name] then require("hero_"..name.."_config") end
    return assert(packs[name])
end

function M.prefetch(name,callback)
    if not cache or not cache.DownloadResources then return end
    local p=pack(name)
    if p.loaded or cache:Exists(p.path) then
        p.warm=not p.loaded
        if callback then callback(true) end
        return
    end
    local now=time:GetElapsedTime()
    if p.pending and now-p.started<20 then
        if callback then p.pending.callback=callback end
        return
    end
    local token={callback=callback}
    p.pending,p.started=token,now
    cache:DownloadResources({p.path},function(ok)
        if p.pending~=token then return end
        p.pending,p.warm=nil,ok
        if token.callback then token.callback(ok) end
    end)
end

local function tryExpand(p,deadline)
    local ok,err=pcall(expand,p,deadline)
    if not ok then
        p.work,p.warm=nil,nil
        print("[config] "..p.name,tostring(err))
    end
    return ok
end

-- 下载回调只置标记。已开放玩法在菜单停留时按约 2 ms 的预算逐段解析。
function M.update()
    for _,p in pairs(packs) do
        if p.warm then
            tryExpand(p,time:GetElapsedTime()+.002)
            return
        end
    end
end

function M.prepare(name)
    local p=pack(name)
    if p.loaded then return true end
    if cache and not cache:Exists(p.path) then return false end
    return tryExpand(p)
end
return M
