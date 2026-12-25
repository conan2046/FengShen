-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{19,0,108,40,8932117,1488686,223302925,10000,10000},{19,1,108,40,8932557,1488760,223313925,10000,10000},{19,2,108,40,8932997,1488833,223324925,10000,10000}}
local rows={}
for n=0,1549 do
    local base,step=seeds[n%3+1],n//3
    rows[17669+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*1320,base[6]+step*220,base[7]+step*33000,base[8],base[9]}
end
rows[19219]={19,1550,109,6200,9614117,1602353,240352925,10000,10000}
return rows
