-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{17,0,108,40,6902117,1150353,172552925,9000,9000},{17,1,108,40,6902517,1150420,172562925,9000,9000},{17,2,108,40,6902917,1150486,172572925,9000,9000}}
local rows={}
for n=0,1449 do
    local base,step=seeds[n%3+1],n//3
    rows[14717+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*1200,base[6]+step*200,base[7]+step*30000,base[8],base[9]}
end
rows[16167]={17,1450,109,5800,7482117,1247020,187052925,9000,9000}
return rows
