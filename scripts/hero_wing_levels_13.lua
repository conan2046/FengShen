-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{13,0,108,40,3642117,607020,91052925,7000,7000},{13,1,108,40,3642437,607073,91060925,7000,7000},{13,2,108,40,3642757,607126,91068925,7000,7000}}
local rows={}
for n=0,1249 do
    local base,step=seeds[n%3+1],n//3
    rows[9413+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*960,base[6]+step*160,base[7]+step*24000,base[8],base[9]}
end
rows[10663]={13,1250,109,5000,4042117,673686,101052925,7000,7000}
return rows
