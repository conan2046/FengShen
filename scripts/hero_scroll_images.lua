-- 不注册登录预取。仅在绘卷可见时推进，后台只下载文件，不解码其他卷的纹理。
local M={}
local downloaded,pending,attempted={},{},{}
local quiet=0
local visible=false
local available=0
local textures={}
-- 只在首次实际绘制时排队解码，上传纹理仍在渲染线程进行。
local decoding={}
local function sourceImage(key,path)
    if cache.BackgroundLoadResource and cache.GetExistingResource then
        local job=decoding[path]
        if job then
            job.discard=false
            local source=cache:GetExistingResource("Image",path)
            if not source and cache:GetNumBackgroundLoadResources()>0 then return nil,true end
            decoding[path]=nil
            -- 后台解码失败时不再立即同步解码同一文件，留给下次主动进入重试。
            return source
        elseif not cache:GetExistingResource("Image",path) and cache:BackgroundLoadResource("Image",path,false) then
            decoding[path]={key=key}
            return nil,true
        end
    end
    return cache:GetResource("Image",path)
end
if SubscribeToEvent then
    SubscribeToEvent("ResourceBackgroundLoaded",function(_,event)
        local path=event:GetString("ResourceName")
        local job=decoding[path]
        if job and job.discard then
            decoding[path]=nil
            cache:ReleaseResource("Image",path,true)
        end
    end)
end
local function release(keep)
    for path,job in pairs(decoding) do
        if job.key~=keep and (not visible or job.key~="hero_scroll_headers") then
            job.discard=true
            if cache:GetExistingResource("Image",path) then
                decoding[path]=nil
                cache:ReleaseResource("Image",path,true)
            end
        end
    end
    if not next(textures) then return end
    local ctx=require("urhox-libs/UI/Core/ImageCache").GetContext()
    for key,t in pairs(textures) do
        if key~=keep and (not visible or key~="hero_scroll_headers") then
            if t.ctx==ctx then nvgDeleteVideo(ctx,t.handle) end
            textures[key]=nil
        end
    end
end
function M.leave()
    visible=false
    available=0
    release()
end
local function request(key)
    if downloaded[key] or pending[key] then return end
    attempted[key]=true
    pending[key]=true
    require("ui_atlas_images").prefetch({key},function(ok)
        pending[key]=nil
        downloaded[key]=ok or nil
        quiet=4
    end)
end
function M.ready(key)
    local volume=tonumber(key:match("^hero_scrolls_(%d+)$"))
    if volume and volume>available then return false end
    return visible and downloaded[key]==true
end
-- 只上传当前卡面和共用页，切换时释放旧卷，文件缓存仍由引擎管理。
function M.texture(ctx,key,path,w,h)
    if not ctx or not M.ready(key) then return 0 end
    local t=textures[key]
    if t and t.ctx==ctx then return t.handle end
    local source,waiting=sourceImage(key,path)
    if waiting then return 0 end
    if not source or source.width~=w or source.height~=h then
        downloaded[key]=nil
        return 0
    end
    local tex=Texture2D()
    tex:SetNumLevels(1)
    local ok=tex:SetData(source,true)
    cache:ReleaseResource("Image",path,true)
    local handle=ok and nvgCreateVideo(ctx,tex) or 0
    if handle<=0 then downloaded[key]=nil;return 0 end
    textures[key]={ctx=ctx,handle=handle,texture=tex}
    return handle
end
function M.demand(volume)
    if volume>available then return end
    release("hero_scrolls_"..volume)
    request("hero_scrolls_"..volume)
end
function M.enter(volume,opened)
    available=opened
    visible=true
    quiet=4
    request("hero_scroll_headers")
    if volume then M.demand(volume) else release() end
end
function M.update(v,dt)
    if v.tab~=3 or v.busy or v.mask or next(pending) then return end
    quiet=quiet-dt
    if quiet>0 then return end
    quiet=4
    -- 失败后等下次主动进入该页重试，避免断网时轮询。
    if not downloaded.hero_scroll_headers then return end
    for i=1,available do
        local key="hero_scrolls_"..i
        if not attempted[key] then return request(key) end
    end
end
return M
