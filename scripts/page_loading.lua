-- 只等当前入口的可见资源。网络回调只记状态，纹理检查及切页都在 UI 更新中完成。
local UI=require("urhox-libs/UI")
local M={}
local active

-- 只查询当前宿主的遮罩。重试仍在等待，取消和成功进入都会先解除遮罩。
function M.active(root)
    return active~=nil and active.parent==root
end

-- 与本次加载共用生命周期。每次 Update 只准备一部分，取消时一起丢弃。
function M.beforeEnter(root,steps)
    if not M.active(root) then return end
    active.prepareSteps=steps
end

local function button(cover,id,text,cancel,action)
    local host=UI.Panel{width=183,height=75}
    cover:AddChild(host)
    require("hero_dialog").button(host,id,text,61,25,cancel,action,true)
    return host
end

-- 启动包先于项目 Lua 运行。接管后金字和蓝条共用一个宽度，读档与首屏沿用同一布局。
local function startupPanel(text)
    local cover=UI.Panel{id="page_loading",width="100%",height="100%",zIndex=9900,
        backgroundColor="#000000",onClick=function()end}
    local width=1080*0.6
    local height=width*243/432
    -- 绝对定位容器外的子控件不会收到点击，覆盖下半屏以包含重试按钮。
    local anchor=UI.Panel{position="absolute",top="50%",left=(1080-width)/2,width=width,height="50%"}
    cover:AddChild(anchor)
    anchor:AddChild(UI.Panel{id="startup_title",position="absolute",left=0,top=-height-9,
        width="100%",height=height,backgroundImage="image/startup_title.png",backgroundFit="contain"})
    local track=UI.Panel{id="startup_track",width="100%",height=9,borderRadius=4.5,
        backgroundColor="#192737",overflow="hidden"}
    anchor:AddChild(track)
    local light=UI.Panel{position="absolute",top=0,left=0,width=width/4,height=9,
        borderRadius=4.5,backgroundColor="#58A8FF"}
    track:AddChild(light)
    local actions=UI.Panel{position="absolute",top=36,left=0,width="100%",
        flexDirection="column",alignItems="center",gap=24}
    anchor:AddChild(actions)
    local label=UI.Label{text=text,fontSize=27,fontColor="#EEEEEE",textAlign="center"}
    actions:AddChild(label)
    -- 读档与纹理就绪没有统一的百分比，只在真实等待期间显示往返亮条。
    local function animate(dt)
        light:SetStyle{left=width*3/8*(1-math.cos(dt*5))}
    end
    return cover,label,animate,actions
end

function M.checkingSave(onWait)
    local cover,_,animate=startupPanel("正在检查云存档…")
    local start=time:GetElapsedTime()
    function cover:Update()
        local elapsed=time:GetElapsedTime()-start
        animate(elapsed)
        if onWait then onWait(elapsed) end
    end
    return cover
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
    return cover,label,function(dt) light:SetStyle{left=115*(1-math.cos(dt*5))} end,cover
end

function M.cancel()
    if not active then return end
    local old=active
    active=nil
    old.Update=nil
    old:Destroy()
end

-- 普通页面命中缓存时同步进入。首页即使缓存齐全也用遮罩分帧准备。
local function wait(root,title,groups,enter,extra,pack,startup)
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
    if not startup and #files==0 and (not packs or packs.prepare(pack)) then return false end
    local cover,label,animate,actions
    if startup then
        cover,label,animate,actions=startupPanel("正在进入"..title)
        root:AddChild(cover)
    else
        cover,label,animate,actions=overlay(root,title,extra~=nil)
    end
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
        elseif #files==0 then
            complete(true)
        elseif cache.DownloadResources then
            cache:DownloadResources(files,complete)
        end
    end
    retry=button(actions,"page_retry","重试",false,start)
    if not extra then button(actions,"page_cancel","取消",true,M.cancel) end
    function cover:Update()
        if stopped then return end
        local dt=time:GetElapsedTime()-started
        animate(dt)
        if self.prepareSteps then
            local prepare=table.remove(self.prepareSteps,1)
            if #self.prepareSteps==0 then self.prepareSteps=nil end
            prepare()
            return
        end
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
            if (not startup or #files>0) and dt<.3 then return end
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

function M.waitStartup(root,groups,enter,extra)
    return wait(root,"征战",groups,enter,extra,nil,true)
end

function M.wait(root,title,groups,enter,extra,pack)
    return wait(root,title,groups,enter,extra,pack,false)
end

-- 单独的配置入口。已缓存时直接打开，等待时沿用切页的取消、重试和过期回调保护。
function M.config(root,title,pack,enter)
    if not M.wait(root,title,{},enter,nil,pack) then enter() end
end

return M
