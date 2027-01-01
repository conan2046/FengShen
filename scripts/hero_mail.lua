-- 普通邮件。只按固定编号查找内容，操作请求不携带物品、数量或收件人。
local catalog={}
for i,m in ipairs(require("hero_mail_catalog")) do catalog[i]=m end
local M={capacity=100}
-- 格子只容纳短数量。较大的数字在确认页和信件正文中同时显示完整值。
function M.iconGrant(g)
    local n=g.count
    if n<100000 then return g end
    local div,unit=10000,"万"
    if n>=1000000000000 then div,unit=1000000000000,"兆"
    elseif n>=100000000 then div,unit=100000000,"亿" end
    return {itemId=g.itemId,count=(n//div)..unit..(n%div==0 and "" or "+")}
end
function M.grantText(grants,largeOnly)
    local parts={}
    for _,g in ipairs(grants) do
        if not largeOnly or g.count>=100000 then
            parts[#parts+1]=require("hero_reward_view").describe(g.itemId).name.." × "..g.count
        end
    end
    return table.concat(parts,"　")
end
local READ,CLAIMED,DELETED=1,2,3
local function now() return require("hero_gear_battle").now()//1000 end

local keys={}
for _,m in ipairs(catalog) do
    assert(type(m.id)=="string" and m.id:match("^[%a][%w_%-]*$") and not keys[m.id],"邮件编号无效或重复")
    assert(type(m.title)=="string" and type(m.sender)=="string" and type(m.body)=="string"
        and math.tointeger(m.sentAt) and math.tointeger(m.expiresAt) and m.sentAt<m.expiresAt,"邮件内容无效")
    keys[m.id]=true
end

-- 在线快照只替换远端部分。已读、领取、删除状态仍按信件单号持久化。
local bundled=#catalog
function M.setInbox(letters)
    for i=#catalog,bundled+1,-1 do catalog[i]=nil end
    for _,m in ipairs(letters) do
        assert(not keys[m.id] and m.allow,"远端信件编号冲突")
        catalog[#catalog+1]=m
    end
end

local function status(state,id)
    -- 主档中的数字为十进制字符串，资源事务草稿中为整数。
    if state.mail==nil then return 0 end
    if type(state.mail)~="table" then return DELETED end
    if state.mail[id]==nil then return 0 end
    local s=tonumber(state.mail[id])
    if s==READ or s==CLAIMED then return s end
    return DELETED
end

function M.unread(state)
    if not state or #catalog==0 then return false end
    if #catalog>M.capacity then
        local first=M.list(state)[1]
        return first~=nil and not first.read
    end
    local t=now()
    for _,m in ipairs(catalog) do
        local at=m.clock and m.clock() or t
        if not m.saved and at>=m.sentAt and at<m.expiresAt and status(state,m.id)==0 then return true end
    end
    return false
end

local function newer(a,b)
    if a.mail.sentAt~=b.mail.sentAt then return a.mail.sentAt>b.mail.sentAt end
    return a.id<b.id
end
function M.list(state)
    local rows,t={},now()
    if not state then return rows end
    for _,m in ipairs(catalog) do
        local s=status(state,m.id)
        if m.saved and s<CLAIMED then s=CLAIMED end
        local at=m.clock and m.clock() or t
        if at>=m.sentAt and at<m.expiresAt and s<DELETED then
            rows[#rows+1]={id=m.id,mail=m,read=s>=READ,claimed=s==CLAIMED,
                attached=m.grants~=nil and #m.grants>0,days=(m.expiresAt-at+86399)//86400}
        end
    end
    -- 先固定可见范围，防止满箱时刚打开的邮件因变为已读而被挤到范围外。
    if #rows>M.capacity then
        table.sort(rows,newer)
        for i=#rows,M.capacity+1,-1 do rows[i]=nil end
    end
    table.sort(rows,function(a,b)
        if a.read~=b.read then return not a.read end
        if a.claimed~=b.claimed then return not a.claimed end
        return newer(a,b)
    end)
    return rows
end

function M.find(state,id)
    for _,r in ipairs(M.list(state)) do if r.id==id then return r end end
end

function M.permitIds(state,op,id)
    local ids={}
    if op=="claim" or op=="claimAll" then
        for _,r in ipairs(M.list(state)) do
            if r.mail.allow and r.attached and not r.claimed and (op=="claimAll" or (id==r.id and r.read)) then
                ids[#ids+1]=r.id
            end
        end
    end
    return ids
end

-- 只允许普通堆叠物品。专属装备、灵宠等需要单独生成实例的奖励不能从此处投递。
local coupon=require("hero_coupon_rules").id
local materials={[100]=true,[101]=true,[102]=true,[103]=true,[105]=true,[coupon]=true}
function M.apply(draft,op,id,change)
    local rows=M.list(draft)
    local batch=op=="claimAll" or op=="deleteRead"
    local nextStatus,grants,remote={},{},{}
    for _,r in ipairs(rows) do
        if batch or r.id==id then
            if op=="read" then
                if not r.read then nextStatus[id]=READ end
            elseif op=="delete" or op=="deleteRead" then
                if r.read then
                    assert(not r.attached or r.claimed,"请先领取已读邮件中的附件")
                    nextStatus[r.id]=DELETED
                end
            elseif op=="claimAll" or op=="claim" then
                if r.attached and not r.claimed and (batch or r.read) then
                    if r.mail.allow then
                        assert(r.mail.allow(r.id),"暂未领取，请稍后再试")
                        remote[#remote+1]=r.id
                    end
                    for _,item in ipairs(r.mail.grants) do
                        local n=math.tointeger(item.count)
                        assert(materials[item.itemId] and n and n>0,"邮件附件暂不可领取")
                        grants[#grants+1]={itemId=item.itemId,count=n}
                    end
                    nextStatus[r.id]=CLAIMED
                elseif batch and not r.attached and not r.read then
                    nextStatus[r.id]=READ
                end
            else error("无效邮件操作") end
        end
    end
    if not next(nextStatus) then return {duplicate=true} end
    -- 广告券已随服务端签收凭证入账。保留展示条目，余额只从服务端刷新。
    for _,g in ipairs(grants) do
        if g.itemId~=coupon then change(draft,g.itemId,g.count) end
    end
    draft.mail=draft.mail or {}
    for key,s in pairs(nextStatus) do draft.mail[key]=s end
    return {grants=grants,remote=remote}
end
return M
