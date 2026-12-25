-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{16,0,108,40,5990117,998353,149752925,8500,8500},{16,1,108,40,5990497,998416,149762425,8500,8500},{16,2,108,40,5990877,998480,149771925,8500,8500}}
local rows={}
for n=0,1399 do
    local base,step=seeds[n%3+1],n//3
    rows[13316+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*1140,base[6]+step*190,base[7]+step*28500,base[8],base[9]}
end
rows[14716]={16,1400,109,5600,6522117,1087020,163052925,8500,8500}
return rows
