-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{7,0,108,40,198117,33019,4952925,4000,4000},{7,1,108,40,198317,33052,4957925,4000,4000},{7,2,108,40,198517,33086,4962925,4000,4000}}
local rows={}
for n=0,2519 do
    local base,step=seeds[n%3+1],n//3
    rows[1387+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*600,base[6]+step*100,base[7]+step*15000,base[8],base[9]}
end
rows[3907]={7,2520,109,4000,702117,117020,17552925,4000,4000}
return rows
