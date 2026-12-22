-- 洞府器灵。设计坐标由 hero_dialog 统一换算。持久状态只从资源账本读取。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Q=require("hero_spirit")
local cfg=Q.cfg
local save=require("hero_resource_save")
local M={}
local c
local draw,details,book,stats,upgrade,salvage,refine
local D,skin,art,V=require("hero_dialog"),require("hero_realm_skin"),require("hero_art"),require("hero_gear_view_config")
local put,word,rect=D.put,D.word,D.rect
local slots=Q.slots
local white,gold,ink=D.white,{255,222,146,255},D.ink
local function image(p,path,x,y,w,h)
 return put(p,UI.Panel{backgroundImage=path,backgroundFit="contain",pointerEvents="none"},x,y,w,h)
end
local function glyph(p,i,x,y,s)
 local a=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},x,y,s,s)
 image(a,"image/ui_atlases/hero_skills.png",(4-(i-1)%8)*s,(4-(i-1)//8)*s,8*s,8*s)
end

local skill=require('hero_skill')
local attr=require('hero_attributes')
local entry=require('hero_config_pages')(require('hero_special_config').entries)

local sets=cfg.sets
local brown,active,muted={138,73,33,255},{30,119,76,255},{136,107,83,255}

local function gear(p,x,y,v,s,book,dim)
 local slot=slots[v.type]
 local frame=put(p,UI.Panel(art.frame(slot,v.quality)),x,y,s,s)
 frame.spiritFrame=true
 local path=art.icon(slot,cfg.items[v.id].art)
 local suit=sets[cfg.items[v.id].suit]
 image(frame,path,s/2,s*(book and .5 or .45),s*(book and .78 or .72),s*(book and .78 or .72))
 if v.locked then glyph(frame,35,s-12,12,26) end
 if suit then
  rect(frame,12,s-12,26,26,{255,238,193,255},ink,14)
  glyph(frame,suit.glyph,12,s-12,23)
 end
 if not book then
  local label,set=require("ui_item_level_badge").Equipment(nil,s*1.5)
  frame:AddChild(label);set(v)
 end
 if dim then frame:SetStyle{opacity=.48} end
 return frame
end
local function attrName(e)
 local a=attr.definition(e.type)
 local sk=skill.byId[e.arg]
 return sk and sk.name.."·"..a.nameCN:gsub("技能","") or a.nameCN
end
local function value(n,percent)
 return (n>=0 and "+" or "")..(percent and string.format("%g%%",n/100) or tostring(n))
end
local function heading(p,y,title,w)
 for _,a in ipairs({-1,1}) do
  rect(p,w/2+a*(w/4+38),y,w/2-130,1.2,{182,139,87,185})
 end
 word(p,title,w/2,y,171,37,22,brown)
end
local function scroller(p,opt,x,y,w,h,content)
 local a=put(p,UI.ScrollView{scrollY=true,showScrollbar=false},x,y,w,h)
 opt.setupScroll(a)
 local b=UI.Panel{width=w*1.5,height=content*1.5,flexShrink=0,pointerEvents="box-none"}
 a:AddChild(b);return b,a
end
local function badge(p,x,y,i,title)
 local a,b,c=require("hero_home").actionBadge()
 put(p,a,x,y,68,70)
 if i==6 then put(c,require("hero_icon")("actions",4,69),27,26,46,46)
 else glyph(c,i,27,27,47) end
 word(p,title,x,y+37,110,29,20,white,"#462412")
end
local function strip(p,x,y,w,h)
 rect(p,x,y,w,h,{64,40,31,220},{239,190,113,255},h*.68)
end
local function tab(p,x,name,on)
 image(p,"image/evolution/Button_Skill_"..(on and "Selected" or "Normal")..".png",x,1232,152,68)
 word(p,name,x,1231,119,45,26,white,"#4F2513")
end

function M.active() return c~=nil end
local function dismiss()
 if c and c.overlay then c.overlay:Destroy();c.overlay=nil end
end
function M.close()
 if not c then return end
 dismiss()
 local old=c;c=nil
 old.root:Destroy()
 old.close()
end
local function tap(p,id,x,y,w,h,fn)
 local owner=c
 return put(p,UI.Panel{id="spirit_"..id,onClick=function()
  if c==owner then fn() end
 end},x,y,w,h)
end
local function screen(back)
 dismiss()
 -- 始终最后挂遮罩。局部 zIndex 会触发同级不稳定排序，关窗后底板可能盖住按钮。
 local layer=put(c.root,UI.Panel{id="spirit_mask",backgroundColor={15,8,10,178},
   onClick=function() if c then (back or dismiss)() end end},360,640,720,1280)
 c.overlay=layer
 return layer
end
local function modal(title,h,back)
 local panel=D.card(screen(back),360,640,606,h,c.opt)
 skin.heading(panel,title,"spirit_close",back or dismiss,c.opt.bindPressFeedback)
 return panel
end
local function commit(req,after)
 local ctx=c
 if not ctx or ctx.busy then return end
 ctx.busy=true
 local ok,result=GD.ChangeHeroResources("spirit",(ctx.st.sequence.spirit or 0)+1,req)
 ctx.busy=false
 if not ok then ctx.opt.notify((tostring(result):gsub("^.-:%d+: ","")));return end
 if result.duplicate then ctx.opt.notify("器灵已变化，请重新选择");draw();return end
 c.selected=nil
 draw()
 if after then after(result) end
end
local function lines(s,width)
 local a,t,n={},"",0
 local i=1
 while i<=#s do
  local v=s:match("^[%d%.%%]+",i) or utf8.char(utf8.codepoint(s,i))
  local len=v:byte()<128 and .56*#v or 1
  if v=="\n" or n+len>width and not ("，。、；。"):find(v,1,true) then
   if #t>0 then a[#a+1]=t end
   n,t=0,""
  end
  if v~="\n" then t=t..v;n=n+len end
  i=i+#v
 end
 if #t>0 then a[#a+1]=t end
 return a
end
local function totalsText(sums)
 local a={}
 for _,id in ipairs({120,121})do
  if sums[id] then a[#a+1]=require("hero_reward_view").describe(id).name.." ×"..sums[id] end
 end
 return table.concat(a,"    ")
end
local function info(title,text)
 local a=lines(text,22)
 local h=math.min(910,155+#a*35)
 local panel=modal(title,h)
 local body=scroller(panel,c.opt,303,h/2+15,528,h-108,math.max(h-108,#a*35+14))
 for i,line in ipairs(a) do word(body,line,264,i*35-10,506,34,22,ink,nil,"left") end
end
local suitText=Q.suitText
local function bookItem(v)
 local row=cfg.items[v.id]
 local text=V.palette[v.quality].name.."  "..Q.description(row)
 local a=lines(text,22)
 local panel=modal(row.nameCN,math.min(970,150+#a*34),function()book(row.suit>0)end)
 for i,line in ipairs(a)do word(panel,line,303,55+i*34,512,34,22)end
end
book=function(suits)
 local veil=screen()
 local opt,owned=c.opt,c.owned
 local win=put(veil,UI.Panel{},360,650,649,1023)
 local panel=D.card(win,324.5,481.5,649,963,opt)
 skin.heading(panel,"器灵图鉴","bookClose",dismiss,opt.bindPressFeedback)
 local groups,groupIds={},{}
 for id,row in pairs(cfg.items) do
  local k=row.suit
  if (k>0)==suits and row.hidden~=1 then

   local key=suits and k or row.quality
   if not groups[key] then groups[key]={};groupIds[#groupIds+1]=key end
   local g=groups[key]
   g[#g+1]={id=id,type=row.slot,quality=row.quality}
  end
 end
 table.sort(groupIds,function(a,b)if suits then return a<b end return a>b end)
 local len=14
 for _,k in ipairs(groupIds) do
  local g=groups[k]
  table.sort(g,function(a,b)
   if a.quality~=b.quality then return a.quality>b.quality end
   if a.type~=b.type then return a.type<b.type end
   return a.id<b.id
  end)
  len=len+78+math.ceil(#g/5)*129
 end

 rect(panel,324.5,490,589,854,{89,53,23,28},nil,10)
 local body=scroller(panel,opt,324.5,490,587,854,len)
 local y=6
 for _,k in ipairs(groupIds)do
  local g=groups[k]
  local name=suits and sets[k].nameCN.."套装" or V.palette[k].name.."器灵"
  local n=0
  for _,v in ipairs(g)do if owned[v.id] then n=n+1 end end
  heading(body,y+34,name.."  "..n.."/"..#g,587)
  if suits then local mark=rect(body,194,y+34,32,32,{255,238,193,255},ink,16);glyph(mark,sets[k].glyph,15,15,28) end
  y=y+72
  for i,v in ipairs(g)do
   do
    local x=61.5+116*((i-1)%5)
    local frame=gear(body,x,y+58,v,106,true,not owned[v.id])
    tap(body,"book_"..v.id,x,y+58,106,106,function()bookItem(v)end)
    if owned[v.id] then glyph(frame,45,92,13,29) end
   end
   if i%5==0 or i==#g then y=y+129 end
  end
  y=y+6

 end
 D.button(win,"suits","套装",397,985,not suits,function()book(true)end,true)
 D.button(win,"spirits","器灵",534,985,suits,function()book(false)end,true)
end
stats=function()
 local veil=screen()
 local opt=c.opt
 local panel=D.card(veil,360,629,648,902,opt)
 skin.heading(panel,"器灵总属性","statsClose",dismiss,opt.bindPressFeedback)
 local totals,rows={},{}
 local function add(t,arg,n,ratio)
  local key=t..":"..arg..":"..tostring(ratio)
  if not totals[key] then
   local r={type=t,arg=arg,n=0,ratio=ratio}
   totals[key]=r;rows[#rows+1]=r
  end
  totals[key].n=totals[key].n+n
 end
 for _,v in pairs(c.worn)do
  if cfg.items[v.id] then
  for _,e in ipairs(v.attributes)do add(e[1],0,e[2],true)end
  for _,e in ipairs(v.randomAttributes)do
   if e.up~=0 then add(e.type,e.arg,e.up,attr.definition(e.type).viewType==1)end
   if e.scale~=0 then add(e.type,e.arg,e.scale,true)end
  end
  end
 end
 table.sort(rows,function(a,b)
  if (a.arg==0)~=(b.arg==0) then return a.arg==0 end
  if a.type~=b.type then return a.type<b.type end
  if a.arg~=b.arg then return a.arg<b.arg end
  return not a.ratio and b.ratio
 end)
 word(panel,"已装配器灵  "..c.count.." 件",324,79,422,42,24,brown)
 local h=740
 rect(panel,324,483,596,h+12,{105,62,22,22},nil,10)
 local holder=scroller(panel,opt,324,483,588,h,math.max(h,math.ceil(#rows/2)*47))
 for i,r in ipairs(rows) do
  local x=147+294*((i-1)%2)
  local y=23+((i-1)//2)*47
  if i%2==1 and i<#rows-1 then rect(holder,294,y+23,560,1,{112,79,37,56}) end
  word(holder,attrName(r),x-47,y,175,42,20,ink,nil,"left")
  word(holder,value(r.n,r.ratio),x+87,y,94,42,20,{163,72,20,255},nil,"right")
 end
 word(veil,"点击空白处关闭",360,1184,316,56,24,white,"#29190E")
end

details=function(selected)
 local v=c.all[selected]
 if not v then return end
 local opt=c.opt
 local prev=c.worn[v.type]
 if prev and not cfg.items[prev.id] then
  c.opt.notify("请先在神通中卸下原赛季器灵");return
 end
 local compare=prev and prev~=v
 local veil=screen()
 local equipped=prev and Q.score(c.st,prev) or 0
 local score=v==prev and equipped or Q.score(c.st,v)
 local delta=score-equipped

 local function card(x,v,candidate)
  local row=cfg.items[v.id]
  local suit=sets[row.suit]
  local top=132
  local y=306+#v.randomAttributes*41+8
  local parts,descs={},{}
  local endY=y-12
  if suit then
   local found={}
   for _,r in pairs(cfg.items)do if r.suit==row.suit then found[r.slot]=true end end
   for i=1,12 do if found[i] then parts[#parts+1]=i end end
   endY=y+71+#parts*25+18
   for i,tier in ipairs(suit.tiers)do
    descs[i]=lines(cfg.passives[tier[2]].definitionCN,11)
    endY=endY+23*#descs[i]+7
   end
  elseif row.season or row.effect>0 then
   descs=lines((row.season and ("秘境能量 +"..row.power.."\n") or "")..
       (row.effect>0 and cfg.passives[row.effect].definitionCN or ""),10)
   endY=y+43+27*#descs
  end
  local h=math.min(candidate and 960 or 1025,endY+(candidate and 106 or 22))
  local panel=D.card(veil,x,top+h/2,302,h,opt)
  gear(panel,151,15,v,111)
  word(panel,candidate and "待装配" or "已装配",54,49,68,31,19,candidate and brown or active)
  glyph(panel,35,254,36,27)
  word(panel,v.locked and "已锁定" or "未锁定",254,61,68,24,16,brown)
  tap(panel,"lock_"..v.uid,254,45,68,66,function()
   commit({action="lock",uid=v.uid},function()details(selected)end)
  end)
  local name=row.nameCN
  word(panel,V.palette[v.quality].name.."  "..name,151,96,264,42,27,suit and active or brown)
  rect(panel,151,142,260,46,{85,48,29,255},{220,155,66,255},21)
  local points=candidate and score or equipped
  word(panel,"评分",compare and 67 or 88,141,71,34,22,white)
  word(panel,tostring(points),compare and 143 or 186,141,compare and 91 or 123,38,29,gold)
  if compare and not candidate then word(panel,"当前",231,142,65,34,18,{237,202,156,255}) end
  if candidate and compare then
   word(panel,(delta>=0 and "+" or "")..delta,230,142,74,34,20,delta>=0 and {145,255,163,255} or {255,161,122,255})
  end
  rect(panel,151,193,254,37,{241,223,187,255},{203,160,99,235},8)
  word(panel,"物品等级",98,192,134,36,21)
  word(panel,tostring(v.level),221,192,70,36,23,brown)
  local function pair(y,label,num)
   word(panel,label,107,y,156,30,20,ink,nil,"left")
   word(panel,num,230,y,84,30,20,brown,nil,"right")
  end
  pair(235,attr.definition(v.attributes[1][1]).nameCN,value(v.attributes[1][2],true))
  heading(panel,272,"属性",302)
  for i,e in ipairs(v.randomAttributes)do
   local range=entry(e.entryId).effect[2]
   local pct=range[2]>range[1] and (e.up-range[1])/(range[2]-range[1]) or 1
   assert(pct>=0 and pct<=1)
   local y=306+(i-1)*41
   pair(y,attrName(e),value(e.up,attr.definition(e.type).viewType==1))
   rect(panel,151,y+17,242,5,{220,199,165,255})
   if pct>0 then rect(panel,30+121*pct,y+17,242*pct,5,{194,121,34,255}) end
   for j=1,3 do rect(panel,30+60.5*j,y+17,2,6,{255,247,227,255}) end
  end

  local bottom=h-(candidate and 99 or 25)
  local body=panel
  if endY>bottom then
   local height=bottom-y+18
   local list=scroller(panel,opt,151,y-18+height/2,302,height,endY-y+36)
   body=list;y=18
  end
  if suit then
   local n=c.counts[row.suit] or 0
   heading(body,y,"套装效果",302)
   y=y+37
   local medallion=rect(body,58,y,32,32,{255,238,193,255},ink,16)
   glyph(medallion,suit.glyph,15,15,28)
   word(body,suit.nameCN.."套装  ("..n.."/"..suit.tiers[#suit.tiers][1]..")",166,y,204,36,22,active)
   y=y+34
   for _,i in ipairs(parts)do
    local item=c.worn[i]
    local on=item and cfg.items[item.id] and cfg.items[item.id].suit==row.suit
    if on then
     word(body,V.palette[item.quality].name,63,y,58,26,17,active)
     glyph(body,45,241,y,21)
    end
    word(body,suit.nameCN..V.slots[slots[i]].suffix,159,y,131,28,19,on and active or muted,nil,"left")
    y=y+25
   end
   rect(body,151,y-6,245,1.5,{201,162,96,255})
   y=y+18
   for i,desc in ipairs(descs)do
    local goal=suit.tiers[i][1]
    word(body,goal.."件",46,y,44,28,18,n>=goal and active or muted)
    for _,line in ipairs(desc)do
     word(body,line,172,y,207,27,18,n>=goal and ink or muted,nil,"left")
     y=y+23
    end
    y=y+7
   end
  elseif row.season or row.effect>0 then
   heading(body,y,"器灵效果",302)
   for i,line in ipairs(descs)do word(body,line,151,y+13+i*27,244,30,20) end
  end
  if candidate then
   local ret=Q.returns(c.st,v)
   if ret then
    D.button(panel,"spirit_salvage","分解",86,h-62,true,function()salvage({v.uid},function()details(v.uid)end)end,true)
    rect(veil,x,top+h+36,290,53,{68,42,27,255},{214,160,77,255},24)
    word(veil,"分解获得",x-88,top+h+36,92,36,20,white)
    for i,id in ipairs({120,121})do
     if ret[id] and ret[id]>0 then
      D.icon(veil,id,x-23+(i-1)*89,top+h+36,32)
      word(veil,tostring(ret[id]),x+19+(i-1)*89,top+h+36,53,36,22,gold)
     end
    end
   end
   D.button(panel,"spirit_equip","装配",ret and 216 or 151,h-62,false,function()
    commit({action="equip",uid=v.uid,previous=prev and prev.uid or 0},function()opt.notify("已装配"..name,"success")end)
   end,true)
  end
 end
 if compare then card(189.5,prev,false) end
 card(compare and 530.5 or 360,v,v~=prev)
 word(veil,"点击空白处关闭",360,1214,325,50,23,white,"#311807")
end

local function confirm(title,desc,action,back)
 local p=modal(title,345,back)
 local a=lines(desc,23)
 for i,s in ipairs(a)do word(p,s,303,66+i*36,528,34,22,i==1 and ink or brown)end
 D.button(p,"spirit_confirm","确认",303,272,false,action)
end
salvage=function(ids,back)
 if #ids==0 then c.opt.notify("请选择未锁定的背包器灵");return end
 local total=Q.materials(c.st,ids)
 local max=0
 for _,uid in ipairs(ids)do max=math.max(max,c.all[uid].quality)end
 confirm("分解器灵","共 "..#ids.." 件，最高"..V.palette[max].name.."，分解后无法恢复。\n"..totalsText(total),
 function()
  commit({action="salvage",ids=ids},function()
   c.opt.notify("获得 "..totalsText(total),"success")
  end)
 end,back)
end
upgrade=function(slot)
 local levels,n,cost,reason,need=Q.plan(c.st,slot)
 local funds=c.st.items["120"] or 0
 local name=require("hero_reward_view").describe(120).name
 local text="持有"..name.." "..funds
 if n==0 then info("器灵强化",reason.."\n"..text..(need and "，需要 "..need or ""));return end
 local preview={}
 for i,l in ipairs(levels) do
  local before=Q.level(c.st,i)
  if l>before then preview[#preview+1]=V.slots[slots[i]].suffix.."  "..before.." → "..l end
 end
 local h=348+math.ceil(#preview/2)*43
 local p=modal(slot and "器灵强化" or "快速强化",h)
 word(p,"共强化 "..n.." 次",303,91,470,44,26)
 for i,line in ipairs(preview)do
  word(p,line,#preview==1 and 303 or 182+242*((i-1)%2),152+43*((i-1)//2),228,41,22,active)
 end
 D.icon(p,120,101,h-160,46)
 word(p,text.."，消耗 "..cost,330,h-160,420,44,22,brown)
 D.button(p,"spirit_confirm","确认",303,h-77,false,function()
  commit({action="upgrade",slot=slot,cost=cost,steps=n},function()c.opt.notify("强化成功","success")end)
 end)
end
local function options(title,rows)
 local h=math.min(945,137+#rows*70)
 local p=modal(title,h)
 local list=scroller(p,c.opt,303,h/2+17,526,h-112,#rows*70+12)
 for i,r in ipairs(rows)do
  local y=i*70-31
  if i>1 then rect(list,263,y-35,487,1.3,{185,147,101,139}) end
  word(list,r[1],263,y,490,54,23,r[3] and active or ink)
  tap(list,"option_"..i,263,y,520,66,r[2])
 end
end
local function chooseFilter()
 local entries={{"全部",function()c.filter=nil;draw()end,not c.filter}}
 for i,k in ipairs(slots)do
  entries[#entries+1]={V.slots[k].suffix,function()c.filter=i;draw()end,c.filter==i}
 end
 options("选择部位",entries)
end
local function desc(e)
 return attrName(e).." "..value(e.up,attr.definition(e.type).viewType==1)
end
refine=function(v)
 local pending=c.st.powers and c.st.powers.pending
 if pending then
  local obj=c.all[pending.uid]
  local p=modal("选择词条",398)
  word(p,cfg.items[obj.id].nameCN,303,87,475,44,26,brown)
  word(p,"原词条   "..desc(obj.randomAttributes[pending.index]),303,149,512,44,23)
  word(p,"新词条   "..desc(pending.entry),303,207,512,44,23,active)
  for i,label in ipairs({"保留原词条","替换"})do
   D.button(p,"spirit_choice_"..i,label,194+(i-1)*218,308,i==1,function()
    commit({action="choose",uid=obj.uid,replace=i==2},function()refine(c.all[obj.uid])end)
   end)
  end
  return
 end
 local entries={}
 if not v then
  local function append(p,mark)
   local row=p and cfg.items[p.id]
   if row and Q.price(p) then
    entries[#entries+1]={mark.."  "..V.palette[p.quality].name.."  "..row.nameCN.."  "..p.level.."级",
     function()refine(p)end}
   end
  end
  for i=1,12 do append(c.worn[i],"已装配")end
  for _,p in ipairs(c.bag)do append(p,"背包")end
  if #entries==0 then info("洗炼","尚未获得可洗炼的器灵。");return end
  options("洗炼",entries)
  return
 end
 local row=cfg.items[v.id]
 local n=0
 for _,e in ipairs(v.randomAttributes)do if e.refreshable then n=n+1 end end
 for i,e in ipairs(v.randomAttributes)do
  entries[i]={desc(e)..(e.refreshable and "    已洗炼" or ""),function()
   if n>=row.limit and not e.refreshable then c.opt.notify("洗炼位置已达上限");return end
   local price=Q.price(v)
   local currency=require("hero_reward_view").describe(121).name
   confirm("确认洗炼",desc(e).."\n"..currency.."  持有 "..(c.st.items["121"] or 0).."，消耗 "..price
    .."\n生成新词条后可二选一，材料不返还。",function()
     commit({action="roll",uid=v.uid,index=i,cost=price},function()refine()end)
    end,function()refine(v)end)
  end,e.refreshable}
 end
 options("洗炼  "..n.."/"..row.limit,entries)
end

local function slotsMenu()
 local rows={}
 for i=1,12 do
  local p=c.worn[i]
  if p and cfg.items[p.id]then
   rows[#rows+1]={cfg.items[p.id].nameCN.."    强化 "..Q.level(c.st,i).." 级",function()upgrade(i)end}
  end
 end
 if #rows==0 then c.opt.notify("请先装配器灵");return end
 options("选择强化部位",rows)
end

local function bagPanel(bagp)
 local selected=c.selected
 local filter=c.filter
 local shown={}
 for _,v in ipairs(c.bag) do if not filter or v.type==filter then shown[#shown+1]=v end end
 if selected then
  D.button(bagp,"spirit_cancel","取消",100,52,true,function()c.selected=nil;draw()end,true)
  local ids={}
  for uid in pairs(selected)do ids[#ids+1]=uid end
  word(bagp,"已选 "..#ids,233,52,131,45,21)
  D.button(bagp,"spirit_quality","按品质",375,52,true,function()
   local choices={}
   for q=0,8 do
    local keys={}
    for _,v in ipairs(shown)do
     if v.quality==q and Q.returns(c.st,v) then keys[#keys+1]=v.uid end
    end
    if #keys>0 then
     choices[#choices+1]={V.palette[q].name.."    "..#keys.." 件",function()
      local on=false
      for _,uid in ipairs(keys)do if not selected[uid]then on=true end end
      for _,uid in ipairs(keys)do selected[uid]=on or nil end
      draw()
     end}
    end
   end
   if #choices>0 then options("选择品质",choices) else c.opt.notify("当前无可分解器灵")end
  end,true)
  D.button(bagp,"spirit_batch","分解",578,52,false,function()salvage(ids)end,true)
 else
  D.button(bagp,"spirit_batch","分解",115,52,true,function()c.selected={};draw()end,true)
  word(bagp,"器灵背包",287,52,142,42,22)
  word(bagp,#c.bag.."/"..Q.bagCapacity,401,52,111,42,23,brown)
  rect(bagp,586,52,163,48,{239,211,168,255},{155,101,61,255},8)
  word(bagp,filter and V.slots[slots[filter]].suffix or "全部",572,52,115,40,22)
  skin.ornament(bagp,640,53,18,12,function(line)line({0,1,18,1,9,11},0x734227)end)
  tap(bagp,"filter",586,52,163,50,chooseFilter)
 end
 if #shown==0 then word(bagp,"暂无器灵",364,241,510,55,25,muted);return end
 local grid,list=scroller(bagp,c.opt,364,251,636,328,math.max(328,math.ceil(#shown/5)*109+10))
 for i,v in ipairs(shown) do
  local x,y=68+125*((i-1)%5),55+109*((i-1)//5)
  local frame=gear(grid,x,y,v,99)
  if selected and selected[v.uid] then glyph(frame,45,82,15,30) end
  tap(grid,"bag_"..v.uid,x,y,99,99,function()
   c.offset=select(2,list:GetScroll())
   if not selected then details(v.uid);return end
   if not Q.returns(c.st,v)then c.opt.notify("该器灵已锁定或不可分解");return end
   selected[v.uid]=not selected[v.uid] or nil
   draw()
  end)
 end
 if c.offset and c.oldFilter==filter then list:SetScrollDirect(0,c.offset) end
 c.oldFilter=filter
end

draw=function()
 dismiss()
 if c.root then c.root:Destroy() end
 local st=save.read(GD.main)
 c.st=st
 c.worn,c.bag,c.all,c.owned=Q.index(st)
 local worn,opt=c.worn,c.opt
 c.counts=Q.effects(worn)
 c.count=0
 local root=put(opt.root,UI.Panel{id="spirit_main",zIndex=9800,backgroundImage="image/fengshen_ui/approved_background.png",
  backgroundFit="cover",onClick=function()end},360,640,720,1280)
 c.root=root
 rect(root,360,43,724,88,{52,33,26,200},{247,194,116,255},0)
 local title=put(root,UI.Panel{},360,46,720,1)
 skin.ribbon(title,720)
 word(title,"器灵",360,0,234,51,34,white,"#43172A")
 word(root,"说明",52,43,90,52,23,white,"#471F12")
 skin.ornament(root,360,422,690,670,function(line,box,c)
  for _,r in ipairs({212,218,284,290}) do
   nvgBeginPath(c);nvgCircle(c,345,335,r)
   nvgStrokeColor(c,nvgRGBA(102,63,32,110));nvgStrokeWidth(c,5);nvgStroke(c)
   nvgStrokeColor(c,nvgRGBA(255,237,168,235));nvgStrokeWidth(c,2.5);nvgStroke(c)
  end
  for i=0,35 do
   local a=math.rad(10*i)
   local x,y=math.cos(a),math.sin(a)
   line({345+221*x,335+221*y,345+229*x,335+229*y},nil,0xffe9ab,2)
  end
 end)
 local sp=GD.cfg.monsters.spine
 local hero=put(root,UI.Spine{src=sp.player,animation=sp.animPlayer.idle,loop=true,objectFit="contain",pma=false,pointerEvents="none"},332,464,232,244)
 local bounds=require("spine_bounds")[sp.player]
 function hero:Render(nvg)
  local inst=self.spineInstance_
  local l=self:GetAbsoluteLayout()
  if not inst or not inst:IsLoaded() or not l or l.w<=0 or l.h<=0 then return end
  local scale=math.min(l.w/bounds.w,l.h/bounds.h)
  inst:SetScale(scale,-scale)
  inst:SetPosition(l.x+(l.w-bounds.w*scale)*.5-bounds.x*scale,l.y+(l.h-bounds.h*scale)*.5+(bounds.h+bounds.y)*scale)
  nvgSpineRender(nvg,inst)
 end
 local pos={{625,343},{169,196},{95,343},{86,482},{148,590},{572,590},{634,482},{551,196},{360,161},{258,302},{360,270},{462,302}}

 tap(root,"help",52,43,92,69,function()
  info("器灵说明","同一部位只能装配一件器灵，替换后原件回到背包。\n评分按同一角色卸下该部位后，单件基础和词条带来的战力增量计算。套装与特殊效果另计。\n点击等级可强化部位，快速强化优先提升低级部位。锁定后无法分解。\n洗炼消耗材料重新抽取所选位置的词条。")
 end)
 local total=0
 for i,a in ipairs(pos)do
  local s=i>=10 and 83 or 106
  local v=worn[i]
  total=total+Q.level(st,i)
  if v and cfg.items[v.id] then
   gear(root,a[1],a[2],v,s)
   c.count=c.count+1
  else
   local tile=put(root,UI.Panel(art.frame(slots[i],0)),a[1],a[2],s,s)
   tile.spiritFrame=true
   word(tile,v and "神通" or V.slots[slots[i]].suffix,s/2,s/2,s-12,37,21,ink)
  end
  tap(root,"slot_"..i,a[1],a[2],s,s,function()
   if v and cfg.items[v.id]then details(v.uid)
   else c.filter=i;c.selected=nil;draw() end
  end)
 end
 badge(root,56,149,39,"图鉴")
 tap(root,"book",56,151,94,102,function()book(false)end)
 badge(root,56,687,6,"详细属性")
 tap(root,"stats",56,689,105,102,stats)
 strip(root,360,604,128,43)
 word(root,(total//12).." 级",360,604,110,37,23,white)
 tap(root,"levels",360,604,128,48,slotsMenu)
 local groups={}
 for id in pairs(c.counts) do groups[#groups+1]=id end
 table.sort(groups)
 if #groups>0 then
  strip(root,360,686,371,64)
  local list=scroller(root,opt,360,686,358,61,math.ceil(#groups/3)*61)
  for i,k in ipairs(groups)do
   local x=179+((i-1)%3-(math.min(3,#groups)-1)/2)*113
   local y=30+61*((i-1)//3)
   local t=sets[k]
   glyph(list,t.glyph,x-30,y,42)
   word(list,c.counts[k].."/"..t.tiers[#t.tiers][1],x+21,y,65,35,24,gold,"#412513")
   tap(list,"set_"..k,x,y,110,60,function()info(t.nameCN.."套装",suitText(k))end)
  end
 end
 local quick,face,center=require("hero_home").actionBadge()
 put(root,quick,653,693,68,70)
 face:SetStyle{backgroundColor={223,119,45,255}}
 center:SetStyle{backgroundColor={162,52,31,255}}
 word(center,"快速",27,15,48,26,20,white,"#682313")
 word(center,"强化",27,38,48,26,20,white,"#682313")
 local bagp=D.card(root,360,977,728,446,opt)

 tap(root,"quick",653,693,83,85,function()upgrade()end)
 bagPanel(bagp)
 rect(root,360,1236,724,92,{66,40,30,255},{244,188,100,255},0)
 require("hero_rift_skin").back(root,opt,"spirit_back",54,1234,M.close)
 tab(root,470,"洗炼",false)
 tab(root,624,"器灵",true)
 tap(root,"refine",470,1232,150,68,function()refine()end)
end

function M.open(opt,close)
 if c or not Q.open(GD.main.heroResources) then return end
 D.prepare()
 c={opt=opt,close=close}
 draw()
 if c.st.powers and c.st.powers.pending then refine() end
end
return M
