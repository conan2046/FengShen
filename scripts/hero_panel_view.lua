-- 正式 UI、属性提示和比较共用源字典的显示单位。GM 核对页保留原始值。
local A=require("hero_attributes")
local power=require("hero_power")
local M={tabs={{kind=1,title="进攻"},{kind=2,title="防御"},{kind=4,title="灵宠"}},
    main={"hpMax","atk","def"},lists={}}
-- 主角面板只列出给主战灵宠的两项加成，保留源表字段供计算与核对。
local names={followHurt="主战灵宠增伤",followDR="主战灵宠减伤"}
function M.name(key)
    return names[key] or A.definition(key).nameCN
end
for _,tab in ipairs(M.tabs) do M.lists[tab.kind]={} end
for _,def in ipairs(require("hero_stats_config").attributes) do
    if def.isView==1 and def.skillAtrType==0 and def.type~=0 then
        local list=assert(M.lists[def.type],"属性分页缺失 "..def.key)
        list[#list+1]=def.key
    end
end

function M.format(key,n)
    local percent=A.definition(key).viewType==1
    local value=percent and n/100 or n
    local text=string.format(percent and "%.6f" or "%.4f",value):gsub("0+$",""):gsub("%.$","")
    return text..(percent and "%" or "")
end

function M.read(panel)
    local result={level=panel.level,power=power.calculate(panel),fields={}}
    local function fill(list)
        for _,key in ipairs(list) do
            result.fields[key]=M.format(key,A.get(panel,key))
        end
    end
    fill(M.main)
    for _,tab in ipairs(M.tabs) do fill(M.lists[tab.kind]) end
    return result
end
return M
