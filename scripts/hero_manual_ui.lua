-- 封神秘典。滚动列表与每周赏赐共用底图、进度条和活动按钮。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local art=require("hero_activity_skin")
local skin=require("hero_realm_skin")
local track=require("hero_progress_bar")
local diamond=require("hero_auto_fx").diamond
local config=require("hero_resources_config")
local Activity=require("hero_activity")
local rows,goal=config.manual,config.activationVideoCount
local put,word=D.put,D.word
local ink,blue,gold,green,muted="#23486B","#245582","#A55018","#23734F","#486B89"
local step,visible=118,4
local M={}
-- 已看完而写盘失败时，只允许原角色重试这笔进度，不再请求一次广告。
local pending=setmetatable({},{__mode="k"})

local function reachedLevel(level,spent)
    if level==0 then return 0 end
    while level<#rows and spent>=rows[level].need do level=level+1 end
    return level
end

local function ratio(level,spent)
    if level==0 then return 0 end
    if level==#rows then return 1 end
    local last=level==1 and 0 or rows[level-1].need
    local progress=math.min(1,math.max(0,(spent-last)/(rows[level].need-last)))
    return (level-.5+progress)/(#rows-.5)
end

local function stats(p,level)
    local cfg=rows[math.max(1,level)]
    art.card(p,305,135,560,118)
    for i,s in ipairs({"累计消耗","今日额外经验","今日额外灵晶"}) do
        local x=305+(i-2)*183
        word(p,s,x,109,173,38,22,ink)
        if i<3 then D.rect(p,x+91,135,1,64,"#AACAE1") end
    end
    local icon=D.icon(p,config.rules.energyItemId,106,151,39)
    local cost=word(p,"0",140,151,118,42,26,gold)
    local xp=word(p,"",305,151,174,40,24,blue)
    local crystal=word(p,"",488,151,174,40,24,blue)
    local function amount(label,n,cap)
        label:SetText(n.."/"..cap)
        label:SetStyle{color=tonumber(n)>=cap and green or blue}
    end
    return function(m,spent)
        local value=spent>=1000000 and string.format("%.1f万",spent/10000) or tostring(spent)
        local shift=math.min(51,9+#value*6)
        icon:SetStyle{left=(122-shift-19.5)*1.5}
        cost:SetText(value)
        amount(xp,m.xp,cfg.expLimit)
        amount(crystal,m.crystals,cfg.crystalLimit)
    end
end

local function list(p,opt,level,reached,offset,upgrade)
    word(p,"等级",68,221,80,34,21,ink)
    word(p,"累计封神石",177,221,140,34,20,ink)
    word(p,"修行加成",347,221,170,34,21,ink)
    word(p,"状态",512,221,121,34,21,ink)
    local h=step*visible
    S.art(p,"jb_bg_01",305,481,560,h+6)
    local scroll=put(p,UI.ScrollView{id="manual_list",scrollY=true,showScrollbar=false},305,481,560,h)
    opt.setupScroll(scroll)
    local body=UI.Panel{width=840,flexShrink=0,pointerEvents="box-none"}
    scroll:AddChild(body)
    for i,r in ipairs(rows) do
        local row=art.taskRow(body,step*1.5)
        local done,current,lit=i<=level,i==level,i>level and i<=reached
        word(row,i.." 级",43,59,75,44,24,done and gold or ink)
        word(row,"斩妖经验",283,39,106,37,22,ink)
        word(row,"分解灵晶",283,78,106,37,22,ink)
        word(row,"+"..(r.exp//100).."%",381,39,82,37,23,gold,nil,"right")
        word(row,"+"..(r.crystal//100).."%",381,78,82,37,23,gold,nil,"right")
        local function selectTier()
            if i==level+1 then upgrade(i)
            else opt.notify("请先升到 "..(level+1).." 级") end
        end
        if lit then
            put(row,UI.Panel{id="manual_tier_"..i,onClick=selectTier},280,59,558,115)
        end
        if lit and i==level+1 then
            local b=put(row,UI.Panel{id="manual_upgrade",onClick=selectTier},486,59,122,50)
            S.actionFace(b,61,25,100,50,false,false)
            S.actionLabel(b,"升级",61,25,88,42,28,false,false)
            diamond(b,106,4,"manual_ready")
        else
            local name=current and "生效中" or done and "已解锁" or i==1 and "待激活"
                or lit and ("先升 "..(level+1).." 级") or level==0 and "待解锁" or "未达成"
            word(row,name,486,59,124,43,22,current and green or done and blue or lit and gold or muted)
            if lit then diamond(row,537,27) end
        end
    end
    local total=(#rows-.5)*step
    local update=track(body,152,total/2,14,total,0,"down")
    for i=1,#rows do
        local y=(i-.5)*step
        skin.ornament(body,152,y,102,88,function(path)
            path({51,1,101,44,51,87,1,44},i<=reached and 0xAE581D or 0xD8EDFB,0x3F719F,2)
            path({51,6,94,44,51,82,8,44,51,6},nil,i<=reached and 0xFFD87A or 0x8CBADA,1.6)
        end)
        local n=i==1 and "激活" or tostring(rows[i-1].need)
        word(body,n,152,y,79,36,22,i<=reached and "#FFFFFF" or ink)
    end
    local initial=math.min(math.max(0,level-1),#rows-visible)*step*1.5
    scroll:SetScrollDirect(0,offset or initial)
    return scroll,update
end

local function footer(p,m,level,count,retry,watch)
    if level>0 then
        local full=level==#rows
        local tip=full and "今日额外收益达上限后，基础收益照常获得"
            or Activity.manualReady(m) and "可逐级升级，无需额外消耗封神石"
            or "施展神通累计消耗封神石，达标后可升级"
        word(p,full and "已满级" or "已激活",305,763,308,44,29,green)
        word(p,tip,305,813,541,44,21,blue)
        return
    end
    local text=(count>0 and "再看完 " or "看完 ")..(goal-count).." 次广告，永久激活"
    word(p,retry and "已完成观看，请重试保存进度" or text,305,747,500,36,21,blue)
    local b=put(p,UI.Panel{id="manual_video",onClick=watch},305,804,288,72)
    S.actionFace(b,144,36,288,72,false,false)
    if retry then
        S.actionLabel(b,"重试保存",144,36,250,52,28,false,false)
    else
        require("hero_entry_icons").video(b,44,36,43)
        word(b,"看广告激活",144,36,160,52,28,"#97511B")
        word(b,count.."/"..goal,243,36,72,45,26,"#97511B")
    end
end

function M.open(panel,opt,submit,alive)
    local account=GD.main
    local content,scroll,updateStats,updateTrack,lastLevel,lastCount,lastReached,lastRetry
    local function current() return account==GD.main and alive() end
    local refresh
    local function commit(req)
        if account~=GD.main then return end
        local ok,result
        if opt.flushBattle() then ok,result=submit(req) end
        if not ok then opt.notify(result or "战斗结算中，请稍后重试")
        elseif req.kind=="manualVideo" then pending[account]=nil end
        if current() then refresh(account.heroResources.manual) end
    end
    local function saveVideo(count)
        local m=account.heroResources.manual
        if account~=GD.main or tonumber(m.level)>0 or tonumber(m.videoCount or 0)~=count then return end
        pending[account]=count
        commit{kind="manualVideo",expectedCount=count}
    end
    refresh=function(m)
        if not current() then return end
        local level,spent,count=tonumber(m.level),tonumber(m.spent),tonumber(m.videoCount or 0)
        local reached=reachedLevel(level,spent)
        local retry=pending[account]==count
        -- 战斗中的普通数值变化只更新标签和进度条，避免打断惯性滚动。
        if level~=lastLevel or count~=lastCount or reached~=lastReached or retry~=lastRetry then
            local offset=scroll and select(2,scroll:GetScroll())
            if content then content:Destroy() end
            local owner=put(panel,UI.Panel{pointerEvents="box-none"},305,432,610,864)
            content=owner
            lastLevel,lastCount,lastReached,lastRetry=level,count,reached,retry
            local function upgrade(target)
                if current() and owner==content then commit{kind="manualUpgrade",target=target} end
            end
            local function watch()
                if not current() or owner~=content then return end
                if pending[account]==count then saveVideo(count);return end
                require("gameui").gameShowAd(function(ok,reason)
                    if not ok then
                        if current() then opt.notify(reason=="广告暂不可用，未扣充能" and "广告暂不可用，请稍后重试" or reason) end
                        return
                    end
                    -- 广告中关闭窗口仍给原角色入账，不重开旧弹窗。
                    saveVideo(count)
                end,"manual")
            end
            updateStats=stats(owner,level)
            scroll,updateTrack=list(owner,opt,level,reached,offset,upgrade)
            footer(owner,m,level,count,retry,watch)
        end
        updateStats(m,spent)
        updateTrack(ratio(level,spent))
    end
    return refresh
end
return M
