-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{2,0,108,20,317,52,7925,1500,1500},{2,1,108,20,327,54,8175,1500,1500},{2,2,108,20,337,56,8425,1500,1500}}
local rows={}
for n=0,39 do
    local base,step=seeds[n%3+1],n//3
    rows[42+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*30,base[6]+step*5,base[7]+step*750,base[8],base[9]}
end
rows[82]={2,40,109,80,717,119,17925,1500,1500}
return rows
