-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{20,0,108,40,10054117,1675686,251352925,10500,10500},{20,1,108,40,10054577,1675763,251364425,10500,10500},{20,2,108,40,10055037,1675840,251375925,10500,10500}}
local rows={}
for n=0,1598 do
    local base,step=seeds[n%3+1],n//3
    rows[19220+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*1380,base[6]+step*230,base[7]+step*34500,base[8],base[9]}
end
rows[20819]={20,1599,0,0,10789657,1798276,269741425,10500,10500}
return rows
