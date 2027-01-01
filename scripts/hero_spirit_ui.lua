-- 洞府器灵。设计坐标由 hero_dialog 统一换算。持久状态只从资源账本读取。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local Q=require("hero_spirit")
local upArrow=require("ui_up_arrow")
local Forge=require("hero_forge")
local function day() return require("hero_gear_battle").day() end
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
 if v.mutation then word(frame,"星辉",24,13,46,25,17,"#FFF2A0","#54274A") end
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
 if e.type==145 then return require("hero_spirit_mastery").name(e.arg) end
 local a=attr.definition(e.type)
 local sk=skill.byId[e.arg]
 return sk and sk.name.."·"..a.nameCN:gsub("技能","") or a.nameCN
end
local function percent(e)
 if e.type==145 then return require("hero_spirit_mastery").percent(e.arg) end
 return e.type~=129 and attr.definition(e.type).viewType==1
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
local function unmount()
 if not c then return end
 dismiss()
 local old=c;c=nil
 old.root:Destroy()
 return old.close
end
function M.close()
 local close=unmount()
 if close then close() end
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
local function fitDialog(dialog,width,safeHeight)
 dialog:SetStyle{left=(width-1080)/2,top=(safeHeight-1920)/2,scale=math.min(1,safeHeight/1920)}
end
local function fitOverlay()
 c.overlay:SetStyle{width=c.width,height=c.height}
 fitDialog(c.dialog,c.width,c.safeHeight)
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
 fitOverlay()
 return c.dialog
end
local function modal(title,h,back)
 return titled(screen(back),360,640,606,h,title,"spirit_close",back or dismiss,c.opt)
end
local function commit(req,after)
 local ctx=c
 if not ctx or ctx.busy then return end
 ctx.busy=true
 req.day=day()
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
 if row.season then add("秘境灵韵  +"..row.power,24,brown) end
 add("随机属性",26,brown)
 for j=1,#spec.groups do
  local locked=j>#spec.groups-Forge.sealed(id)
  add("随机词缀  "..j.."    ·    "..(locked and "铸造 +"..((j-4)*3).." 解锁" or "获得时揭晓"),22,muted)
 end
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
 for _,id in ipairs({120,121,1903})do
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
local function info(title,text,back)
 local width,size=516,22
 local rows=wrapText(text,width,size)
 local h=math.min(910,155+#rows*35)
 local panel=modal(title,h,back)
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
  local locked=i>#source.groups-Forge.sealed(id)
  word(body,locked and "随机词条  ·  铸造 +"..((i-4)*3).." 解锁" or "随机词条",183,y,260,33,21,muted)
  if i<#source.groups then rect(body,183,y+20,284,1,"#A4C4DC") end
  y=y+42
 end
 if #description>0 then
  heading(body,y,suit and "套装效果" or "器灵效果",366)
  for i,line in ipairs(description)do word(body,line,183,y+10+i*31,effectWidth,33,effectSize,brown,nil,"left") end
 end
 local target=row.quality==11 and "greed" or row.season and "season" or "normal"
 local via=target=="greed" and "归墟深渊·贪婪深渊获取残片" or target=="season" and "器灵秘境·蚀梦模式获取" or "器灵秘境·普通模式获取"
 D.link(layer,"spirit_book_go",via,360,665+h/2,450,52,22,function()
  if not veil then return end
  close()
  require("hero_item_access_ui").go(target)
 end,gold,"#311807")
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
  for i=1,Forge.available(v) do
   local e=Forge.entry(v,i)
   if e.up~=0 then add(e.type,e.arg,e.up,percent(e))end
   if e.scale~=0 then add(e.type,e.arg,e.scale,true)end
  end
  end
 end
 local extra={}
 for _,v in pairs(c.worn) do Forge.addForge(extra,v) end
 Forge.addTraining(extra,c.st.powers,c.worn)
 for _,e in ipairs(extra) do
  if (e.up or 0)~=0 then add(e.type,e.arg or 0,e.up,percent(e)) end
  if (e.scale or 0)~=0 then add(e.type,e.arg or 0,e.scale,true) end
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

local function detailCards(ctx,veil,v,readOnly)
 local opt,selected=ctx.opt,v.uid
 local prev=ctx.worn[v.type]
 local compare=not readOnly and prev and prev~=v
 local score=Q.score(ctx.st,v)
 local equipped=compare and Q.score(ctx.st,prev) or score
 local delta=score-equipped

 local function card(x,v,candidate)
  local actions=candidate and not readOnly
  ---@type {suit: integer, effect: integer, season?: integer, power?: integer}
  local row=cfg.items[v.id]
  local suit=sets[row.suit]
  local top=132
  local visible=Forge.available(v)
  local y=306+visible*41+8
  local parts,suitLines,effectLines={},{},{}
  local endY=y-12
  if suit then
   local found={}
   for _,r in pairs(cfg.items)do if r.suit==row.suit then found[r.slot]=true end end
   for i=1,12 do if found[i] then parts[#parts+1]=i end end
   endY=y+71+#parts*25+18
   for i,tier in ipairs(suit.tiers)do
    suitLines[i]=lines(cfg.passives[tier[2]].definitionCN,11)
    endY=endY+23*#suitLines[i]+7
   end
  elseif row.season or row.effect>0 then
   effectLines=lines((row.season and ("秘境灵韵 +"..(row.power+Forge.energy(v)).."\n") or "")..
       (row.effect>0 and cfg.passives[row.effect].definitionCN or ""),10)
   endY=y+43+27*#effectLines
  end
  local h=math.min(actions and 960 or 1025,endY+(actions and 106 or 22))
  local panel=S.card(veil,x,top+h/2,302,h,"spirit_detail_"..v.uid,"jb_bg_01")
  gear(panel,151,15,v,111)
  word(panel,candidate and "待装配" or "已装配",54,49,68,31,19,candidate and brown or active)
  glyph(panel,35,254,36,27)
  word(panel,v.locked and "已锁定" or "未锁定",254,61,68,24,16,brown)
  if not readOnly then
   tap(panel,"lock_"..v.uid,254,45,68,66,function()
    commit({action="lock",uid=v.uid},function()details(selected)end)
   end)
  end
  local name=Q.displayName(v)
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
  heading(panel,272,(v.forge and "铸造 +"..v.forge.level or "属性")..(v.mutation and " · 第四条自带2星" or ""),302)
  for i=1,visible do
   local e=Forge.entry(v,i)
   local range=entry(e.entryId).effect[2]
   local pct=range[2]>range[1] and (v.randomAttributes[i].up-range[1])/(range[2]-range[1]) or 1
   assert(pct>=0 and pct<=1)
   local y=306+(i-1)*41
   pair(y,attrName(e),value(e.up,percent(e)))
   progress(panel,151,y+17,242,5,pct)
   for j=1,3 do rect(panel,30+60.5*j,y+17,2,5,"#C2E1EF") end
  end

  local bottom=h-(actions and 99 or 25)
  local body=panel
  if endY>bottom then
   local height=bottom-y+18
   local list=scroller(panel,opt,151,y-18+height/2,302,height,endY-y+36)
   body=list;y=18
  end
  if suit then
   local n=ctx.counts[row.suit] or 0
   heading(body,y,"套装效果",302)
   y=y+37
   local medallion=rect(body,58,y,32,32,"#EDF8FF","#365776",25)
   glyph(medallion,suit.glyph,15,15,28)
   word(body,suit.nameCN.."套装  ("..n.."/"..suit.tiers[#suit.tiers][1]..")",166,y,204,36,22,active)
   y=y+34
   for _,i in ipairs(parts)do
    local item=ctx.worn[i]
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
   for i,desc in ipairs(suitLines)do
    local goal=suit.tiers[i][1]
    word(body,goal.."件",46,y,44,28,18,n>=goal and active or muted)
    for _,line in ipairs(desc)do
     word(body,line,172,y,207,27,18,n>=goal and ink or muted,nil,"left")
     y=y+23
    end
    y=y+7
   end
  elseif #effectLines>0 then
   heading(body,y,"器灵效果",302)
   for i,line in ipairs(effectLines)do word(body,line,151,y+13+i*27,244,30,20) end
  end
  if actions then
   local ret=Q.returns(ctx.st,v)
   if ret then
    D.button(panel,"spirit_salvage","分解",86,h-62,true,function()salvage({v.uid},function()details(v.uid)end)end,true)
    badge(veil,x,top+h+36,290,53)
    word(veil,"分解获得",x-88,top+h+36,92,36,20,brown)
    for i,id in ipairs(ret[1903] and {1903,121} or {120,121})do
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

details=function(selected)
 local v=c.all[selected]
 if not v then return end
 local prev=c.worn[v.type]
 if prev and not cfg.items[prev.id] then
  c.opt.notify("请先在神通中卸下该部位的器灵");return
 end
 detailCards(c,screen(),v,false)
end

-- 领奖浮层由奖励队列管理，不占用洞府器灵页的上下文。
function M.rewardDetail(opt,overlay,st,worn,piece)
 local dialog=group(overlay)
 overlay:SetStyle{backgroundColor={15,8,10,178}}
 local watch=require("gameui_layout").watchViewport(function(w,h,area)
  fitDialog(dialog,w,h-area.bottomInset)
 end,true)
 watch(true)
 function overlay:Update() watch() end
 detailCards({opt=opt,st=st,worn=worn,counts=Q.effects(worn)},dialog,piece,true)
end

local function confirm(title,desc,action,back,payment)
 local p=modal(title,345,back)
 local a=lines(desc,23)
 for i,s in ipairs(a)do word(p,s,303,66+i*36,528,34,22,i==1 and ink or brown)end
 if payment then
  require("hero_detail_ui").cost(p,payment.id,payment.need,payment.have,303,205,460,39,22)
  require("hero_item_access_ui").bindShopReturn(p,function()
   c.st=save.read(GD.main)
   payment.have=c.st.items[tostring(payment.id)] or 0
   confirm(title,desc,action,back,payment)
  end)
 end
 D.button(p,"spirit_confirm","确认",303,272,false,action)
end
salvage=function(ids,back)
 if #ids==0 then c.opt.notify("请选择未锁定的背包器灵");return end
 if #ids>1 then
  for _,uid in ipairs(ids) do
   if c.all[uid].quality==11 then c.opt.notify("永恒器灵请逐件分解");return end
  end
 end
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
 if n==0 and need then return require("hero_item_access_ui").show(120,need) end
 if not slot then
  if n==0 then c.opt.notify(reason) else submit() end
  return
 end
 local funds=c.st.items["120"] or 0
 if n==0 then info("器灵强化",reason);return end
 local preview={}
 for i,l in ipairs(levels) do
  local before=Q.level(c.st,i)
  if l>before then preview[#preview+1]=V.slots[slots[i]].suffix.."  "..before.." -> "..l end
 end
 local h=348+math.ceil(#preview/2)*43
 local p=modal("器灵强化",h)
 require("hero_item_access_ui").bindShopReturn(p,function()
  c.st=save.read(GD.main)
  upgrade(slot)
 end)
 word(p,"共强化 "..n.." 次",303,91,470,44,26)
 for i,line in ipairs(preview)do
  word(p,line,#preview==1 and 303 or 182+242*((i-1)%2),152+43*((i-1)//2),228,41,22,active)
 end
 require("hero_detail_ui").cost(p,120,cost,funds,303,h-160,410,46)
 D.button(p,"spirit_confirm","确认",303,h-77,false,submit)
end
local function options(title,rows,back)
 local h=math.min(945,137+#rows*70)
 local p=modal(title,h,back)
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
 return attrName(e).." "..value(e.up,percent(e))
end
refine=function(v)
 local pending=c.st.powers and c.st.powers.pending
 if pending then
  local obj=c.all[pending.uid]
  local p=modal("选择词条",398)
  word(p,Q.displayName(obj),303,87,475,44,26,brown)
  word(p,"原词条   "..desc(Forge.entry(obj,pending.index)),303,149,512,44,23)
  word(p,"新词条   "..desc(Forge.effective(obj,pending.index,pending.entry)),303,207,512,44,23,active)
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
    entries[#entries+1]={mark.."  "..V.palette[p.quality].name.."  "..Q.displayName(p).."  "..p.level.."级",
     function()refine(p)end}
   end
  end
  for i=1,12 do append(c.worn[i],"已装配")end
  for _,p in ipairs(c.bag)do append(p,"背包")end
  local back=c.source=="refine" and M.close or nil
  if #entries==0 then
   local panel=modal("洗炼",212,back)
   local owner=c.overlay
   D.emptyLink(panel,"spirit_refine_rift","暂无可洗炼器灵，可前往器灵秘境获取，",303,121,552,function()
    if not c or c.overlay~=owner then return end
    local opt,close,direct=c.opt,c.close,c.source=="refine"
    require("hero_item_access_ui").visitBagSource("rift",unmount,function()
     M.open(opt,close,"refine",direct)
    end)
   end)
   return
  end
  options("洗炼",entries,back)
  return
 end
 local row=cfg.items[v.id]
 local n=0
 for _,e in ipairs(v.randomAttributes)do if e.refreshable then n=n+1 end end
 for i=1,Forge.available(v) do
  local e=Forge.entry(v,i)
  entries[i]={desc(e)..(e.refreshable and "    已洗炼" or ""),function()
   if n>=row.limit and not e.refreshable then c.opt.notify("洗炼位置已达上限");return end
   local price=Q.price(v)
   if (c.st.items["121"] or 0)<price then return require("hero_item_access_ui").show(121,price) end
   confirm("确认洗炼",desc(e).."\n生成新词条后可二选一，材料不返还。",function()
     commit({action="roll",uid=v.uid,index=i,cost=price},function()refine()end)
    end,function()refine(v)end,{id=121,need=price,have=c.st.items["121"] or 0})
  end,e.refreshable}
 end
 options("洗炼  "..n.."/"..row.limit,entries)
end

local function forgePage(v,stone)
 local F=Forge.cfg
 if not v then
  local rows={}
  local function append(item,mark)
   if not item or not F.items[item.id] then return end
   local row=cfg.items[item.id]
   rows[#rows+1]={mark.." · "..(row.season and "蚀梦" or "普通").."  "..Q.displayName(item).."  "..item.level.."级"..
    (item.forge and "  +"..item.forge.level or ""),function()forgePage(item)end,item.forge~=nil}
  end
  for i=1,12 do append(c.worn[i],"装配") end
  for _,item in ipairs(c.bag) do append(item,"背包") end
  if #rows==0 then
   require("hero_item_access_ui").guide("器灵秘境普通模式第"..Forge.rule.floor.."层起掉落太古器灵","normal")
   return
  end
  options("选择铸造器灵",rows,c.source=="forge" and M.close or nil)
  return
 end
 local row,f=F.items[v.id],v.forge
 local p=modal("器灵铸造",912)
 local level=f and f.level or 0
 local sealed=row.sealed>0
 local function back()forgePage(v,stone)end
 require("hero_item_access_ui").bindShopReturn(p,function()
  c.st=save.read(GD.main)
  back()
 end)
 local function done(result)
  forgePage(c.all[v.uid])
  local msg=result.index and ("第 "..result.index.." 条属性已强化") or result.refund and ("返还百炼铁 ×"..result.refund) or "铸造成功"
  c.opt.notify(msg,"success")
 end
 local function held(id)return c.st.items[tostring(id)] or 0 end
 local function spend(id,n,y)
  require("hero_detail_ui").cost(p,id,n,held(id),303,y,486,40,23)
 end
 gear(p,106,139,v,102)
 word(p,Q.displayName(v).."  ·  "..(sealed and "蚀梦" or "普通"),321,114,280,44,26,ink)
 word(p,f and ("铸造 +"..level.."   上限 +"..Forge.maxLevel(v)) or "尚未铸造",314,161,279,40,24,active)
 D.button(p,"forge_pick","换一件",503,139,true,function()forgePage()end,true)
 for i=1,5 do
  local x=89+(i-1)*107
  local on=level>=i*3
  local unlocked=f and i<=f.count
  local mod=F.slots[row.slots[i]].mods[1]
  rect(p,x,255,99,87,on and "#C3ECD9" or "#DFEDF5",on and "#529877" or "#A1BCD0",10)
  word(p,"+"..i*3,x,236,93,33,22,on and active or brown)
  word(p,on and attr.definition(mod[1]).nameCN or unlocked and "待激活" or "未开启",x,273,94,30,19,on and active or muted)
 end
 local mods={}
 Forge.addForge(mods,v)
 local body=scroller(p,c.opt,303,412,520,184,math.max(184,(#mods+Forge.available(v))*35+18),"forge_stats")
 local y=21
 local function line(s,color)
  word(body,s,260,y,498,33,22,color);y=y+35
 end
 for _,a in ipairs(mods) do line("铸造  "..desc(a),active) end
 for i=1,Forge.available(v) do
  local n=(f and f.stars[tostring(i)] or 0)+Forge.innate(v,i)
  line(desc(Forge.entry(v,i))..(n>0 and "   "..n.."星" or ""),n>0 and active or ink)
 end
 rect(p,303,514,526,1,"#A4C4DC")
 word(p,sealed and "+3、+6 开启新词条，+9、+12、+15 随机升星" or "初铸和每激活一格，随机强化一条原属性",303,540,545,35,21,brown)
 stone=stone or (f and f.stone) or row.stones[1][1]
 local need
 for i,m in ipairs(row.stones) do
  local id=m[1]
  local x=303+(i-(#row.stones+1)/2)*172
  local chosen=id==stone
  if chosen then need=m[2] end
  rect(p,x,613,160,98,chosen and "#CCF1DD" or "#DFEDF5",chosen and "#529877" or "#A1BCD0",10)
  D.icon(p,id,x-47,594,44)
  word(p,require("hero_resources").item(id).nameCN,x+22,594,100,33,21,ink)
  local range=F.stones[id]
  word(p,v.goldFive and id==240 and "固定 5 格" or range.low.." 至 "..range.high.." 格",x,636,140,31,20,chosen and active or muted)
  tap(p,"stone_"..id,x,613,159,98,function()forgePage(v,id)end)
  require("hero_item_access_ui").hit(p,id,x-47,594,47,48,m[2])
 end
 spend(stone,need,697)
 local cost=Forge.nextCost(v)
 if cost then spend(242,cost,750)
 else word(p,f and "已达到当前格数上限" or "铸造后可用百炼铁升级",303,750,495,42,22,muted) end
 local refund=f and Forge.refund(v) or 0
 local warning="返还百炼铁 ×"..refund.."，铸石不返。\n"..(sealed and "第5、6条和铸造效果会清除。" or "铸造效果和升星会清除。")
 D.button(p,"forge_cast",f and "重铸" or "铸造",128,836,false,function()
  if f and stone<f.stone then c.opt.notify("不能使用更低品质铸石");return end
  if held(stone)<need then return require("hero_item_access_ui").show(stone,need) end
  local function cast()commit({action="forge",uid=v.uid,level=level,stone=stone},done)end
  if f then confirm("确认重铸",warning,cast,back,{id=stone,need=need,have=held(stone)}) else cast() end
 end,true)
 D.button(p,"forge_upgrade","升级",303,836,not cost,function()
  if not cost then c.opt.notify(f and "当前格数已达上限" or "请先铸造");return end
  if held(242)<cost then return require("hero_item_access_ui").show(242,cost) end
  commit({action="forgeUp",uid=v.uid,level=level,cost=cost},done)
 end,true)
 D.button(p,"forge_reset","重置",478,836,true,function()
  if not f then c.opt.notify("尚未铸造");return end
  confirm("确认重置",warning,function()commit({action="resetForge",uid=v.uid,level=level},done)end,back)
 end,true)
end

local function trainPage(quick)
 local bag=c.st.powers or {}
 local steps=bag.training or 0
 local total=steps//12
 local part=steps%12+1
 if quick==nil then quick=bag.quickTrain==1 end
 local target,cost=Forge.masteryPlan(bag,quick)
 local p=modal("器灵专精",936,c.source=="train" and M.close or nil)
 local function again()trainPage(quick)end
 word(p,"专精 "..total.." 级    ·    本轮 "..(steps%12).." / 12",303,101,524,46,28,active)
 for i,row in ipairs(Forge.cfg.parts) do
  local x,y=102+(i-1)%4*134,173+(i-1)//4*64
  rect(p,x,y,124,53,i==part and "#CCF1DD" or "#DFEDF5",i==part and "#529877" or "#A1BCD0",8)
  word(p,V.slots[slots[i]].suffix.." "..Forge.partLevel(steps,i),x,y,117,42,21,i==part and active or ink)
 end
 local nextRow=Forge.cfg.parts[part]
 word(p,"下一级  "..V.slots[slots[part]].suffix.." · "..attr.definition(nextRow.stat).nameCN..value(nextRow.scale,true),303,362,532,41,23,brown)
 word(p,"熟练度  "..(bag.proficiency or 0).." / "..cost,303,406,522,40,24,(bag.proficiency or 0)>=cost and active or "#983D28")
 local function masterySource()
  require("hero_item_access_ui").show(374,cost,{amount=bag.proficiency or 0,name="器灵熟练度",
   description="洗炼消耗幽冥精华，铸造消耗铸石或百炼铁可获得。"})
 end
 require("hero_item_access_ui").hit(p,374,303,406,495,43,cost,masterySource)
 D.button(p,"train_quick",quick and "已选快速" or "快速",131,467,not quick,function()trainPage(not quick)end,true)
 D.button(p,"train_up","提升"..(target-steps).."次",304,467,false,function()
  if (bag.proficiency or 0)<cost then return masterySource() end
  commit({action="train",target=target,cost=cost,quick=quick},again)
 end)
 D.button(p,"train_help","说明",478,467,true,function()
  require("hero_help_ui").show(c.opt,606,function(h)return modal("专精说明",h,again)end,{
   {"专精升级","每轮依次提升十二个部位，总专精升一级。","达到等级后，点击对应技能激活或升级。"},
   {"熟练度来源","洗炼每消耗 1 份器灵精华获得 10 点。","清波、紫晶、赤金每颗分别获得 5、100、2000 点熟练度。",
    "每实际损耗 1 个百炼铁获得 1 点。","免费操作与可返还材料不计入。"}
  })
 end,true)
 heading(p,544,"专精技能",606)
 local titles={"器灵基础属性","物理、元素伤害","物理、元素抗性","命中与闪避","最终伤害与减伤"}
 for i=1,5 do
  local cur,nextRow=Forge.buff(bag,i),Forge.buff(bag,i,1)
  local row=cur or nextRow
  local y=604+(i-1)*67
  local can=nextRow and total>=nextRow.limit
  if i>1 then rect(p,303,y-34,510,1,"#A4C4DC") end
  local function amount(b)return b and value(i==1 and b.mastery or b.mods[1][2],true) or "0%" end
  word(p,row.nameCN.." "..(cur and cur.level or 0).."级",142,y,185,45,22,ink)
  word(p,titles[i],315,y-15,194,29,19,brown)
  word(p,amount(cur)..(nextRow and " → "..amount(nextRow) or ""),315,y+14,194,28,19,active)
  if can then
   D.button(p,"train_skill_"..i,cur and "升级" or "激活",491,y,false,function()
    commit({action="expertise",group=i,level=nextRow.level},again)
   end,true)
  else word(p,nextRow and "专精"..nextRow.limit.."级" or "已满级",491,y,139,42,21,muted) end
 end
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
  if #candidates+#ids<max then
   local n=#candidates+#ids
   if not level then for _,group in pairs(byLevel)do n=math.max(n,#group) end end
   return require("hero_item_access_ui").show(ids[1] and all[ids[1]].id or 400001,max,{
    name=level and (level.."级器灵") or "同级器灵",amount=n,
    description="同级器灵不足。请调整筛选或前往器灵秘境的蚀梦模式。",
    routes={{name="器灵秘境·蚀梦",action="挑战掉落",page="season"}}})
  end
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
  require("hero_help_ui").show(c.opt,606,function(h)return modal("器灵合成说明",h)end,{
   {"放入器灵","蚀梦开启后，五件同级器灵合为一件，等级不变。",
    "仅限"..V.palette[9].name.."散件和"..V.palette[10].name.."套装件。已装配、锁定或洗炼过的器灵不可放入。",
    "一键放入只从当前筛选中选择，优先较低等级和满词条较少的器灵。点击已放入的器灵可取回。"},
   {"合成结果","五件同款必得该款，五件同部位必得该部位。","其他组合随机，词条重新生成。"}
  })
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
local function sortBag(shown)
 -- 筛选和勾选会重绘整页。只在同一份已发布的资源段内复用评分。
 if c.scoreSource~=GD.main.heroResources then
  c.scoreSource=GD.main.heroResources
  c.bagScores={}
 end
 local scores,emptyPower=c.bagScores,{}
 for _,v in ipairs(shown)do
  scores[v.uid]=scores[v.uid] or Q.score(c.st,v,emptyPower)
  local worn=c.worn[v.type]
  if worn and cfg.items[worn.id] then
   scores[worn.uid]=scores[worn.uid] or Q.score(c.st,worn,emptyPower)
  end
 end
 table.sort(shown,function(a,b)
  local x,y=scores[a.uid],scores[b.uid]
  if x~=y then return x>y end
  return a.uid>b.uid
 end)
 return scores
end

local function bagPanel(bagp,lower)
 local selected=c.selected
 local filter=c.filter
 local shown={}
 local fusion=c.fusion
 for _,v in ipairs(c.bag)do
  if (not filter or v.type==filter) and (not fusion or Q.canFuse(c.st,v)) then shown[#shown+1]=v end
 end
 local scores=sortBag(shown)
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
    if not open then
     local _,_,target=require("hero_rift").seasonOpen(c.st,day())
     require("hero_item_access_ui").guide(hint,target)
     return
    end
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
  word(empty,fusion and "暂无可合成器灵" or "暂无器灵",241,265,230,48,23,muted)
  D.link(empty,"spirit_go_rift","前往器灵秘境",452,265,190,62,23,function()
   require("hero_item_access_ui").go(fusion and "season" or "rift")
  end,active)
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
   if not index and fusion[1] and v.level~=c.all[fusion[1]].level then frame:SetStyle{opacity=.48} end
  end
  local checked=selected and selected[v.uid]
  local worn=c.worn[v.type]
  if checked then D.selection(frame,48,48,96) end
  if index or checked then
   glyph(frame,45,82,15,30)
  elseif not worn or (scores[worn.uid] and scores[v.uid]>scores[worn.uid]) then
   put(frame,upArrow.Create(42,{id="spirit_up_"..v.uid}),82,17,28,28)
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
  if c.overlay then fitOverlay() end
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
 c.root=put(opt.root,UI.Panel{id="spirit_main",zIndex=9800,coversScreen=true,backgroundColor="#DFF0ED",
  onClick=function()end},360,640,720,1280) --[[@as Panel]]
 local root,footer=group(c.root),group(c.root)
 -- 快速强化、部位列表和洗炼选项没有确认窗时，只更新下一次操作读取的库存。
 require("hero_item_access_ui").bindShopReturn(c.root,function()
  c.st=save.read(GD.main)
  if not c.overlay then draw() end
 end)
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
  require("hero_help_ui").show(c.opt,606,function(h)return modal("器灵说明",h)end,{
   {"装配与评分","同一部位只能装配一件器灵，替换后原件回到背包。",
    "评分按同一角色卸下该部位后，单件基础和词条带来的战力增量计算。套装与特殊效果另计。"},
   {"强化与洗炼","点击等级可强化部位，快速强化优先提升低级部位。","锁定后无法分解。",
    "洗炼消耗材料重新抽取所选位置的词条。"}
  })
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
 for i,label in ipairs({"器灵","洗炼","铸造","专精"}) do
  local x=177+(i-1)*150
  local hint,reason
  if i>=3 then hint,reason=Forge.hint(st,day(),i==4) end
  -- 器灵页只用灰色表示未解锁，不为锁图标预留位置。
  S.tab(footer,x,1234,label,i==1,hint~=nil and hint~=false,144,60)
  if i>1 then
   tap(footer,({"","refine","forge","train"})[i],x,1234,148,78,function()
    if hint then
     require("hero_item_access_ui").guide(hint,reason=="floor" and "normal" or reason=="task" and "battle" or nil)
     return
    end
    if i==2 then refine() elseif i==3 then forgePage() else trainPage() end
   end)
  end
  if i==4 and not hint and st.powers then
   for groupId=1,5 do
    local nextRow=Forge.buff(st.powers,groupId,1)
    if nextRow and nextRow.limit<=(st.powers.training or 0)//12 then
     require("hero_auto_fx").diamond(footer,x+60,1209,"spirit_skill_ready");break
    end
   end
  end
 end
end

function M.open(opt,close,section,direct)
 if c or not Q.open(GD.main.heroResources) then return end
 c={opt=opt,close=close,source=direct and section,selected=section=="salvage" and {} or nil}
 draw()
 if section=="refine" or (c.st.powers and c.st.powers.pending) then refine()
 elseif section=="forge" and not Forge.hint(c.st,day(),false) then forgePage()
 elseif section=="train" and not Forge.hint(c.st,day(),true) then trainPage() end
end
return M
