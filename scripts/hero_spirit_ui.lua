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
local S=require("hero_scroll_skin")
local progress=require("hero_progress_bar")
local slots=Q.slots
local white,gold,ink=D.white,{255,222,146,255},D.ink
local function image(p,path,x,y,w,h)
 return put(p,UI.Panel{backgroundImage=path,backgroundFit="contain",pointerEvents="none"},x,y,w,h)
end
local page=require("hero_fullscreen")
local glyph=page.glyph

local skill=require('hero_skill')
local attr=require('hero_attributes')
local entry=require('hero_config_pages')(require('hero_special_config').entries)

local sets=cfg.sets
local brown,active,muted="#365776","#166557","#53708B"
local function titled(p,x,y,w,h,title,id,close,opt,header)
 local card=S.titledCard(p,x,y,w,h,nil,title,id,close,header or 60)
 if opt.bindPressFeedback then opt.bindPressFeedback(card:FindById(id),nil,1.05) end
 return card
end
local function badge(p,x,y,w,h)
 return S.art(p,"qc_bg_02",x,y,w,h)
end

local function gear(p,x,y,v,s,book,dim)
 local slot=slots[v.type]
 local frame=put(p,UI.Panel(art.frame(slot,v.quality)),x,y,s,s)
 local path=art.icon(slot,cfg.items[v.id].art)
 local suit=sets[cfg.items[v.id].suit]
 image(frame,path,s/2,s*(book and .5 or .45),s*(book and .78 or .72),s*(book and .78 or .72))
 if v.locked then glyph(frame,35,s-12,12,26) end
 if suit then
  rect(frame,12,s-12,26,26,"#EDF8FF","#365776",21)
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
 local width=math.min(186,w-112)
 S.art(p,"df_ys_16",w/2,y,width,36)
 word(p,title,w/2,y,math.min(width-18,168),34,22,"#FFFFFF","#264E76")
end
local function scroller(p,opt,x,y,w,h,content,id)
 local a=put(p,UI.ScrollView{id=id,scrollY=true,showScrollbar=false},x,y,w,h)
 opt.setupScroll(a)
 local b=UI.Panel{width=w*1.5,height=content*1.5,flexShrink=0,pointerEvents="box-none"}
 a:AddChild(b);return b,a
end
local function action(p,x,y,w,label,primary)
 S.actionFace(p,x,y,w,46,not primary)
 S.actionLabel(p,label,x,y-1,w-6,40,21,not primary)
end

function M.active() return c~=nil end
local function dismiss()
 if c and c.overlay then c.overlay:Destroy();c.overlay=nil;c.dialog=nil;c.bookDetail=nil end
end
function M.close()
 if not c then return end
 dismiss()
 local old=c;c=nil
 old.root:Destroy()
 old.close()
end
local function tap(p,id,x,y,w,h,fn)
 local owner,root=c,c.root
 return put(p,UI.Panel{id="spirit_"..id,onClick=function()
  if c==owner and c.root==root then fn() end
 end},x,y,w,h)
end
local function group(parent)
 return put(parent,UI.Panel{pointerEvents="box-none"},360,640,720,1280)
end
local function fitDialog()
 c.overlay:SetStyle{width=c.width,height=c.height}
 c.dialog:SetStyle{left=(c.width-1080)/2,top=(c.safeHeight-1920)/2,scale=math.min(1,c.safeHeight/1920)}
end
local function screen(back)
 dismiss()
 -- 始终最后挂遮罩。局部 zIndex 会触发同级不稳定排序，关窗后底板可能盖住按钮。
 local layer=put(c.root,UI.Panel{id="spirit_mask",backgroundColor={15,8,10,178},
   onClick=function()
    if not c then return end
    if c.bookDetail then c.bookDetail() else (back or dismiss)() end
   end},360,640,720,1280)
 c.overlay=layer
 c.dialog=group(layer)
 fitDialog()
 return c.dialog
end
local function modal(title,h,back)
 return titled(screen(back),360,640,606,h,title,"spirit_close",back or dismiss,c.opt)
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
 if req.action=="fuse" then c.fusion=nil;c.filter=nil;c.offset=nil end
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
-- 奖池中的器灵尚无 UID。只计算固定属性，不抽词缀、不生成可穿戴实例。
function M.preview(opt,parent,st,id,level,w,h)
 local row=assert(cfg.items[id])
 local spec=assert(require("hero_special").power(id))
 local worn=Q.index(st)
 local counts=Q.effects(worn)
 local veil
 local function close() if veil then veil:Destroy();veil=nil end end
 veil=put(parent,UI.Panel{id="rift_spirit_preview",backgroundColor={8,9,17,180},onClick=close},w/2,h/2,w,h)
 local panel=S.card(veil,w/2,h/2,484,952,nil,"jb_bg_01")
 skin.titlePlate(panel,"器灵详情",242,0,266,36)
 S.closeButton(panel,"rift_spirit_close",close,opt.bindPressFeedback)
 gear(panel,242,108,{id=id,type=row.slot,quality=row.quality,level=level},108)
 word(panel,V.palette[row.quality].name.."  "..row.nameCN,242,193,418,42,30,brown)
 badge(panel,242,244,404,42)
 word(panel,"物品等级  "..level,242,244,360,38,25)
 local rows={}
 local function add(label,n,color) rows[#rows+1]={label,n,color} end
 for _,a in ipairs(spec.base) do
  local def=attr.definition(a[1])
  local amount=require("hero_special").base(a[2],level,Q.level(st,row.slot))
  add(def.nameCN.."   "..value(amount,true),26,ink)
 end
 add("秘境灵韵  +"..row.power,24,brown)
 add("随机属性",26,brown)
 for j=1,#spec.groups do add("随机词缀  "..j.."    ·    获得时揭晓",22,muted) end
 local suit=sets[row.suit]
 if suit then
  local n=counts[row.suit] or 0
  add("套装效果",26,brown)
  add(suit.nameCN.."  ("..n.."/"..suit.tiers[#suit.tiers][1]..")",25,active)
  local members={}
  for _,r in pairs(cfg.items) do
   if r.suit==row.suit and r.quality==row.quality then members[r.slot]=r end
  end
  for i=1,12 do
   if members[i] then
    local equipped=worn[i] and cfg.items[worn[i].id]
    local on=equipped and equipped.suit==row.suit
    add(members[i].nameCN..(on and "  ·  已装配" or ""),22,on and active or muted)
   end
  end
  for _,tier in ipairs(suit.tiers) do
   local text=tier[1].."件  "..cfg.passives[tier[2]].definitionCN
   for _,line in ipairs(lines(text,17)) do add(line,22,n>=tier[1] and active or muted) end
  end
 elseif row.effect>0 then
  for _,line in ipairs(lines(cfg.passives[row.effect].definitionCN,17)) do add(line,22,ink) end
 end
 local body=scroller(panel,opt,242,579,426,602,#rows*37+12)
 for i,r in ipairs(rows) do
  if r[1]=="套装效果" or r[1]=="随机属性" then heading(body,37*i-14,r[1],426)
  else word(body,r[1],213,37*i-14,410,35,r[2],r[3]) end
 end
 word(panel,"点击空白处关闭",242,914,400,37,23,muted)
end

local function totalsText(sums)
 local a={}
 for _,id in ipairs({120,121})do
  if sums[id] then a[#a+1]=require("hero_reward_view").describe(id).name.." ×"..sums[id] end
 end
 return table.concat(a,"    ")
end
-- 与 hero_dialog.word 共用字体和坐标换算，卡片高度按最终行数计算。
local function wrapText(text,width,size)
 if text=="" then return {} end
 local face=require("urhox-libs/UI/Core/Theme").FontFace("sans","normal")
 local wrap=require("hero_skill_text").layout
 local rows={}
 for paragraph in (text.."\n"):gmatch("(.-)\n") do
  for _,line in ipairs(wrap(paragraph,width*1.5,size,true,face)) do
   local parts={}
   for _,span in ipairs(line) do parts[#parts+1]=span.text end
   rows[#rows+1]=table.concat(parts)
  end
 end
 return rows
end
local function info(title,text)
 local width,size=516,22
 local rows=wrapText(text,width,size)
 local h=math.min(910,155+#rows*35)
 local panel=modal(title,h)
 local body=scroller(panel,c.opt,303,h/2+15,528,h-108,math.max(h-108,#rows*35+14))
 for i,line in ipairs(rows) do word(body,line,264,i*35-10,width,34,size,ink,nil,"left") end
end
local suitText=Q.suitText
-- 未获得的器灵在图鉴与归墟奖励中共用同一张只读卡，不依赖器灵主界面会话。
function M.bookPreview(opt,parent,id,w,screenH,onClose)
 local special=require("hero_special")
 local row,source=cfg.items[id],special.power(id)
 local v={id=id,type=row.slot,quality=row.quality}
 local veil
 local function close()
  if not veil then return end
  veil:Destroy()
  veil=nil
  if onClose then onClose() end
 end
 veil=put(parent,UI.Panel{id="spirit_book_detail",backgroundColor={15,8,10,165},
  onClick=close},w/2,screenH/2,w,screenH)
 local layer=put(veil,UI.Panel{pointerEvents="box-none"},w/2,screenH/2,720,1280)
 local rules=cfg.rules[1]
 local lv,strength=row.season and rules.seasonBookLevel or rules.bookLevel,rules.bookStrength
 local suit=sets[row.suit]
 local effect=suit and suitText(row.suit) or row.effect>0 and cfg.passives[row.effect].definitionCN or ""
 local effectWidth,effectSize=350,21
 local description=wrapText(effect,effectWidth,effectSize)
 local n=#source.base+(row.season and 1 or 0)
 local content=113+36*n+42*#source.groups+(#description>0 and 46+#description*31 or 0)
 local h=math.min(1010,193+content)
 local panel=S.card(layer,360,630,388,h,"spirit_book_card","jb_bg_01")
 gear(panel,194,17,v,118,true)
 word(panel,V.palette[v.quality].name.."  "..row.nameCN,194,101,348,42,27,suit and active or brown)
 heading(panel,142,"附加属性",388)
 local body=scroller(panel,opt,194,157+(h-180)/2,366,h-180,math.max(h-180,content))
 badge(body,183,34,322,42)
 word(body,"物品等级  "..lv,111,34,162,38,22,brown)
 word(body,"强化  +"..strength,263,34,135,38,21,brown)
 local y=82
 local function attribute(name,num)
  word(body,name,111,y,168,33,22,ink,nil,"left")
  word(body,num,264,y,146,33,22,brown,nil,"right")
  y=y+36
 end
 for _,base in ipairs(source.base)do
  local a=attr.definition(base[1])
  attribute(a.nameCN,value(special.base(base[2],lv,strength),true))
 end
 if row.season then attribute("秘境灵韵","+"..row.power) end
 heading(body,y+3,"属性",366)
 y=y+45
 for i=1,#source.groups do
  word(body,"随机词条",183,y,260,33,21,muted)
  if i<#source.groups then rect(body,183,y+20,284,1,"#A4C4DC") end
  y=y+42
 end
 if #description>0 then
  heading(body,y,suit and "套装效果" or "器灵效果",366)
  for i,line in ipairs(description)do word(body,line,183,y+10+i*31,effectWidth,33,effectSize,brown,nil,"left") end
 end
 local via=row.quality==11 and "贪婪深渊（暂未开放）" or row.season and "蚀梦秘境获取" or "普通秘境获取"
 word(layer,via,360,665+h/2,450,40,22,gold,"#311807")
 word(layer,"点击空白处关闭",360,1225,410,48,24,white,"#311807")
 return close
end
local function bookItem(v)
 local owner=c
 owner.bookDetail=M.bookPreview(owner.opt,owner.dialog,v.id,720,1280,function() owner.bookDetail=nil end)
end
book=function(suits)
 local veil=screen()
 local opt,owned=c.opt,c.owned
 local win=put(veil,UI.Panel{},360,650,649,1023)
 local panel=titled(win,324.5,481.5,649,963,"器灵图鉴","bookClose",dismiss,opt)
 local groups,groupIds={},{}
 local have,total=0,0
 for id,row in pairs(cfg.items) do
  local k=row.suit
  if (k>0)==suits and row.hidden~=1 then
   total=total+1
   if owned[id] then have=have+1 end
   local key=suits and k or row.quality
   if not groups[key] then groups[key]={};groupIds[#groupIds+1]=key end
   local g=groups[key]
   g[#g+1]={id=id,type=row.slot,quality=row.quality}
  end
 end
 table.sort(groupIds,function(a,b)
  if suits then return a<b end
  -- 图鉴首组为仙品，其余按品质降序。
  if a==7 or b==7 then return a==7 and b~=7 end
  return a>b
 end)
 local step,titleH=104,52
 local len=12
 for _,k in ipairs(groupIds) do
  local g=groups[k]
  table.sort(g,function(a,b)
   if a.quality~=b.quality then return a.quality>b.quality end
   if a.type~=b.type then return a.type<b.type end
   return a.id<b.id
  end)
  len=len+titleH+math.ceil(#g/5)*step
 end

 S.art(panel,"js_bg_02",324.5,490,589,854)
 local body,scroll=scroller(panel,opt,324.5,490,587,854,len,"spirit_book_list")
 local rows={}
 local y=6
 for _,k in ipairs(groupIds)do
  local g=groups[k]
  local name=suits and sets[k].nameCN.."套装" or V.palette[k].name.."器灵"
  heading(body,y+titleH/2,name,587)
  if suits then local mark=rect(body,181,y+titleH/2,32,32,"#EDF8FF","#365776",25);glyph(mark,sets[k].glyph,16,16,28) end
  y=y+titleH
  for i=1,#g,5 do
   rows[#rows+1]={y=y,items=g,first=i}
   y=y+step
  end
 end
 -- 分组标题和内容高度固定，图标只保留视口上下各一行缓冲。
 local last
 local function showRows(_,_,offset)
  local top=offset/1.5
  if last and math.abs(top-last)<50 then return end
  last=top
  for _,row in ipairs(rows)do
   if row.y+step>=top-step and row.y<=top+854+step then
    if not row.node then
     local p=put(body,UI.Panel{pointerEvents="box-none"},293.5,row.y+step/2,587,step)
     row.node=p
     for j=row.first,math.min(row.first+4,#row.items)do
      local x,v=293.5+step*(j-row.first-2),row.items[j]
      local frame=gear(p,x,step/2,v,96,true,not owned[v.id])
      tap(p,"book_"..v.id,x,step/2,100,100,function()bookItem(v)end)
      if owned[v.id] then glyph(frame,45,82,13,28) end
     end
    end
   elseif row.node then row.node:Destroy();row.node=nil end
  end
 end
 scroll.props.onScroll=showRows
 showRows(nil,nil,0)
 word(win,"已拥有  "..have.."/"..total,165,985,252,40,22,white,"#311807")
 D.button(win,"suits","套装",397,985,not suits,function()book(true)end,true)
 D.button(win,"spirits","器灵",534,985,suits,function()book(false)end,true)
end
stats=function()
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
 local pairsList={}
 for i,r in ipairs(rows) do pairsList[i]={attrName(r),value(r.n,r.ratio)} end
 require("hero_detail_ui").attributes(c.opt,{{title="已装配器灵  "..c.count.." 件",rows=pairsList}},function(h)
  return titled(screen(),360,640,606,h,"器灵总属性","statsClose",dismiss,c.opt)
 end,{titleBackground=badge,titleColor=brown,divider="#A4C4DC"})
end

details=function(selected)
 local v=c.all[selected]
 if not v then return end
 local opt=c.opt
 local prev=c.worn[v.type]
 if prev and not cfg.items[prev.id] then
  c.opt.notify("请先在神通中卸下该部位的器灵");return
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
   descs=lines((row.season and ("秘境灵韵 +"..row.power.."\n") or "")..
       (row.effect>0 and cfg.passives[row.effect].definitionCN or ""),10)
   endY=y+43+27*#descs
  end
  local h=math.min(candidate and 960 or 1025,endY+(candidate and 106 or 22))
  local panel=S.card(veil,x,top+h/2,302,h,nil,"jb_bg_01")
  gear(panel,151,15,v,111)
  word(panel,candidate and "待装配" or "已装配",54,49,68,31,19,candidate and brown or active)
  glyph(panel,35,254,36,27)
  word(panel,v.locked and "已锁定" or "未锁定",254,61,68,24,16,brown)
  tap(panel,"lock_"..v.uid,254,45,68,66,function()
   commit({action="lock",uid=v.uid},function()details(selected)end)
  end)
  local name=row.nameCN
  word(panel,V.palette[v.quality].name.."  "..name,151,96,264,42,27,suit and active or brown)
  S.art(panel,"df_ys_16",151,142,290,46)
  local points=candidate and score or equipped
  word(panel,"评分",compare and 67 or 88,141,71,34,22,white)
  word(panel,tostring(points),compare and 143 or 186,141,compare and 91 or 123,38,29,gold)
  if compare and not candidate then word(panel,"当前",231,142,65,34,18,"#FFFFFF","#234975") end
  if candidate and compare then
   word(panel,(delta>=0 and "+" or "")..delta,230,142,74,34,20,delta>=0 and "#B5FFD2" or "#FFD1BE","#234975")
  end
  badge(panel,151,193,254,37)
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
   progress(panel,151,y+17,242,5,pct)
   for j=1,3 do rect(panel,30+60.5*j,y+17,2,5,"#C2E1EF") end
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
   local medallion=rect(body,58,y,32,32,"#EDF8FF","#365776",25)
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
   rect(body,151,y-6,245,1.5,"#A4C4DC")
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
    badge(veil,x,top+h+36,290,53)
    word(veil,"分解获得",x-88,top+h+36,92,36,20,brown)
    for i,id in ipairs({120,121})do
     if ret[id] and ret[id]>0 then
      D.icon(veil,id,x-23+(i-1)*89,top+h+36,32)
      word(veil,tostring(ret[id]),x+19+(i-1)*89,top+h+36,53,36,22,active)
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

local function confirm(title,desc,action,back,payment)
 local p=modal(title,345,back)
 local a=lines(desc,23)
 for i,s in ipairs(a)do word(p,s,303,66+i*36,528,34,22,i==1 and ink or brown)end
 if payment then require("hero_detail_ui").cost(p,payment.id,payment.need,payment.have,303,205,460,39,22) end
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
 local function submit()
  local power,gear=require("hero_power"),require("hero_gear_battle")
  local before=power.calculate(gear.panel())
  commit({action="upgrade",slot=slot,cost=cost,steps=n},function()
   local after=power.calculate(gear.panel())
   if after>before then
    local game=require("gameui")
    game.CombatPowerBanner.SetPower(game.powerBanner,after,before,c.root.props.zIndex+1)
   end
  end)
 end
 if not slot then
  if n==0 then c.opt.notify(reason) else submit() end
  return
 end
 local funds=c.st.items["120"] or 0
 if n==0 then
  if not need then info("器灵强化",reason);return end
  local p=modal("器灵强化",258)
  word(p,reason,303,102,510,45,23,ink)
  require("hero_detail_ui").cost(p,120,need,funds,303,177,460,46)
  return
 end
 local preview={}
 for i,l in ipairs(levels) do
  local before=Q.level(c.st,i)
  if l>before then preview[#preview+1]=V.slots[slots[i]].suffix.."  "..before.." -> "..l end
 end
 local h=348+math.ceil(#preview/2)*43
 local p=modal("器灵强化",h)
 word(p,"共强化 "..n.." 次",303,91,470,44,26)
 for i,line in ipairs(preview)do
  word(p,line,#preview==1 and 303 or 182+242*((i-1)%2),152+43*((i-1)//2),228,41,22,active)
 end
 require("hero_detail_ui").cost(p,120,cost,funds,303,h-160,410,46)
 D.button(p,"spirit_confirm","确认",303,h-77,false,submit)
end
local function options(title,rows)
 local h=math.min(945,137+#rows*70)
 local p=modal(title,h)
 local list=scroller(p,c.opt,303,h/2+17,526,h-112,#rows*70+12)
 for i,r in ipairs(rows)do
  local y=i*70-31
  if i>1 then rect(list,263,y-35,487,1.3,"#A4C4DC") end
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
   confirm("确认洗炼",desc(e).."\n生成新词条后可二选一，材料不返还。",function()
     commit({action="roll",uid=v.uid,index=i,cost=price},function()refine()end)
    end,function()refine(v)end,{id=121,need=price,have=c.st.items["121"] or 0})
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

local function cancelFusion()
 c.fusion=nil
 draw()
end
local function fusionPanel(p,shown)
 local ids,all=c.fusion,c.all
 local max=Q.fusionCount
 local function fill()
  local byLevel,chosen={},{}
  for _,uid in ipairs(ids)do chosen[uid]=true end
  local level=ids[1] and all[ids[1]].level
  for _,v in ipairs(shown)do
   if not chosen[v.uid] and (not level or v.level==level) then
    local group=byLevel[v.level] or {}
    byLevel[v.level]=group
    group[#group+1]=v
   end
  end
  if not level then
   for lv,group in pairs(byLevel)do
    if #group>=max and (not level or lv<level) then level=lv end
   end
  end
  local candidates=byLevel[level] or {}
  if #candidates+#ids<max then c.opt.notify("当前筛选下可合成的同级器灵不足五件");return end
  local perfect=require("hero_special").perfectCount
  table.sort(candidates,function(a,b)
   local x,y=perfect(a),perfect(b)
   if x~=y then return x<y end
   return a.uid<b.uid
  end)
  for i=1,max-#ids do ids[#ids+1]=candidates[i].uid end
  draw()
 end
 local ready=#ids==max
 local id,slot,level
 if ready then id,slot,level=Q.fusionTarget(c.st,all,ids) end
 local target=id and cfg.items[id].nameCN or slot and V.slots[slots[slot]].suffix or "随机部位"
 local card=put(p,UI.Panel{id="spirit_fusion",onClick=function()end},360,484,688,410)
 S.art(card,"df_ys_16",344,31,254,51)
 word(card,"器灵合成",344,31,176,46,31,"#FFFFFF","#204E85")
 S.art(card,"phb_btn_01",451,31,32,32)
 tap(card,"fusion_help",451,36,65,58,function()
  info("器灵合成说明","蚀梦开启后，五件同级器灵合为一件，等级不变。\n仅限"..V.palette[9].name.."散件和"..V.palette[10].name.."套装件。已装配、锁定或洗炼过的器灵不可放入。\n五件同款必得该款，五件同部位必得该部位。其他组合随机，词条重新生成。\n一键放入只从当前筛选中选择，优先较低等级和满词条较少的器灵。点击已放入的器灵可取回。")
 end)
 local cx=344
 if id then
  gear(card,cx,114,{id=id,type=slot,quality=cfg.items[id].quality},86,true)
 else
  local box=S.art(card,"js_bg_02",cx,114,86,86)
  word(box,slot and target or "？",43,43,76,50,slot and 22 or 36,brown)
 end
 local step=116
 local edge="#729EC0"
 rect(card,cx,168,2,20,edge)
 rect(card,cx,178,step*(max-1),2,edge)
 for i=1,max do
  local x=cx+(i-3)*step
  rect(card,x,187,2,18,edge)
  local v=all[ids[i]]
  if v then
   gear(card,x,239,v,84)
   tap(card,"take_"..i,x,239,90,90,function()table.remove(ids,i);draw()end)
  else
   S.art(card,"js_bg_02",x,239,84,84)
   D.symbol(card,"slotPlus",x,239,38)
   tap(card,"put_"..i,x,239,90,90,function()c.opt.notify("点击下方背包中的同级器灵放入")end)
  end
 end
 local desc=ready and ("消耗五件，获得 "..level.."级"..target) or ("请选择五件同级器灵  "..#ids.."/"..max)
 word(card,desc,cx,308,590,39,23,brown)
 action(card,220,359,178,"一键放入",false)
 tap(card,"fill",220,359,178,54,fill)
 if ready then
  action(card,468,359,178,"确认合成",true)
  tap(card,"fuse",468,359,178,54,function()
   confirm("确认合成","消耗已放入的五件器灵，无法恢复。\n获得 "..level.."级"..target.."，重新生成词条。",function()
    commit({action="fuse",ids=ids},function(result)
     c.opt.notify("合成成功","success")
     details(result.uid)
    end)
   end,dismiss)
  end)
 else
  S.actionFace(card,468,359,178,46,false,true)
  S.actionLabel(card,"确认合成",468,358,170,40,21,false,true)
 end
end
local function bagPanel(bagp,lower)
 local selected=c.selected
 local filter=c.filter
 local shown={}
 local fusion=c.fusion
 for _,v in ipairs(c.bag)do
  if (not filter or v.type==filter) and (not fusion or Q.canFuse(c.st,v)) then shown[#shown+1]=v end
 end
 if fusion then fusionPanel(lower,shown) end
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
  action(bagp,578,52,120,"分解",false)
  tap(bagp,"batch",578,52,122,50,function()salvage(ids)end)
 else
  if fusion then
   action(bagp,105,52,108,"取消",false)
   tap(bagp,"fusion_cancel",105,52,112,54,cancelFusion)
  else
   action(bagp,99,52,102,"分解",false)
   tap(bagp,"batch",99,52,104,54,function()c.selected={};draw()end)
   action(bagp,216,52,102,"合成",true)
   tap(bagp,"fusion_open",216,52,104,54,function()
    local open,hint=Q.fusionOpen(c.st)
    if not open then c.opt.notify(hint);return end
    c.fusion={};c.offset=nil;draw()
   end)
  end
  word(bagp,"器灵背包",341,52,108,42,22)
  word(bagp,#c.bag.."/"..Q.bagCapacity,449,52,101,42,21,muted)
  S.actionFace(bagp,591,52,140,46,true)
  S.actionLabel(bagp,filter and V.slots[slots[filter]].suffix or "全部",577,51,93,40,21,true)
  skin.ornament(bagp,629,53,15,10,function(line)line({0,1,15,1,7,9},0x315A83)end)
  tap(bagp,"filter",591,52,140,50,chooseFilter)
 end
 rect(bagp,360,94,614,1,"#8BB4CD")
 if #shown==0 then
  local empty=group(bagp)
  word(empty,fusion and "暂无可合成器灵，前往秘境获取" or "暂无器灵，可前往秘境获取",302,265,310,48,23,muted)
  word(empty,"立即前往",511,265,110,48,23,active)
  rect(empty,511,280,94,2,active)
  tap(empty,"go_rift",511,265,116,62,function()
   local rift=require("hero_rift")
   if not rift.unlocked(c.st) then c.opt.notify((rift.lockHint(c.st)));return end
   local game=require("gameui")
   game.OpenHeroDestination("rift")
   if require("hero_rift_ui").active() then M.close() end
  end)
  return function(delta) empty:SetStyle{top=delta/2} end
 end
 local content=math.ceil(#shown/5)*115
 local grid,list=scroller(bagp,c.opt,360,275,636,345,math.max(345,content),"spirit_bag_list")
 for i,v in ipairs(shown) do
  local x,y=68+125*((i-1)%5),58+115*((i-1)//5)
  local frame=gear(grid,x,y,v,96)
  local index
  if fusion then
   for j,uid in ipairs(fusion)do if uid==v.uid then index=j end end
   if index then glyph(frame,45,82,15,30)
   elseif fusion[1] and v.level~=c.all[fusion[1]].level then frame:SetStyle{opacity=.48} end
  end
  if selected and selected[v.uid] then
   D.selection(frame,48,48,96)
   glyph(frame,45,82,15,30)
  end
  tap(grid,"bag_"..v.uid,x,y,99,99,function()
   c.offset=select(2,list:GetScroll())
   if fusion then
    if index then table.remove(fusion,index)
    elseif #fusion>=Q.fusionCount then c.opt.notify("请先取回一件器灵");return
    elseif fusion[1] and v.level~=c.all[fusion[1]].level then c.opt.notify("请放入相同等级的器灵");return
    else fusion[#fusion+1]=v.uid end
    draw();return
   end
   if not selected then details(v.uid);return end
   if not Q.returns(c.st,v)then c.opt.notify("该器灵已锁定或不可分解");return end
   selected[v.uid]=not selected[v.uid] or nil
   draw()
  end)
 end
 local offset=c.oldFilter==filter and c.offset or 0
 c.oldFilter=filter
 return function(delta)
  local height=345*1.5+delta
  list:SetStyle{height=height}
  grid:SetStyle{height=math.max(height,content*1.5)}
  local top=offset or select(2,list:GetScroll())
  list:SetScrollDirect(0,math.max(0,math.min(top,content*1.5-height)))
  offset=nil
 end
end

-- 上半页沿用 720×1280 坐标。高度差只分配给背包，底栏避开安全区。
local function layout(root,body,footer,plate,bagp,fitBag,fusionFrame)
 local watch=require("gameui_layout").watchViewport(function(w,h,area)
  local safe=h-area.bottomInset
  if c.width==w and c.height==h and c.safeHeight==safe and root.fitted then return end
  c.width,c.height,c.safeHeight=w,h,safe
  local left=(w-1080)/2
  local delta=safe-1920
  root:SetStyle{width=w,height=h}
  body:SetStyle{left=left,height=safe}
  footer:SetStyle{left=left,top=delta}
  plate:SetStyle{height=470*1.5+delta}
  if fusionFrame then fusionFrame:SetStyle{height=901*1.5+delta} end
  bagp:SetStyle{height=478*1.5+delta}
  fitBag(delta)
  root.fitted=true
  if c.overlay then fitDialog() end
 end,true)
 watch(true)
 local elapsed=0
 function root:Update(dt)
  if not c or c.root~=self then return end
  elapsed=elapsed+dt
  watch(elapsed>=.5)
  if elapsed>=.5 then elapsed=0 end
 end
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
 c.root=put(opt.root,UI.Panel{id="spirit_main",zIndex=9800,backgroundColor="#DFF0ED",
  onClick=function()end},360,640,720,1280)
 local root,footer=group(c.root),group(c.root)
 -- 金吒的脚底在 y=450，原图阵台中心在 y=526。只移动背景，底色延续下沿。
 image(root,"image/ui_bg/bg_wings.jpg",360,308,720,768)
 page.title(root,"spirit")
 local bookX,helpX=204,301
 local function tool(x,name,index)
  rect(root,x,42,50,50,"#E1F6FF","#5989B8",39)
  glyph(root,index,x,42,44)
  word(root,name,x,78,82,30,21,"#FFFFFF","#234766")
 end
 tool(helpX,"说明",39)
 tool(bookX,"图鉴",38)
 local sp=GD.cfg.monsters.spine
 local hero=put(root,UI.Spine{src=sp.player,animation=sp.animPlayer.idle,loop=true,objectFit="contain",pma=false,pointerEvents="none"},346,334,248,272)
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
 local left,right=197,523
 local pos={{right,149},{left,149},{78,222},{78,337},{78,452},{642,452},
  {642,337},{642,222},{360,138},{left,540},{360,563},{right,540}}

 tap(root,"help",helpX,51,92,88,function()
  info("器灵说明","同一部位只能装配一件器灵，替换后原件回到背包。\n评分按同一角色卸下该部位后，单件基础和词条带来的战力增量计算。套装与特殊效果另计。\n点击等级可强化部位，快速强化优先提升低级部位。锁定后无法分解。\n洗炼消耗材料重新抽取所选位置的词条。")
 end)
 local total=0
 for i,a in ipairs(pos)do
  local s=i>=10 and 81 or 86
  local v=worn[i]
  total=total+Q.level(st,i)
  if v and cfg.items[v.id] then
   gear(root,a[1],a[2],v,s)
   c.count=c.count+1
  else
   local tile=put(root,UI.Panel(art.frame(slots[i],0)),a[1],a[2],s,s)
   word(tile,v and "神通" or V.slots[slots[i]].suffix,s/2,s/2,s-12,37,21,ink)
  end
  tap(root,"slot_"..i,a[1],a[2],s,s,function()
   if v and cfg.items[v.id]then details(v.uid)
   else c.filter=i;c.selected=nil;draw() end
  end)
 end
 tap(root,"book",bookX,51,94,88,function()book(false)end)
 action(root,102,639,125,"详细属性",false)
 tap(root,"stats",102,639,125,54,stats)
 S.art(root,"sy_ys_01",360,493,160,41)
 word(root,(total//12).." 级",360,493,110,37,24,"#FFFFFF","#264E76")
 tap(root,"levels",360,493,128,48,slotsMenu)
 local groups={}
 for id in pairs(c.counts) do groups[#groups+1]=id end
 table.sort(groups)
 if #groups>0 then
  badge(root,360,642,353,55)
  local list=scroller(root,opt,360,642,350,54,math.ceil(#groups/3)*54)
  for i,k in ipairs(groups)do
   local x=175+((i-1)%3-(math.min(3,#groups)-1)/2)*113
   local y=27+54*((i-1)//3)
   local t=sets[k]
   glyph(list,t.glyph,x-25,y,36)
   page.text(list,c.counts[k].."/"..t.tiers[#t.tiers][1],x+22,y,65,35,21,brown)
   tap(list,"set_"..k,x,y,110,54,function()info(t.nameCN.."套装",suitText(k))end)
  end
 end
 action(root,618,639,125,"快速强化",true)
 tap(root,"quick",618,639,125,54,function()upgrade()end)
 -- 合成与选材共享一个弹窗，遮罩只放在整窗后面，背包保留原滚动区域。
 local fusionFrame
 if c.fusion then
  root:AddChild(UI.Panel{position="absolute",left=0,top=0,width="100%",height="100%",
   backgroundColor={15,8,10,160},onClick=function()end})
  fusionFrame=S.art(root,"hz_bg_01",360,729.5,688,901)
  fusionFrame.atlasSliceScale=1.5*60/S.headerHeight
 end
 local plate=S.art(root,"js_bg_02",360,932,672,470)
 local bagp=put(root,UI.Panel{id="spirit_bag",pointerEvents="box-none"},360,930,720,478)
 local fitBag=bagPanel(bagp,root)
 layout(c.root,root,footer,plate,bagp,fitBag,fusionFrame)
 if c.fusion then
  page.back(footer,opt,"spirit_back",cancelFusion)
  return
 end
 page.back(footer,opt,"spirit_back",M.close)
 local refineX=page.tabX(1,2)
 page.bottomTab(footer,refineX,1234,"洗炼",false)
 page.bottomTab(footer,page.tabX(2,2),1234,"器灵",true)
 tap(footer,"refine",refineX,1234,154,78,function()refine()end)
end

function M.open(opt,close)
 if c or not Q.open(GD.main.heroResources) then return end
 c={opt=opt,close=close}
 draw()
 if c.st.powers and c.st.powers.pending then refine() end
end
return M
