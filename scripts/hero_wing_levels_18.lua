-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{18,0,108,40,7882117,1313686,197052925,9500,9500}}
local rows={}
for n=0,1499 do
    local base,step=seeds[n%1+1],n//1
    rows[16168+n]={base[1],base[2]+step*1,base[3],base[4],base[5]+step*420,base[6]+step*70,base[7]+step*10500,base[8],base[9]}
end
rows[17668]={18,1500,109,6000,8512117,1418686,212802925,9500,9500}
return rows
