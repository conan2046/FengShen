-- 由 Luban/gen_hero_wing.py 从 R-羽翼_HeroWing.xlsx 生成。
local seeds={{10,0,108,40,1834117,305686,45852925,5500,5500},{10,1,108,40,1834377,305730,45859425,5500,5500},{10,2,108,40,1834637,305773,45865925,5500,5500}}
local rows={}
for n=0,1099 do
    local base,step=seeds[n%3+1],n//3
    rows[5960+n]={base[1],base[2]+step*3,base[3],base[4],base[5]+step*780,base[6]+step*130,base[7]+step*19500,base[8],base[9]}
end
rows[7060]={10,1100,109,4400,2120117,353353,53002925,5500,5500}
return rows
