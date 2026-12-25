-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{12,0,108,40,2982117,497020,74552925,6500,6500}}
local rows={}
for n=0,1199 do
    local base,step=seeds[n%1+1],n//1
    rows[8212+n]={base[1],base[2]+step*1,base[3],base[4],base[5]+step*300,base[6]+step*50,base[7]+step*7500,base[8],base[9]}
end
rows[9412]={12,1200,109,4800,3342117,557020,83552925,6500,6500}
return rows
