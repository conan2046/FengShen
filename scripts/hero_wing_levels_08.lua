-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{8,0,108,40,902117,150353,22552925,4500,4500},{8,1,108,40,902337,150390,22558425,4500,4500},{8,2,108,40,902557,150426,22563925,4500,4500}}
local rows={}
for n=0,999 do
    local base,step=seeds[n%3+1],n//3
    rows[3908+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*660,base[6]+step*110,base[7]+step*16500,base[8],base[9]}
end
rows[4908]={8,1000,109,4000,1122117,187020,28052925,4500,4500}
return rows
