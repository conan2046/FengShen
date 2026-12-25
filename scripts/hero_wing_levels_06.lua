-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{6,0,108,30,30117,5019,752925,3500,3500},{6,1,108,30,30197,5032,754925,3500,3500},{6,2,108,30,30277,5046,756925,3500,3500}}
local rows={}
for n=0,839 do
    local base,step=seeds[n%3+1],n//3
    rows[546+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*240,base[6]+step*40,base[7]+step*6000,base[8],base[9]}
end
rows[1386]={6,840,109,2520,97317,16219,2432925,3500,3500}
return rows
