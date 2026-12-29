-- 遗物奇遇。日常计数、日礼包共用活动日期，里程碑直接读取终身寻宝次数。
local cfg=require("hero_encounter_config")
local M={cfg=cfg,name="遗物奇遇",prefix="encounter",persistent=true}
local limits={}
for _,r in ipairs(cfg.rows) do
    if r.key then limits[r.key]=r.target end
end
local function value(n) return tonumber(n) or 0 end
local function fresh(day,old)
    return {date=day,today={},claimed=old and old.claimed or {}}
end
function M.login(a,n)
    local s=a.encounter
    if not s then return end
    assert(n>=s.date,"设备日期早于奇遇记录")
    if n>s.date then a.encounter=fresh(n,s) end
end
function M.visible(st)
    return st.activity~=nil and require("hero_relic").open(st)
end
function M.record(st,key,n,day)
    if not M.visible(st) or n<=0 then return end
    local a=st.activity
    local now=require("hero_weekly").dayIndex(day or require("hero_gear_battle").day())
    -- 子玩法可能在征战首页刷新活动日期之前跨过零点。
    local s=a.encounter
    if now<a.last or s and now<s.date then return end
    if not s or now>s.date then
        s=fresh(now,s)
        a.encounter=s
    end
    s.today[key]=math.min(limits[key],(s.today[key] or 0)+n)
end
local function context(st,_,write)
    local a=st.activity
    local s=a.encounter or fresh(a.last)
    if write then
        assert(s.date==a.last,"日期已变化，请重新打开遗物奇遇")
        a.encounter=s
    end
    return {s=s,days=1,points=value(st.relic and st.relic.total)}
end
local function measure(v,r) return value(v.s.today[r.key]),r.target end
local function book(s,r) return r.goal and s.claimed or s.today end
local function count(s,r) return value(book(s,r)[tostring(r.id)]) end
local function mark(s,r)
    book(s,r)[tostring(r.id)]=count(s,r)+1
end
function M.validate(st)
    local a=st.activity
    local s=a.encounter
    if not s then return end
    local function valid(n,cap)
        return math.type(n)=="integer" and n>=0 and n<=cap
    end
    assert(M.visible(st) and valid(s.date,3652058) and s.date>=a.last,"奇遇日期无效")
    for k,n in pairs(s.today) do
        if limits[k] then
            assert(valid(n,limits[k]),"奇遇任务计数无效")
        else
            local r=M.byId[tonumber(k)]
            assert(r and k==tostring(r.id) and not r.goal and valid(n,r.limit or 1),"奇遇领取次数无效")
            assert(not r.key or s.today[r.key]==r.target,"奇遇任务未完成")
        end
    end
    for k,n in pairs(s.claimed) do
        local r=M.byId[tonumber(k)]
        assert(r and k==tostring(r.id) and r.goal and n==1 and st.relic and st.relic.total>=r.goal,"累计寻宝领取无效")
    end
end

-- 预览不抽取。领取才从同品质已开放池中抽一件，50 片均为同名残片。
function M.resolve(st,r,items)
    if not r.replace then return end
    local relic=require("hero_relic")
    local pool=relic.pool(st)
    local choices=pool[relic.cfg.items[r.replace].grade]
    assert(#choices>0,"该品质灵宝尚未开放")
    for _,g in ipairs(items) do
        if g.itemId==r.replace then
            local rng=require("hero_random")(st.random.encounter or st.random.gear)
            g.itemId=choices[1+rng:nextInt(#choices)].id
            st.random.encounter=rng.state
            return
        end
    end
    error("缺少奇遇残片奖励")
end
return require("hero_goal_event")(M,context,measure,count,mark)
