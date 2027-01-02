local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local G=require("hero_pet_growth")
local cfg=G.cfg
local M={}
local D=require("hero_dialog")
local skin=require("hero_realm_skin")
local Skin=require("hero_scroll_skin")
local F=require("hero_fullscreen")
local R=require("hero_pet_roster")
local put,plate,txt,glyph=D.put,F.plate,F.text,F.glyph
local jade,ink,brown,white="#235A50","#402E23","#815739","#FFF8DD"
local skillColors={"#F7E7C5","#E1EBEF","#E1EBDA","#FBE1D2"}
-- 五个星位依次换色，保留上一档尚未晋升的星位。单行一次绘制，不占用点击区域。
local colors={0x44CAFF,0x54DA94,0xBE91F3,0xFFBB41,0xF36B50,0xF687C3,0x4BE9DB,0xFFE980,
    0x668CFF,0xB2E763,0x8A61D9,0xFF933B,0xDE4152,0xE453AD,0x15BFBC,0xFFD32B}
function M.stars(p,x,y,star,size,id,palette)
    -- 灵宝需要保留未点亮的星位；灵宠和坐骑仍只画已获得的星。
    local count=palette and palette[0] and 5 or math.min(star,5)
    local tones=palette or colors
    if count==0 then return end
    local step=size+2
    return skin.ornament(p,x,y,step*count,size+2,function(path,_,vg)
        nvgLineJoin(vg,NVG_ROUND)
        for i=1,count do
            local tier=(star-i)//5+1
            nvgSave(vg)
            nvgTranslate(vg,(i-.5)*step,1+size*.5)
            nvgScale(vg,size/20,size/20)
            path({0,-10,3.6,-3.6,10,0,3.6,3.6,0,10,-3.6,3.6,-10,0,-3.6,-3.6},
                tones[tier] or tones[#tones],0x463545,1.65)
            path({0,-7.7,0,0,-7,0,-2.7,-2.7},0xFFF8D7)
            nvgRestore(vg)
        end
    end,id)
end
local function area(p,id,x,y,w,h,fn)
 return put(p,UI.Panel{id=id,onClick=fn},x,y,w,h)
end
local function im(p,src,x,y,w,h)
 return put(p,UI.Panel{backgroundImage=src,backgroundFit="contain",pointerEvents="none"},x,y,w,h)
end
function M.seatMark(p,v,left,top,compact)
    if not v.slot then return end
    local w,h=compact and 39 or 52,compact and 36 or 48
    local src=v.slot==1 and "image/fengshen_ui/pet_deployed.png" or "image/fengshen_ui/pet_assist.png"
    -- 原图左上各有 4 像素透明留白，按显示比例靠齐卡框。
    local inset=compact and 2 or 3
    return im(p,src,left+w/2-inset,top+h/2-inset,w,h)
end
local function jewel(p,x,y)
 put(p,UI.Panel{backgroundColor="#C48B45",rotate=45,pointerEvents="none"},x,y,7,7)
end
local function divider(p,name,y)
 for _,a in ipairs({-1,1}) do D.rect(p,310+a*178,y,158,1.1,"#C19B6C");jewel(p,310+a*90,y) end
 txt(p,name,310,y,165,38,25,ink)
end
local function stage(p,v,c)
 local s=v.s
 local window=put(p,UI.Panel{overflow="hidden",borderRadius=16,pointerEvents="none"},310,220,578,390)
 im(window,"image/ui_bg/bg_pets.jpg",289,152,578,617)
 im(p,s.art,310,301-s.h/2,s.w,s.h)
 Skin.art(p,"df_ys_16",310,342,186,43)
 glyph(p,s.icon,248,342,31)
 txt(p,s.name,324,341,136,42,25,white):SetStyle{textStroke={width=2,color="#24496B"}}
 local span=math.min(5,v.star)*25
 txt(p,v.level.." 级",310-span/2,386,98,36,23,ink)
 M.stars(p,361,386,v.star,23,"detail_stars")
 for _,d in ipairs({-1,1})do jewel(p,310+d*(span/2+60),386) end
 if c.tab==1 then
 local idx={}
 for k=4,1,-1 do if s.skills[k]~=0 then idx[#idx+1]=k end end
 for i,k in ipairs(idx) do
  local y=232+(i-(#idx+1)/2)*83
  Skin.art(p,"qc_bg_02",529,y,110,77)
  local skill,level=G.skill(v,k)
  glyph(p,skill.icon,505,y-12,43)
  put(p,UI.Panel{backgroundImage="atlas:hero_pets:cw_ys_03",backgroundFit="fill",pointerEvents="none"},549,y-24,47,23)
  txt(p,({"被动","普攻","主动","光环"})[k],549,y-24,48,24,21,white)
  txt(p,level.."级",549,y-2,50,24,21,ink)
  D.word(p,skill.name,529,y+22,104,26,23,ink)
  area(p,"detail_skill_"..k,529,y,110,78,function() c:info(k) end)
 end
 end
 for i,k in ipairs({39,24,12})do
  local y=92+(i-1)*114
  im(p,"atlas:hero_pets:cw_ys_04",77,y,50,50)
  glyph(p,k,77,y,40)
  txt(p,({"说明","放逐","重置"})[i],77,y+40,78,28,19,white):SetStyle{textStroke={width=3,color="#315575"}}
  area(p,"detail_action_"..i,77,y+12,80,88,function() c:action(i) end)
 end
 if c.tab~=1 then return end
 Skin.art(p,"qc_bg_02",310,468,572,105)
 D.rect(p,310,468,539,1,"#B4CDDD")
 for i,h in ipairs({"继承比例","角色加成"})do
  local y=442+(i-1)*52
  txt(p,h,94,y,118,39,21,brown)
  for j,k in ipairs({1,3,2})do
   local x=190+(j-1)*140
   local num=i==1 and s.inherit[k] or v.bonus[k]
   txt(p,({"攻击","生命","防御"})[j],x,y,52,38,20,ink)
   txt(p,("+%g%%"):format(num/100),x+66,y,89,38,21,jade)
  end
 end
end

local function balance(id)
    return tonumber(GD.main.heroResources.items[tostring(id)]) or 0
end
local function price(p,id,n,x,y)
    require("hero_detail_ui").cost(p,id,n,balance(id),x,y,295,32,21)
end
local function button(p,id,label,x,y,w,fn,disabled,gold)
    local secondary=label:match("^卸%s*下")~=nil
    Skin.actionFace(p,x,y,w,60,secondary,disabled)
    Skin.actionLabel(p,label,x,y-1,w-10,54,26,secondary,disabled)
    area(p,id,x,y,w,64,fn)
end
local colors={{"#D9EEE4","#598A72"},{"#E1E8F4","#6585A0"},{"#F0E2F1","#9C749C"},{"#F8E6C0","#B37A30"}}
local function formationLevel(p,x,y,level,color,stroke)
    local label=D.label(tostring(level),21,color,stroke)
    label:SetStyle{textAlign="right"}
    put(p,label,x+12,y+18,28,22)
end
local function tile(p,v,i,x,y,w,h,ids,onChoose,compact)
    local id=(ids or v.ids)[i]
    if not G.visible(v,i) or not id then
        plate(p,x,y,w,h,"#D1E5F2","#87ABC6")
        if not compact then txt(p,"?",x,y,w,h,math.min(36,h*.6),"#789DB9") end
        return
    end
    local row=cfg.traits[id]
    local a=require("hero_companions").traits[id].attrs[1]
    local attr=require("hero_attributes").definition(a[1]).note
    local value=((a[3]~=0 and a[3] or a[2])*v.ranks[i])/100
    plate(p,x,y,w,h,table.unpack(colors[row.quality]))
    if compact then
        local cut=utf8.offset(row.name,3) or #row.name+1
        txt(p,row.name:sub(1,cut-1),x,y-17,w-4,21,21,ink)
        txt(p,row.name:sub(cut),x,y,w-4,21,21,ink)
        formationLevel(p,x,y,v.ranks[i],jade)
    else
        txt(p,row.name,x,y-h*.25,w-3,26,math.min(19,(w-6)/4),ink)
    end
    if not compact and h>=74 then
        D.word(p,attr,x,y+1,w-4,23,21,brown)
        txt(p,("%+g%%"):format(value),x,y+22,w-4,26,18,jade)
    elseif not compact then
        txt(p,v.ranks[i].."级",x,y+h*.21,w-4,25,21,jade)
    end
    area(p,(onChoose and "detail_choice_" or "detail_talent_")..i,x,y,w,h,onChoose or function()
        require("gameui").ShowTips(("%s  %d级  %s%+g%%"):format(row.name,v.ranks[i],attr,value))
    end)
end
M.parts={tile=tile,button=button,price=price,balance=balance,area=area,im=im,divider=divider}
local Session={}
Session.__index=Session
function Session:notice(str) self.ctx.opt.notify(str) end
function Session:close()
    if self.ctx.mask~=self.mask then return end
    self.ctx.mask=nil
    self.mask:Destroy()
    if self.dirty then self.ctx.refresh() end
end
function Session:popup(title,h)
    if self.modal then self.modal:Destroy() end
    local function close() self.modal:Destroy();self.modal=nil end
    self.modal=area(self.mask,"detail_shade",360,self.ctx.height/2,720,self.ctx.height,close)
    self.modal:SetStyle{backgroundColor={21,19,19,163}}
    local p=Skin.card(self.modal,360,self.center,570,h,"pet_secondary","hz_bg_01")
    skin.titlePlate(p,title,285,54,260,29,54)
    Skin.panelClose(p,"secondary_close",close,self.ctx.opt.bindPressFeedback)
    return p,close
end
function Session:reload()
    self.dirty=true
    self.ctx.view=R.read(GD.main.pets,GD.main.heroResources)
    self.v=self.ctx.view.index[self.v.uid]
    require("hero_pet_ui").syncDots(self.ctx)
end
function Session:submit(req)
    if self.busy or self.ctx.mask~=self.mask then return end
    req.uid=self.v.uid
    self.busy=true
    local ok,result=self.ctx.trade(req)
    self.busy=false
    if not ok then self:notice(result);return end
    self:reload()
    self.material,self.locks=nil,{}
    if not self.v then self:close() else self:draw() end
    return result
end
local function skillHint(v,k)
    local skill,lv,args=G.skill(v,k)
    local hint=skill.name.."  "..lv.."级"
    if k==2 then
        hint=hint..("  %d次%g%%"):format(skill.hits,skill.multiplier/100)
            ..(skill.element=="Ele" and "元素" or "物理").."伤害"
        if skill.gain>0 then hint=hint.."，恢复灵韵"..skill.gain end
    else
        hint=hint.."  "..G.skillText(skill,args)
    end
    return hint
end
function Session:info(k)
    self:notice(skillHint(self.v,k))
end
function M.formationSkills(p,v,notify,centerY)
    txt(p,"技能",255,555,125,28,23,white):SetStyle{textStroke={width=2,color="#315575"}}
    txt(p,"天赋",483,555,260,28,23,white):SetStyle{textStroke={width=2,color="#315575"}}
    local firstY=centerY-34
    local n=0
    for k=4,1,-1 do
        local skill,level=G.skill(v,k)
        if skill then
            local x,y=220+n%2*70,firstY+n//2*68
            plate(p,x,y,62,60,skillColors[k],"#946D42")
            local leveled=k~=2
            glyph(p,skill.icon,leveled and x-4 or x,leveled and y-4 or y,leveled and 44 or 51)
            if leveled then
                formationLevel(p,x,y,level,white,ink)
            end
            area(p,"pet_slot_skill_"..k,x,y,64,62,function()notify(skillHint(v,k))end)
            n=n+1
        end
    end
    for i=1,8 do
        tile(p,v,i,378+(i-1)%4*70,firstY+(i-1)//4*68,62,60,nil,nil,true)
    end
end
function Session:action(i)
    if i==1 then return self:notice("同种灵宠仅一只提供角色加成，主战灵宠按继承比例参战") end
    return self.extra.refund(self,i==3)
end

function Session:upgrade(body)
    local v=self.v
    divider(body,"灵宠天赋",32)
    for i=1,8 do tile(body,v,i,310+((i-1)%4-1.5)*105,100+((i-1)//4)*91,98,79) end
    local count=self.batch and 10 or 1
    local id,n,steps=G.cost(v,count,balance(G.cost(v,1)))
    if steps>0 then price(body,id,n,310,258) end
    button(body,"detail_upgrade",steps==0 and "已满级" or "升 级",310,310,186,function()
        if steps==0 then return end
        if balance(id)<n then return require("hero_item_access_ui").show(id,n) end
        if self:submit{action="level",count=count} then self:notice("灵宠升至 "..self.v.level.." 级") end
    end,steps==0,true)
    plate(body,67,310,27,27,"#F6EAD3","#916842")
    if self.batch then glyph(body,45,67,310,28) end
    txt(body,self.batch and steps>0 and ("连升"..steps.."级") or "连升10级",138,310,119,34,20,brown)
    area(body,"detail_batch",125,310,169,58,function()self.batch=not self.batch;self:draw()end)
    if cfg.awake[v.s.item*100+1] then
        glyph(body,33,523,292,52)
        txt(body,"觉醒",523,330,96,30,20,brown)
        area(body,"detail_awake",523,304,96,90,function()
            require("hero_pet_awaken")(self)
        end)
    end
end
function Session:setDetailVisible(visible)
    self.panel:SetVisible(visible)
    self.body:SetVisible(visible)
end
function Session:draw()
    local ctx=self.ctx
    self.mask:ClearChildren()
    self.modal=nil
    local panel=Skin.card(self.mask,360,self.center-30,620,876,"detail_panel","jb_bg_02",42)
    stage(panel,self.v,self)
    skin.titlePlate(panel,"灵宠详情",310,3,250,27,58)
    Skin.closeButton(panel,"detail_close",function()self:close()end,ctx.opt.bindPressFeedback)
    local body=put(self.mask,UI.Panel{pointerEvents="box-none"},310+50,self.center+300,620,488)
    self.panel,self.body=panel,body
    for i,name in ipairs({"升级","升星","洗练"}) do
        local x=310+(i-2)*167
        local locked=i==3 and self.v.star<cfg.rules.washStar
        Skin.art(body,i==self.tab and "jb_btn_02" or "jb_btn_01",x,397,150,i==self.tab and 58 or 56):SetStyle{opacity=locked and .64 or 1}
        local caption=txt(body,name,x,396,108,45,26,i==self.tab and "#92501B" or white)
        caption:SetStyle{textStroke=i~=self.tab and {width=2,color="#315575"} or nil}
        if i==1 and self.v.canLevel then
            require("hero_auto_fx").diamond(body,x+67,374,"detail_level_dot")
        elseif i==2 and self.v.canStar then
            require("hero_auto_fx").diamond(body,x+67,374,"detail_star_dot")
        end
        if locked then F.lockedCaption(body,caption,x,397,27) end
        area(body,"detail_tab_"..i,x,397,152,68,function()
            if locked then return self:notice("灵宠达到 "..cfg.rules.washStar.." 星解锁洗练") end
            self.tab=i
            self:draw()
        end)
    end
    if self.tab==1 then self:upgrade(body)
    else self.extra.page(self,panel) end
end
function M.show(ctx,v)
    if ctx.mask then return end
    local c=setmetatable({ctx=ctx,v=v,center=(ctx.top+ctx.bottom)/2,tab=1,locks={},
        extra=require("hero_pet_foster")},Session)
    c.mask=area(ctx.root,"detail_mask",360,ctx.height/2,720,ctx.height,function()c:close()end)
    c.mask.petDetail=c
    ctx.mask=c.mask
    require("hero_item_access_ui").bindShopReturn(c.mask,function()
        local awake=c.modal and c.modal:FindById("wake_main")
        c:reload()
        if not c.v then c:close();return end
        c:draw()
        if awake then require("hero_pet_awaken")(c) end
    end)
    c.mask:SetStyle{backgroundColor={21,22,25,179}}
    c:draw()
end
return M
