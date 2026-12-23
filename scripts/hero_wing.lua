-- 外观按本体阶数永久激活。已激活集合由进度推导，不保存重复的领取标记。
local cfg=require("hero_wing_config")
local lookup=require("hero_config_pages")(cfg.pages)
local rules=cfg.rules
local M={sets=cfg.sets,rules=rules,last=cfg.pages[#cfg.pages].last}
local stages={}
local up,down,count=0,0,0
for _,s in ipairs(cfg.sets) do
    up,down,count=up+s.arenaUp,down+s.arenaDown,count+1
    stages[s.stage]={up=up,down=down,count=count}
end

function M.open(st)
    return require("hero_main_task").claimed(st,rules.unlockTask)
end
function M.hint(st)
    return require("hero_main_task").stageHint(st,rules.unlockTask)
end

-- 一次只读所在阶的分片，字段顺序对应源表本体的非主键列。
function M.level(id)
    local r=lookup(id)
    if not r then return end
    return {stage=r[1],level=r[2],material=r[3],cost=r[4],atk=r[5],def=r[6],hp=r[7],
        arenaUp=r[8],arenaDown=r[9]}
end

function M.validate(st)
    local w=st.gear.wing
    assert(M.open(st) and math.tointeger(w.id) and math.tointeger(w.bless) and math.tointeger(w.wear),"羽翼进度无效")
    local row=assert(lookup(w.id),"羽翼等级无效")
    assert(w.bless==0 or row[3]==rules.feather and w.bless>0 and w.bless<row[4],"羽翼祝福值无效")
    assert(w.wear==0 or cfg.sets[w.wear] and cfg.sets[w.wear].stage<=row[1],"羽翼尚未激活")
    local seen=w.seen or 0
    assert(math.tointeger(seen) and seen>=0 and seen<(1<<stages[row[1]].count),"羽翼查看记录无效")
end

-- 兼容已过开放任务的旧档。首次实际操作才随资源事务写入。
function M.view(st)
    if not M.open(st) then return end
    local w=st.gear.wing
    local id=w and tonumber(w.id) or 1
    local row=M.level(id)
    local owns=stages[row.stage]
    local bless=w and tonumber(w.bless) or 0
    local wear=w and tonumber(w.wear) or rules.defaultSet
    local have=tonumber(st.items[tostring(row.material)] or 0)
    local need=row.cost-bless
    local seen=tonumber(w and w.seen or 0)
    return {id=id,row=row,wear=wear,bless=bless,have=have,need=need,advance=row.material==rules.breath,
        seen=seen,unread=((1<<owns.count)-1)&~seen,
        count=owns.count,skinUp=owns.up,skinDown=owns.down,up=row.arenaUp+owns.up,down=row.arenaDown+owns.down,
        ready=need>0 and have>=need}
end

function M.attributes(st,arena)
    local v=M.view(st)
    if not v then return end
    local attrs={{type=4,up=v.row.atk},{type=5,up=v.row.def},{type=6,up=v.row.hp}}
    -- 60、61 会参与战力压制，仅擂台快照加入，避免间接影响征战。
    if arena then
        attrs[4],attrs[5]={type=60,up=v.up},{type=61,up=v.down}
    end
    return attrs
end

function M.apply(st,req,change)
    local v=assert(M.view(st),"羽翼尚未开放")
    assert(v.id==req.level,"羽翼等级已变化")
    local w={id=v.id,wear=v.wear,bless=v.bless,seen=v.seen}
    local result={op=req.op,spent=0}
    if req.op=="read" or req.op=="wear" or req.op=="remove" then
        local s=assert(cfg.sets[req.setId],"羽翼不存在")
        assert(s.stage<=v.row.stage,"羽翼尚未激活")
        w.seen=w.seen|(1<<(s.id-1))
        if req.op~="read" then
            assert((req.op=="remove")==(w.wear==s.id),"佩戴状态已变化")
            w.wear=req.op=="remove" and 0 or s.id
        end
    else
        assert(v.id<M.last,"羽翼已满级")
        assert(req.op==(v.advance and "advance" or "train"),"羽翼操作已变化")
        assert(v.have>0 and (not v.advance or v.ready),v.advance and "凤息不足" or "天羽不足")
        local n=math.min(v.have,v.need)
        change(st,v.row.material,-n)
        result.spent=n
        if n==v.need then
            w.id,w.bless=w.id+1,0
            result.upgraded=true
            if v.advance then
                result.unlocked={}
                for i=v.count+1,stages[v.row.stage+1].count do
                    table.insert(result.unlocked,cfg.sets[i].nameCN)
                end
            else
                require("hero_progress").event(st,{type=17,count=1})
            end
        else
            w.bless=w.bless+n
        end
    end
    st.gear.wing=w
    return result
end
return M
