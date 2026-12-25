-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{11,0,108,40,2380117,396686,59502925,6000,6000},{11,1,108,40,2380397,396733,59509925,6000,6000},{11,2,108,40,2380677,396780,59516925,6000,6000}}
local rows={}
for n=0,1149 do
    local base,step=seeds[n%3+1],n//3
    rows[7061+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*840,base[6]+step*140,base[7]+step*21000,base[8],base[9]}
end
rows[8211]={11,1150,109,4600,2702117,450353,67552925,6000,6000}
return rows
