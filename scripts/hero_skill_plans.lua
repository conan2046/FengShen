-- 只保存选择。nil 表示建档时尚未开放，0 表示明确留空。
local S=require("hero_skill")
local R=require("hero_rune")
local M={count=3}
local function slot(i)
    i=math.tointeger(i)
    assert(i and i>=1 and i<=M.count,"无效方案栏位")
    return tostring(i)
end
local function clean(name)
    assert(type(name)=="string","请输入方案名")
    name=name:gsub("^%s+",""):gsub("%s+$","")
    local n=utf8.len(name)
    assert(n and n>=1 and n<=6 and not name:find("%c") and name:gsub("　","")~="","方案名限 1 至 6 个字")
    return name
end
local function validateSnapshot(p)
    assert(type(p)=="table" and type(p.chosen)=="table","神通方案无效")
    for _,field in ipairs{"active","passive","chosen"} do
        for key,value in pairs(p[field]) do
            local i=math.tointeger(key)
            assert(i and i>=1 and key==tostring(i) and (field=="chosen" or i<=(field=="active" and 5 or 4))
                and math.type(value)=="integer" and value>=0,"方案记录无效")
        end
    end
end
function M.validate(book)
    for key,p in pairs(book.list) do
        assert(key==slot(key) and clean(p.skillPlanName)==p.skillPlanName,"神通方案名称无效")
        validateSnapshot(p)
    end
    if book.last then validateSnapshot(book.last) end
    if book.current then slot(book.current) end
end

function M.capture(st)
    local x=st.skills or {}
    local p={active={},passive={},chosen={}}
    local runes=R.open(st)
    for i=1,5 do
        local k=tostring(i)
        if st.actor.level>=S.cfg.active[(i-1)*3+1].level then
            local id=(x.active or {})[k] or 0
            p.active[k]=id
            if runes and id>0 then p.chosen[tostring(id)]=R.equipped(st,id) or 0 end
        end
    end
    for i=1,4 do
        local key=tostring(i)
        if S.slot(st,i) then p.passive[key]=(x.passive or {})[key] or 0 end
    end
    return p
end

-- 按目标槽比较，包括同一招式只换符文的情况。
function M.diff(st,p)
    local x=st.skills or {}
    local rows={}
    for _,k in ipairs{"active","passive"} do
        for i=1,(k=="active" and 5 or 4) do
            local key=tostring(i)
            local a,b=(x[k] or {})[key] or 0,p[k][key]
            local rune=k=="active" and b and p.chosen[tostring(b)] or nil
            if b and (a~=b or rune and (R.equipped(st,b) or 0)~=rune) then
                rows[#rows+1]={kind=k,slot=i,before=a,after=b,
                    oldRune=k=="active" and R.equipped(st,a) or nil,newRune=rune}
            end
        end
    end
    return rows
end
function M.current(st)
    local book=st.skills and st.skills.plans
    if not book then return end
    local match
    for i=1,M.count do
        local p=book.list[tostring(i)]
        if p and #M.diff(st,p)==0 then
            if book.current==i then return i end
            match=match or i
        end
    end
    return match
end
local function check(st,p)
    assert((p.active["1"] or 0)>0,"请先装配基础神通")
    for key,id in pairs(p.active) do
        local s=S.byId[id]
        local i=tonumber(key)
        assert(st.actor.level>=S.cfg.active[(i-1)*3+1].level and
            (id==0 or s and s.slot==i and st.actor.level>=s.level),"主动神通第 "..i.." 槽不可用")
    end
    local used={}
    for i=1,4 do
        local key=tostring(i)
        local id=p.passive[key]
        if id then assert(S.slot(st,i),"被动神通第 "..i.." 槽未开放") end
        id=id or st.skills.passive[key]
        if id and id>0 then
            local s=S.byId[id]
            assert(s and not s.slot and st.actor.level>=s.level,"被动神通第 "..i.." 槽不可用")
            assert(not used[id],s.name.."重复装配")
            used[id]=true
        end
    end
    for k,id in pairs(p.chosen) do
        local s=S.byId[tonumber(k)]
        local r=R.cfg.runes[id]
        assert(s and s.slot and R.open(st),"方案符文尚未开放")
        assert(id==0 or r and r.parent==s.id and R.info(st,id)>0,s.name.."的符文不可用")
    end
end
local function write(map,values)
    for k,id in pairs(values) do map[k]=id>0 and id or nil end
end
function M.change(st,req)
    assert(req.previous==st.sequence.skills-1,"神通已变化，请重新打开方案")
    local x=st.skills
    local book=x.plans or {list={}}
    local op=req.op
    local key=op~="restore" and slot(req.index) or nil
    local p=key and book.list[key]
    if op=="create" or op=="save" then
        assert((op=="create")==(p==nil),"方案状态已变化")
        local fresh=M.capture(st)
        check(st,fresh)
        fresh.skillPlanName=p and p.skillPlanName or clean(req.name)
        book.list[key]=fresh
        book.current=tonumber(key)
    elseif op=="rename" or op=="delete" then
        assert(p,"空方案")
        if op=="rename" then p.skillPlanName=clean(req.name)
        else
            book.list[key]=nil
            if book.current==tonumber(key) then book.current=nil end
        end
    elseif op=="apply" or op=="restore" then
        if op=="restore" then p=book.last end
        assert(p,"没有可用搭配")
        check(st,p)
        if op=="apply" then
            assert(#M.diff(st,p)>0,"已在使用该方案")
            local backup=M.capture(st)
            check(st,backup)
            -- 目标母神通可能原本未上阵，恢复时也应还原它先前佩戴的符文。
            for k in pairs(p.chosen) do backup.chosen[k]=(x.chosen or {})[k] or 0 end
            book.last=backup
            book.current=tonumber(key)
        else
            book.last,book.current=nil,nil
        end
        write(x.active,p.active)
        write(x.passive,p.passive)
        if next(p.chosen) then
            x.chosen=x.chosen or {}
            write(x.chosen,p.chosen)
        end
    else error("未知方案操作") end
    x.plans=book
end
return M
