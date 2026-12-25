-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{9,0,108,40,1342117,223686,33552925,5000,5000}}
local rows={}
for n=0,1049 do
    local base,step=seeds[n%1+1],n//1
    rows[4909+n]={base[1],base[2]+step*1,base[3],base[4],base[5]+step*240,base[6]+step*40,base[7]+step*6000,base[8],base[9]}
end
rows[5959]={9,1050,109,4200,1594117,265686,39852925,5000,5000}
return rows
