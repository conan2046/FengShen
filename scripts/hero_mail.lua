-- 普通邮件。只按固定编号查找内容，操作请求不携带物品、数量或收件人。
local catalog={}
for i,m in ipairs(require("hero_mail_catalog")) do catalog[i]=m end
local M={capacity=100}
local READ,CLAIMED,DELETED=1,2,3
local function now() return require("hero_gear_battle").now()//1000 end

local keys={}
for _,m in ipairs(catalog) do
    assert(type(m.id)=="string" and m.id:match("^[%a][%w_%-]*$") and not keys[m.id],"邮件编号无效或重复")
    assert(type(m.title)=="string" and type(m.sender)=="string" and type(m.body)=="string"
        and math.tointeger(m.sentAt) and math.tointeger(m.expiresAt) and m.sentAt<m.expiresAt,"邮件内容无效")
    keys[m.id]=true
end

-- 推送仅占一个内存槽，不写随包目录。切换身份或退出时立即撤掉。
local pilotIndex=#catalog+1
function M.setPilot(letter)
    assert(not letter or (not keys[letter.id] and letter.allow),"远端信件编号冲突")
    catalog[pilotIndex]=letter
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

function M.needsPermit(state,op,id)
    if op~="claim" and op~="claimAll" then return false end
    local m=catalog[pilotIndex]
    if not m or (op=="claim" and m.id~=id) then return false end
    local r=M.find(state,m.id)
    return r and not r.claimed and (op=="claimAll" or r.read) or false
end

-- 只允许普通堆叠物品。专属装备、灵宠等需要单独生成实例的奖励不能从此处投递。
local materials={[100]=true,[101]=true,[102]=true,[103]=true,[105]=true}
function M.apply(draft,op,id,change)
    local rows=M.list(draft)
    local batch=op=="claimAll" or op=="deleteRead"
    local nextStatus,grants,pilot={},{},false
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
                        assert(r.mail.allow(),"请联网确认这封邮件的领取资格")
                        pilot=true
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
    for _,g in ipairs(grants) do change(draft,g.itemId,g.count) end
    draft.mail=draft.mail or {}
    for key,s in pairs(nextStatus) do draft.mail[key]=s end
    return {grants=grants,pilot=pilot}
end
return M
