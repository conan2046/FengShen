-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{15,0,108,40,5144117,857353,128602925,8000,8000}}
local rows={}
for n=0,1349 do
    local base,step=seeds[n%1+1],n//1
    rows[11965+n]={base[1],base[2]+step*1,base[3],base[4],base[5]+step*360,base[6]+step*60,base[7]+step*9000,base[8],base[9]}
end
rows[13315]={15,1350,109,5400,5630117,938353,140752925,8000,8000}
return rows
