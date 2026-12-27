-- 只等当前入口的可见资源。网络回调只记状态，纹理检查及切页都在 UI 更新中完成。
local UI=require("urhox-libs/UI")
local M={}
local active

-- 只查询当前宿主的遮罩。重试仍在等待，取消和成功进入都会先解除遮罩。
function M.active(root)
    return active~=nil and active.parent==root
end

local function button(cover,id,text,cancel,action)
    local host=UI.Panel{width=183,height=75}
    cover:AddChild(host)
    require("hero_dialog").button(host,id,text,61,25,cancel,action,true)
    return host
end

local function overlay(root,title,initial)
    local cover=UI.Panel{id="page_loading",position="absolute",left=0,top=0,width="100%",height="100%",
        zIndex=9900,backgroundColor={16,26,36,initial and 255 or 188},onClick=function()end,
        justifyContent="center",alignItems="center",flexDirection="column",gap=22}
    local label=UI.Label{text="正在进入"..title,fontSize=32,fontColor="#FFEAC0",textAlign="center"}
    cover:AddChild(label)
    local track=UI.Panel{width=306,height=8,borderRadius=4,backgroundColor="#52606A",overflow="hidden"}
    local light=UI.Panel{position="absolute",top=0,left=0,width=76,height=8,borderRadius=4,backgroundColor="#FFCF72"}
    track:AddChild(light)
    cover:AddChild(track)
    root:AddChild(cover)
    return cover,label,light
end

function M.cancel()
    if not active then return end
    local old=active
    active=nil
    old.Update=nil
    old:Destroy()
end

-- 返回 true 时由遮罩负责稍后进入。缓存可绘制时调用方继续同步执行。
function M.wait(root,title,groups,enter,extra,pack)
    M.cancel()
    if engine and engine.IsHeadless and engine:IsHeadless() then return false end
    local images=require("ui_atlas_images")
    local files={}
    for _,name in ipairs(groups) do
        local path="image/ui_atlases/"..name..".png"
        if not images.textureReady(name) then files[#files+1]=path end
    end
    for _,file in ipairs(extra or {}) do
        if not cache:Exists(file) then files[#files+1]=file end
    end
    local packs=pack and require("hero_config_pack")
    if #files==0 and (not packs or packs.prepare(pack)) then return false end
    local cover,label,light=overlay(root,title,extra~=nil)
    active=cover
    local retry,started,attempt,failed,stopped,downloaded
    local function start()
        started=time:GetElapsedTime()
        failed,stopped,downloaded=false,false,false
        retry:SetVisible(false)
        label:SetText("正在进入"..title)
        local token={}
        attempt=token
        local function complete(ok)
            if attempt==token and active==cover then failed,downloaded=not ok,ok end
        end
        if packs then
            packs.prefetch(pack,complete)
        elseif cache.DownloadResources then
            cache:DownloadResources(files,complete)
        end
    end
    retry=button(cover,"page_retry","重试",false,start)
    if not extra then button(cover,"page_cancel","取消",true,M.cancel) end
    function cover:Update()
        if stopped then return end
        local dt=time:GetElapsedTime()-started
        light:SetStyle{left=115*(1-math.cos(dt*5))}
        local ready=images.ready(groups)
        if packs then
            ready=downloaded and packs.prepare(pack)
            if downloaded and not ready then failed=true end
        end
        if extra and not downloaded then
            for _,file in ipairs(extra) do
                if not cache:Exists(file) then ready=false end
            end
        end
        if ready then
            if dt<.3 then return end
            M.cancel()
            print("[page-load] ready",title,dt)
            enter()
        elseif failed or dt>20 then
            stopped=true
            label:SetText("资源加载未完成，请重试")
            retry:SetVisible(true)
            print("[page-load] incomplete",title,dt)
        end
    end
    print("[page-load] wait",title,#files)
    start()
    return true
end

-- 单独的配置入口。已缓存时直接打开，等待时沿用切页的取消、重试和过期回调保护。
function M.config(root,title,pack,enter)
    if not M.wait(root,title,{},enter,nil,pack) then enter() end
end

return M
