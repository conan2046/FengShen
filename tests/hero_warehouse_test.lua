local R=require("hero_resources")
local W=require("hero_warehouse")
local Save=require("hero_resource_save")
local cfg=require("hero_warehouse_config")
local day="2026-12-20"
local function new(items) return R.new(items,day) end
local function qty(st,id) return R.balance(st,id) end
local function craft(st,id,amounts)
    return R.compose(st,(st.sequence.compose or 0)+1,{id=id,amounts=amounts})
end
local st=new({[105]=100,[103]=991,[100]=203,[371]=0,[next(cfg.hidden)]=100})
local rows=W.list(st,false)
assert(#rows==2 and rows[1].id==103 and rows[2].id==100)
assert(#W.list(new({}),false)==0)
local many={}
for _,id in ipairs({124,156,119,100,103,115,110,121,123,368,371,370,369,296,297,273,278}) do many[id]=50 end
local long=W.list(new(many),false)
assert(#long==17 and not require("hero_reward_view").before(long[1],long[1]))
local list=W.list(st,true)
assert(#list==15 and list[1].id==2009001 and list[2].id==368 and list[15].id==160)
assert(not W.recipe(2000002) and not pcall(craft,st,2000002,{[2000007]=1}))
for _,row in ipairs(list) do
    assert(row.count==0 and not row.red)
    local items,amounts={},{}
    for _,c in ipairs(W.recipe(row.id).costs) do items[c[1]]=c[2];amounts[c[1]]=1 end
    local source=new(items)
    assert(W.red(source)==(W.recipe(row.id).red==0))
    local out,receipt=craft(source,row.id,amounts)
    assert(receipt.grants[1].count==#W.recipe(row.id).costs and qty(out,row.id)==receipt.grants[1].count)
    for id,n in pairs(items) do assert(qty(out,id)==0 and qty(source,id)==n) end
end
st=new({[124]=250,[156]=9})
rows=W.rows(st,119)
local amounts,total,any=W.selection(rows)
assert(not W.red(st) and total==1 and any and amounts[124]==1 and not amounts[156])
rows[1].n=0
local _,n,can=W.selection(rows)
assert(n==0 and can)
local out=craft(st,119,{[124]=2})
assert(qty(out,119)==2 and qty(out,124)==50 and qty(out,156)==9)
for _,bad in ipairs({{}, {[124]=0}, {[124]=-1}, {[124]=1.1}, {[124]=3},
    {[124]=1,[156]=1}, {[124]=1,[245]=1}, {[124]=math.maxinteger}}) do
    assert(not pcall(craft,st,119,bad) and qty(st,124)==250 and not st.sequence.compose)
end
assert(not pcall(craft,new({[371]=100,[368]=R.item(368).ownnum}),368,{[371]=1}))
local GD=require("gamedata")
local previous,save=GD.main,GD.SaveNow
GD.main=Save.stage({},new({[124]=250,[156]=10}))
local req={id=119,amounts={[124]=2,[156]=1}}
local original=GD.main.heroResources
for _,fail in ipairs({function()return false end,function()error("write failed")end}) do
    GD.SaveNow=fail
    assert(not GD.ChangeHeroResources("compose",1,req))
    assert(GD.main.heroResources==original and W.red(original))
end
local writes,saved=0
GD.SaveNow=function()
    writes=writes+1
    saved=Save.stage({},Save.read(GD.main))
    return true
end
assert(GD.ChangeHeroResources("compose",1,req))
GD.main=saved
assert(saved.heroResources.items["119"]=="3" and saved.heroResources.sequence.compose=="1")
local loaded=Save.read(saved)
assert(not W.red(loaded) and qty(loaded,124)==50 and qty(loaded,156)==0)
local ok,dup=GD.ChangeHeroResources("compose",1,req)
assert(ok and dup.duplicate and writes==1 and qty(Save.read(GD.main),119)==3)
GD.main,GD.SaveNow=previous,save
print("hero_warehouse_test OK")
