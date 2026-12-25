-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{4,0,108,20,2917,486,72925,2500,2500}}
local rows={}
for n=0,119 do
    local base,step=seeds[n%1+1],n//1
    rows[144+n]={base[1],base[2]+step*1,base[3],base[4],base[5]+step*30,base[6]+step*5,base[7]+step*750,base[8],base[9]}
end
rows[264]={4,120,109,280,6517,1086,162925,2500,2500}
return rows
