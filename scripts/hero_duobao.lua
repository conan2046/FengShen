-- 神器 ID 按封神页签排序。开天印仍以神通账本为唯一来源。其余状态保存在 gear 的事务副本。
local C=require("hero_duobao_config")
local S=require("hero_skill")
local M={cfg=C,books={S.cfg.artifact,C.banner,C.jade},parts={}}
for _,row in ipairs(C.parts) do M.parts[row.id]=row end
local function read(st) return st.gear and st.gear.duobao or {} end
local function write(st)
    local d=read(st)
    st.gear.duobao=d
    return d
end
M.read=read
local function balance(st,id) return tonumber(st.items[tostring(id)]) or 0 end
function M.level(st,k)
    if k==1 then return (S.artifact(st)) end
    local d=read(st)
    return tonumber(d[k==2 and "banner" or "jade"]) or -1
end
function M.open(st)
    return st and st.gear and select(3,S.artifact(st)) or false
end
function M.ready(st,k)
    local n=M.level(st,k)
    local row=M.books[k][n+1]
    return n<0 or row~=nil and balance(st,row.item)>=row.count
end
function M.maxed(st,k) return M.level(st,k)==#M.books[k] end
function M.pot(st)
    local d=read(st)
    return tonumber(d.pot) or 0,tonumber(d.exp) or 0
end
function M.preview(st,amounts)
    local level,exp=M.pot(st)
    local gain,least=0,math.huge
    for k,r in ipairs(C.relics) do
        local n=amounts[k] or 0
        assert(math.type(n)=="integer" and n>=0 and n<=9999,"祭炼数量错误")
        if n>0 then
            assert(M.maxed(st,k) and balance(st,r.material)>=n,"只能投入已满级神器的现有余料")
            gain=gain+n*r.value
            least=math.min(least,r.value)
        end
    end
    exp=exp+gain
    while C.pot[level+1] and exp>=C.pot[level+1].count do
        exp=exp-C.pot[level+1].count
        level=level+1
    end
    return level,exp,gain,level==#C.pot and exp>=least
end
function M.star(st,id)
    return tonumber((read(st).parts or {})[tostring(id)]) or -1
end
function M.quote(st,id)
    local part=assert(M.parts[id],"未知金身部件")
    local star=M.star(st,id)
    if part.closed==1 then return nil,"此部件暂未开放" end
    if star>=#C.stars then return nil,"已达满星" end
    local cost=star<0 and part.count or C.stars[star+1].count
    if star>=0 then
        local names={}
        for _,other in ipairs(C.parts) do
            if other.item==part.item and M.star(st,other.id)<star then names[#names+1]=other.name end
        end
        if #names>0 then
            return cost,"需先将"..table.concat(names,"、")..(star==0 and "铸成" or "升至"..star.."星")
        end
    end
    if balance(st,part.item)<cost then return cost,"神石不足" end
    return cost
end
function M.suit(st)
    local pieces,stars,levels=0,0,{}
    for _,s in pairs(read(st).parts or {}) do pieces=pieces+1;stars=stars+tonumber(s) end
    for i,r in ipairs(C.suit) do
        levels[i]=0
        if pieces>=r.parts then
            for j,t in ipairs(r.gates) do if stars>=t then levels[i]=j end end
        end
    end
    return pieces,stars,levels
end
-- 只记收齐阵眼所需的 UID。旧档只追踪尚在背包或装备中的实例，分解前做最后一次快照。
local function collect(st,set)
    local n=0
    for _ in pairs(set) do n=n+1 end
    if n>=#C.eyes then return n end
    local cfg=require("hero_rift_config").spirits
    for _,v in ipairs(st.powers and st.powers.list or {}) do
        local key=tostring(v.uid)
        local row=cfg[tonumber(v.id)]
        if row and row.quality==C.eyes[1].quality and not set[key] then
            set[key]=1;n=n+1
            if n==#C.eyes then break end
        end
    end
    return n
end
function M.track(st)
    if not st.powers then return end
    local seen=read(st).seen or {}
    if collect(st,seen)>0 then write(st).seen=seen end
end
function M.array(st)
    local d=read(st)
    local seen={}
    for k in pairs(d.seen or {}) do seen[k]=1 end
    local eyes,level=tonumber(d.eyes) or 0,tonumber(d.rank) or 0
    local own=collect(st,seen)
    local tries=tonumber(d.attempts) or 0
    local nextRow=eyes<#C.eyes and C.eyes[eyes+1] or C.ranks[level+1]
    local reason
    if not nextRow then reason="已达满阶"
    elseif eyes<#C.eyes then
        if own<nextRow.amount then reason="赛季器灵收集不足" end
    elseif tries<nextRow.attempts then reason="归墟挑战次数不足"
    elseif balance(st,nextRow.item)<nextRow.count then reason="太虚本源不足" end
    return eyes,level,own,tries,nextRow,reason
end
function M.victory(st)
    local d=write(st)
    d.attempts=(d.attempts or 0)+1
end
function M.dots(st)
    if not M.open(st) then return false,false,false end
    local relic,parts=false,false
    for i,r in ipairs(C.relics) do
        if M.ready(st,i) or M.maxed(st,i) and M.pot(st)<#C.pot and balance(st,r.material)>0 then relic=true end
    end
    for _,r in ipairs(C.parts) do if not select(2,M.quote(st,r.id)) then parts=true;break end end
    return relic,parts,select(6,M.array(st))==nil
end
local function add(list,attrs)
    for _,a in ipairs(attrs) do list[#list+1]={type=a[1],up=a[2],scale=a[3]} end
end
function M.partAttrs(id,star)
    local list={}
    if star>=0 then
        for _,a in ipairs(M.parts[id].attrs) do
            list[#list+1]={type=a[1],up=(a[2][3] or 0)*star+(a[2][4] or 0),
                scale=(a[3][3] or 0)*star+(a[3][4] or 0)}
        end
    end
    return list
end
function M.formationAttrs(eyes,lv)
    local list={}
    if eyes>0 then add(list,C.eyes[eyes].attrs) end
    if lv>0 then add(list,C.ranks[lv].attrs) end
    return list
end
-- 把同来源同属性合并后再交面板计算，避免逐级复乘。
function M.sum(rows)
    local list,index={},{}
    for _,a in ipairs(rows) do
        local r=index[a.type]
        if not r then r={type=a.type,up=0,scale=0};list[#list+1]=r;index[a.type]=r end
        r.up=r.up+a.up;r.scale=r.scale+a.scale
    end
    return list
end
function M.accumulate(book,lv)
    local rows={}
    for i=1,lv do add(rows,book[i].attrs) end
    return M.sum(rows)
end
function M.attributes(st)
    local d,parts=read(st),{}
    for id,n in pairs(d.parts or {}) do
        for _,a in ipairs(M.partAttrs(tonumber(id),tonumber(n))) do parts[#parts+1]=a end
    end
    return M.accumulate(C.jade,tonumber(d.jade) or 0),M.accumulate(C.pot,tonumber(d.pot) or 0),
        M.sum(parts),M.formationAttrs(tonumber(d.eyes) or 0,tonumber(d.rank) or 0)
end
function M.banner(st)
    local lv=M.level(st,2)
    if lv<1 then return end
    local v={rotate=0,talent=0,inherit=0,relief=0,attrs=M.accumulate(C.banner,lv)}
    for i=10,lv,10 do
        local row=C.banner[i]
        v.rotate=math.max(v.rotate,row.rotate)
        for _,k in ipairs({"talent","inherit","relief"}) do v[k]=v[k]+row[k] end
        if row.passive>0 then v[row.passive]=true end
    end
    return v
end
function M.jade(st)
    local v={base=0,high=0,real=0,third=0,cap=0,seats={},quality={0,0}}
    for i=10,M.level(st,3),10 do
        local r=C.jade[i]
        for _,k in ipairs({"base","high","real","third","cap"}) do v[k]=v[k]+r[k] end
        for _,slot in ipairs(r.seat[1]) do v.seats[slot]=r.seat[2] end
        if r.qualityRoll[1]>0 then v.quality=r.qualityRoll end
    end
    return v
end
function M.heal(st)
    local d=read(st)
    if (tonumber(d.eyes) or 0)<4 then return 0 end
    local row=C.ranks[tonumber(d.rank)] or C.eyes[4]
    return C.pvp[1].heals[row.skill-199700]
end
local function valid(n,limit)
    assert(math.type(n)=="integer" and n>=0 and n<=limit,"多宝殿存档字段无效")
end
function M.validate(st)
    local d=read(st)
    for key,limit in pairs({banner=#C.banner,jade=#C.jade,pot=#C.pot,eyes=4,rank=#C.ranks,attempts=9007199254740991,revision=9007199254740991}) do
        valid(d[key] or 0,limit)
    end
    valid(d.exp or 0,C.pot[(d.pot or 0)+1] and C.pot[(d.pot or 0)+1].count-1 or 0)
    if (d.pot or 0)>0 or (d.exp or 0)>0 then
        assert(M.maxed(st,1) or M.maxed(st,2) or M.maxed(st,3),"未满足宝鼎条件")
    end
    local n=0
    for k,x in pairs(d.seen or {}) do
        assert(k:match("^[1-9]%d*$") and st.powers and tonumber(k)<st.powers.nextId and x==1,"器灵收集记录无效")
        n=n+1
    end
    assert(n<=4 and (d.eyes or 0)<=n and (not d.rank or d.eyes==4 and C.ranks[d.rank].attempts<=(d.attempts or 0)),"阵眼进度无效")
    for key,s in pairs(d.parts or {}) do
        local row=M.parts[tonumber(key)]
        assert(row and tostring(row.id)==key and row.closed==0,"金身部件无效")
        valid(s,#C.stars)
        if s>0 then
            for _,r in ipairs(C.parts) do
                if r.item==row.item then assert(M.star(st,r.id)>=s-1,"同组部件星数异常") end
            end
        end
    end
    if d.revision then assert(M.open(st),"多宝殿未开放") end
end
function M.apply(st,q,change)
    assert(M.open(st),"多宝殿未开放")
    local d=write(st)
    assert(q.revision==(d.revision or 0),"多宝殿进度已更新")
    local op=q.op
    if op=="invite" or op=="upgrade" or op=="exchange" then
        local k=q.k
        assert(k==2 or k==3,"神器不符")
        local field=k==2 and "banner" or "jade"
        local lv=M.level(st,k)
        assert(q.level==lv,"神器等级已变化")
        if op=="invite" then
            assert(lv<0,"已请宝")
            d[field]=0
        else
            local row=assert(M.books[k][lv+1],"请先请宝或已满级")
            if op=="exchange" then
                local deal=S.cfg.artifactExchange
                valid(q.count,balance(st,deal.cost)//deal.price)
                assert(q.count>0,"兑换数量无效")
                change(st,deal.cost,-q.count*deal.price)
                change(st,row.item,q.count)
            else
                assert(balance(st,row.item)>=row.count,"修炼材料不足")
                change(st,row.item,-row.count)
                d[field]=lv+1
            end
        end
    elseif op=="forge" then
        local part=assert(M.parts[q.id])
        local star=M.star(st,q.id)
        assert(q.star==star,"部件星数已变化")
        local cost,reason=M.quote(st,q.id)
        assert(not reason,reason)
        change(st,part.item,-cost)
        d.parts=d.parts or {}
        d.parts[tostring(part.id)]=star+1
    elseif op=="array" then
        M.track(st)
        local eyes,level,_,_,row,reason=M.array(st)
        assert(eyes==q.eyes and level==q.rank,"阵法已更新")
        assert(not reason,reason)
        if eyes<4 then d.eyes=eyes+1
        else change(st,row.item,-row.count);d.rank=level+1 end
    elseif op=="pot" then
        local lv,exp=M.pot(st)
        assert(lv==q.level and exp==q.exp and lv<#C.pot,"宝鼎等级已变化")
        local to,remain,gain,excess=M.preview(st,q.amounts)
        assert(gain>0 and not excess,"祭炼数量为空或超过满级所需")
        for k,r in ipairs(C.relics) do
            if (q.amounts[k] or 0)>0 then change(st,r.material,-q.amounts[k]) end
        end
        d.pot,d.exp=to,to==#C.pot and 0 or remain
    else error("无效多宝殿操作") end
    d.revision=q.revision+1
    M.validate(st)
    return {action=op,revision=d.revision}
end
return M
