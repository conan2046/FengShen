-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{14,0,108,40,4362117,727020,109052925,7500,7500},{14,1,108,40,4362457,727076,109061425,7500,7500},{14,2,108,40,4362797,727133,109069925,7500,7500}}
local rows={}
for n=0,1299 do
    local base,step=seeds[n%3+1],n//3
    rows[10664+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*1020,base[6]+step*170,base[7]+step*25500,base[8],base[9]}
end
rows[11964]={14,1300,109,5200,4804117,800686,120102925,7500,7500}
return rows
