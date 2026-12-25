-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{3,0,108,20,1117,186,27925,2000,2000},{3,1,108,20,1137,189,28425,2000,2000},{3,2,108,20,1157,192,28925,2000,2000}}
local rows={}
for n=0,59 do
    local base,step=seeds[n%3+1],n//3
    rows[83+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*60,base[6]+step*10,base[7]+step*1500,base[8],base[9]}
end
rows[143]={3,60,109,120,2317,386,57925,2000,2000}
return rows
