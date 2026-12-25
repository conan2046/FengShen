-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{1,0,108,20,117,19,2925,1000,1000},{1,1,108,20,121,20,3025,1000,1000},{1,2,108,20,125,20,3125,1000,1000}}
local rows={}
for n=0,19 do
    local base,step=seeds[n%3+1],n//3
    rows[21+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*12,base[6]+step*2,base[7]+step*300,base[8],base[9]}
end
rows[41]={1,20,109,40,197,32,4925,1000,1000}
return rows
