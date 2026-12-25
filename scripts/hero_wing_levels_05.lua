-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{5,0,108,30,7717,1286,192925,3000,3000},{5,1,108,30,7757,1292,193925,3000,3000},{5,2,108,30,7797,1299,194925,3000,3000}}
local rows={}
for n=0,279 do
    local base,step=seeds[n%3+1],n//3
    rows[265+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*120,base[6]+step*20,base[7]+step*3000,base[8],base[9]}
end
rows[545]={5,280,109,840,18917,3152,472925,3000,3000}
return rows
