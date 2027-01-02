-- 洞府全屏页。浏览选择仅存在本次窗口内，所有扣除都经资源账本。
local GD=require('gamedata')
local Book=require('hero_gear_battle')
local Mount=require('hero_mount')
local T=require("hero_trinket")
local mounts=Mount.cfg.looks
local bagName='仙乘阁'
local positions=require('ride_positions')
local Ride=require("ride_visual")
local UI=require('urhox-libs/UI')
local Theme=require('urhox-libs/UI/Core/Theme')
local D=require('hero_dialog')
local F=require('hero_fullscreen')
local S=require('hero_realm_skin')
local stars=require('hero_pet_detail').stars
local dot=require('hero_auto_fx').diamond
local put,rect,txt,plate=D.put,D.rect,F.text,F.plate
local ink,brown,jade,ivory='#492C1A','#815437','#1E6B56','#FFF5CE'
local function noop()end
local primary=require("hero_pet_detail").parts.button
local function caption(p,s,x,y,w,h,size,c,edge)
    return put(p,D.label(s,size,c,edge),x,y,w,h)
end
local Skin=require("hero_scroll_skin")
local blue='#325D80'
local function ribbon(p,x,y,w,name,level)
    Skin.art(p,"df_ys_16",x,y,w,46)
    if level then
        caption(p,name,x-44,y-1,156,43,31,"#FFFFFF","#204E85")
        txt(p,level..'级',x+86,y,89,40,25,'#FFE69B')
    else
        caption(p,name,x,y,208,43,30,"#FFFFFF","#204E85")
    end
end

local function percent(n) return ('%g%%'):format(n/100) end
local function hot(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id='mount_'..id,onClick=fn},x,y,w,h)
end
local function checkmark(p,x,y)
    rect(p,x,y,28,28,'#FBFDFF','#6999BE',5)
    return put(p,require('ui_atlas_images').checkmark(),x+3,y-2,30,27)
end
local function destroyContents(p)
    local children=p:GetChildren()
    for i=#children,1,-1 do children[i]:Destroy() end
end
local function figure(p,id,x,y,k,water,widgetId)
    local r=Ride.new(id,widgetId or (water and "mount_preview" or "mount_icon_"..id))
    local z=r.config
    local tick=put(p,UI.Panel{pointerEvents="none"},0,0,1,1)
    function tick:Update(dt) Ride.advance(r,dt) end
    if water then
        r.center,r.scale,r.lift=0,k*1.5,.23
        local spot=put(p,UI.Panel{},x,water,2,2)
        function spot:Render(vg)
            local l=self:GetAbsoluteLayout()
            Ride.drawShadow(vg,r,l.x+l.w*.5,l.y+l.h*.5)
        end
    end
    r.sprite:SetStyle{zIndex=water and 1 or 0}
    put(p,r.sprite,x,y,z.w*k,z.h*k)
end

-- 和站点工具共用 100×115 的金吒框。切换坐骑时保留骨架和当前待机动作。
local function rider(sky,compact)
    local cx,feet,scale=360,330,2.035
    local w,h,ceiling,water=720,534,80,455
    if compact then
        cx,feet,scale=266,196,1.52
        w,h,ceiling,water=532,304,4,267
    end
    local stage=put(sky,UI.Panel{pointerEvents='none'},w/2,h/2,w,h)
    local layer=put(stage,UI.Panel{pointerEvents='none'},w/2,h/2,w,h)
    local model,src=require("gameui").CreateCombatPreview('player')
    model._boundsSrc=src
    model._riding=true
    put(stage,model,cx-23.5392*scale,feet-57.5*scale,100*scale,115*scale)
    return function(id)
        destroyContents(layer)
        local z=positions[id]
        -- 表内站点是角色框底，鞋底高 8 像素。大造型仅缩小坐骑，鞋底仍对准同一点。
        local sole=feet-8*scale
        local k=math.min(scale,423/z.w,(sole-ceiling)/(z.y-8),(water-11-sole)/(z.h-z.y+8))
        if not compact then k=math.min(k,200/math.max(z.x,z.w-z.x)) end
        figure(layer,id,cx+(z.w/2-z.x)*k,sole+(z.h/2-z.y+8)*k,k,water,compact and 'mount_feed_preview')
    end
end
local art=require('hero_art')
local palette=require('hero_gear_view_config').palette

local function qualityFrame(p,id,x,y,w,h)
    return put(p,UI.Panel(art.frame('helmet',mounts[id].quality)),x,y,w,h)
end
local function mountName(p,id,x,y,w,size,locked)
    local v=mounts[id]
    local q=palette[v.quality]
    if locked then
        local width=UI.MeasureTextWidth(v.nameCN,Theme.FontSize(size),Theme.FontFace(nil,'bold'))/1.5
        F.glyph(p,35,x-width/2-4,y,32)
        x=x+20
    end
    caption(p,v.nameCN,x,y,w,41,size,q.fill,q.outline)
end
local function slot(c,p,x,y,id)
    local v=mounts[id]
    local b=qualityFrame(p,id,x,y,140,164)
    local q=positions[id]
    local icon=put(b,UI.Panel{},70,66,126,117)
    local visible=false
    local function loadIcon()
        figure(icon,id,63,62,math.min(130/q.w,99/q.h))
        visible=true
    end
    local function updateIcon(top)
        local show=y+82>top and y-82<top+c.stableHeight
        if show==visible then return end
        if show then return loadIcon end
        destroyContents(icon)
        visible=false
    end
    if not c.v.stars[v.item] then
        local mask=rect(b,70,66,126,117,{24,14,11,60},nil,7)
        F.glyph(mask,35,63,60,38)
    end
    if v.item==c.v.riding and v.item>0 then
        local tag=rect(b,47,20,82,27,jade,nil,6)
        txt(tag,'乘骑中',41,13,81,27,18,ivory)
    end
    local edge=D.selection(b,70,82,140,164)
    if c.open and Mount.ready(c.st,c.v,v.item) then dot(b,12,12,"mount_ready_"..id) end
    stars(b,70,104,c.v.stars[v.item] or 0,18)
    local check=put(b,UI.Panel{pointerEvents='none'},125,14,32,32)
    F.glyph(check,45,16,16,32)
    local function selectSlot(on)
        edge:SetVisible(on)
        check:SetVisible(on)
    end
    selectSlot(id==c.selected)
    local band=rect(b,70,138,126,36,{26,17,20,199},nil,5)
    mountName(band,id,63,18,126,22)
    return selectSlot,updateIcon
end

local render,train,advance,details
local function transact(c,req,feedback)
    if c.closed or c.busy then return end
    if not c.open then c.opt.notify(c.hint) return end
    c.busy=true
    req.action='mount'
    local ok,res=Book.change(req)
    c.busy=false
    if not ok then c.opt.notify(res) return end
    if c.modal then c.modal:Destroy() c.modal=nil end
    c.opt.changed('mount')
    render(c)
    if res.grants then
        require('hero_reward_ui').enqueue(c.root,true,res)
    elseif req.op=='feed' or req.op=='quickFeed' then
        train(c,req.op=='feed' and req.item or nil)
    else
        c.opt.notify(feedback,'success')
    end
end

local function popup(c,name,h)
    if c.modal then c.modal:Destroy() end
    local function close()
        if c.modal then c.modal:Destroy() c.modal=nil end
    end
    local shade,center=F.pageMask(c.root,'mount_shade',{21,19,19,163},close)
    c.modal=shade
    return Skin.titledCard(center,360,640,610,h,'mount_modal',name,'mount_close',close,Skin.headerHeight,c.opt.bindPressFeedback)
end

local function compare(p,label,now,nextLabel,rows)
    local a=rect(p,305,203,532,165,'#F4E4C5','#C39764',13)
    rect(a,264,24,522,40,'#E7C998',nil,9)
    txt(a,label,96,24,170,40,22,ink)
    txt(a,now,260,24,145,40,21,ink)
    txt(a,nextLabel,428,24,171,40,21,jade)
    for i,r in ipairs(rows) do
        local y=74+(i-1)*56
        txt(a,r[1],96,y,165,40,23,brown)
        txt(a,percent(r[2]),260,y,146,40,24,ink)
        txt(a,'->',341,y,45,40,27,brown)
        txt(a,percent(r[3]),428,y,148,40,24,jade)
    end
end

local function trainingFx(card,sky,item)
    local br=item==1604
    local path="image/effects/mount/"..(br and "Mount_Breakthrough_light" or "Mount_Feeding energy_light")
    local fx=UI.Spine{id=br and "mount_break_fx" or "mount_feed_fx",animation="idle",loop=false,
        defaultMix=0,pma=false,pointerEvents="none"}
    local width=br and 562 or 505
    -- 光柱跟随模型区裁切，避免影响标题与属性栏。卡片本身不启用层级重排。
    if br then put(sky,fx,266,152,532,304)
    else put(card,fx,305,646,532,30) end
    -- 预制体挂点相对宿主中心。喂养骨架的原点在进度条上方，不能用包围盒居中。
    function fx:Render(vg)
        local inst=self.spineInstance_
        if not inst then return end
        local l=self:GetAbsoluteLayout()
        local k=l.w/width
        inst:SetScale(k,-k)
        inst:SetPosition(l.x+l.w/2,l.y+l.h/2+(br and 122.411 or -286.653)*k)
        inst:UpdateWorldTransform()
        nvgSpineRender(vg,inst)
    end
    local update=fx.Update
    function fx:Update(dt)
        if not self:IsLoaded() then
            if self.ready==nil then
                self.waited=(self.waited or 0)+dt
                if self.waited>3 then self:Destroy() end
                return
            end
            if not self.ready or not self:LoadSpine(path..".skel") then self:Destroy() return end
        end
        update(self,dt)
        if self:IsAnimationComplete() then self:Destroy() end
    end
    if cache and cache.DownloadResource then
        cache:DownloadResource(path..".png",function(ok)fx.ready=ok end)
    else fx.ready=true end
end

local function levelRows(row)
    local rows={{"怪物增伤",row.pveUp},{"怪物减伤",row.pveDown}}
    if row.display>=20 then
        rows[3],rows[4]={"擂台增伤",row.arenaUp},{"擂台减伤",row.arenaDown}
    end
    return rows
end

local function levelComparison(card,a,b)
    local box=rect(card,305,485,532,188,'#F4E4C5','#C39764',13)
    rect(box,264,23,522,38,'#E7C998',nil,9)
    txt(box,'当前',b and 141 or 264,23,208,38,22,ink)
    if b then txt(box,'下级',405,23,170,38,22,jade) end
    local rows,nextRows=levelRows(a),b and levelRows(b)
    for i,r in ipairs(rows) do
        local y=46+(i-.5)*136/#rows
        txt(box,r[1],b and 93 or 162,y,156,34,22,brown)
        txt(box,percent(r[2]),b and 224 or 365,y,124,34,23,ink)
        if b then
            local n=nextRows[i][2]
            txt(box,'→',310,y,50,34,24,brown)
            txt(box,percent(n),418,y,159,34,23,n==r[2] and ink or jade)
        end
    end
end

function train(c,used,selected)
    local v,st=c.v,c.st
    local br=v.next and v.next.core>0
    local card=popup(c,br and '坐骑突破' or '坐骑升级',962)
    require("hero_item_access_ui").bindShopReturn(card,function()
        render(c)
        train(c)
    end)
    local sky=put(card,UI.Panel{overflow="hidden"},305,230,532,304)
    put(sky,UI.Panel{pointerEvents="none",backgroundImage="image/ui_bg/js_bg_01.jpg",backgroundFit="fill"},266,152,532,511)
    rider(sky,true)(Mount.riding(st))
    levelComparison(card,v.row,v.next)
    txt(card,'喂养等级 '..v.row.display..'级',305,606,480,40,26,ink)
    local normal=v.next and not br
    rect(card,305,646,532,30,'#644732','#51331D',14)
    local w=524*(normal and v.exp/v.next.exp or 1)
    if w>0 then rect(card,43+w/2,646,w,24,'#54AA73',nil,12) end
    D.progressText(caption(card,normal and v.exp..'/'..v.next.exp or 'MAX',305,646,480,30,21,ivory,ink))
    if used then trainingFx(card,sky,used) end
    if not v.next then
        txt(card,'所有坐骑共享喂养等级，已满级',305,780,536,56,25,jade)
        return
    end
    if not selected and Mount.count(st,c.food)==0 then
        c.food=1601
        for id=1601,1603 do if Mount.count(st,id)>0 then c.food=id break end end
    end
    local plan=Mount.plan(st,v,c.food,v.quick)
    local have=Mount.count(st,plan.item)
    local hint='所有坐骑等级共享'
    if br then
        D.reward(card,card,{itemId=1604,count=""},305,731,88,function()
            require("hero_item_access_ui").show(1604,plan.count)
        end,'mount_core')
        txt(card,have..'/'..plan.count,305,796,240,38,23,have>=plan.count and jade or '#B33B27')
        hint=hint..'，突破后可继续喂养'
    else
        for i,id in ipairs({1601,1602,1603}) do
            local x,n=305+(i-2)*112,Mount.count(st,id)
            local cell=D.reward(card,card,{itemId=id,count=n},x,735,88,function()
                if c.food==id then return require("hero_item_access_ui").show(id,plan.count) end
                c.food=id
                train(c,nil,true)
            end,'mount_food_'..id)
            if n==0 then cell:SetStyle{opacity=.5} end
            if id==c.food then D.selection(card,x,735,88) end
        end
        local check=hot(card,'batch',120,846,164,62,function()
            transact(c,{op='quickFeed',enabled=not v.quick})
        end)
        checkmark(check,23,31):SetVisible(v.quick)
        txt(check,'一键喂养',98,31,116,42,22,ink)
        local left=Mount.untilBreak(v.level)
        if left then hint=hint..'，再升级'..left..'级后将突破' end
    end
    primary(card,'mount_feed_confirm',br and '突破' or '喂养',305,846,186,function()
        if not c.open then c.opt.notify(c.hint) return end
        if have<plan.count then return require("hero_item_access_ui").show(plan.item,plan.count) end
        transact(c,{op='feed',item=plan.item,count=plan.count,level=v.level,exp=v.exp,batch=v.quick})
    end,not c.open or have<plan.count)
    txt(card,c.hint or hint,305,913,552,44,22,brown)
end

function advance(c)
    local look=mounts[c.selected]
    local id=look.item
    if c.open and Mount.canClaim(c.v,id) then
        transact(c,{op='claim',item=id})
        return
    end
    local star=c.v.stars[id]
    local current=star and Mount.cfg.stars[id][star]
    local n=Mount.nextStar(c.v,id)
    if not n then c.opt.notify(current and '已满星' or '该坐骑暂未开放获取') return end
    if not c.open then c.opt.notify(c.hint) return end
    local p=popup(c,current and '坐骑升星' or '解锁坐骑',575)
    txt(p,'收集属性无需乘骑即可生效',305,95,505,40,21,jade)
    compare(p,'收集属性',current and star..' 星' or '未解锁',current and n.star..' 星' or '解锁后',
        {{'最终增伤',current and current.finalUp or 0,n.finalUp},
         {'最终减伤',current and current.finalDown or 0,n.finalDown}})
    local have=Mount.count(c.st,id)
    local row=rect(p,305,394,466,104,'#F9EBCF','#C89C64',10)
    local b=qualityFrame(row,c.selected,59,50,87,87)
    figure(b,c.selected,43,43,.36)
    local color=require("hero_detail_ui").amountColor(n.cost,have)
    D.word(row,"持有 "..GD.fmtNum(have).." / 需要 "..n.cost,279,52,332,52,24,color)
    require("hero_item_access_ui").hit(p,id,305,394,466,104,n.cost)
    txt(p,'点击材料查看获取途径',305,470,460,38,20,brown)
    primary(p,'mount_star_confirm',current and '升星' or '解锁',305,521,196,function()
        if have<n.cost then return require("hero_item_access_ui").show(id,n.cost) end
        transact(c,{op='star',item=id,target=n.star},current and '已升至 '..n.star..' 星' or '坐骑已解锁')
    end,have<n.cost)
end

function details(c,help)
    if not help then
        local v=c.v
        local groups={}
        if c.page=='bag' then
            groups[1]={title="收集属性  ·  已激活坐骑合计",rows={{"最终增伤",percent(v.up)},{"最终减伤",percent(v.down)}}}
        else
            local rows=levelRows(v.row)
            for _,r in ipairs(rows) do r[2]=percent(r[2]) end
            groups[1]={title="坐骑基础属性",rows=rows}
            local panel=require("hero_panel_view")
            local function skills(title,attrs)
                local cells={}
                for _,a in ipairs(attrs) do
                    local k=a.def.key
                    local name=panel.name(k)
                    if a.up~=0 then cells[#cells+1]={name,panel.format(k,a.up)} end
                    if a.scale~=0 then cells[#cells+1]={name.."增幅",percent(a.scale)} end
                end
                if #cells>0 then groups[#groups+1]={title=title,rows=cells} end
            end
            local base,extra=T.skillAttributes(v.slots)
            skills("技能基础属性",base)
            skills("技能额外属性",extra)
        end
        require("hero_detail_ui").attributes(c.opt,groups,function(h)return popup(c,'属性详情',h)end)
        return
    end
    require("hero_help_ui").show(c.opt,610,function(h)return popup(c,"坐骑说明",h)end,{
        {"解锁与乘骑","在"..bagName.."选择坐骑，消耗同名坐骑解锁。","解锁后，点击坐骑名称右侧的乘骑按钮即可乘骑。",
            "紫霞莲台可从狩猎绘章收集奖励获得。解锁后，点击左上方升星，每次消耗一枚，最高五星。",
            "已解锁坐骑的收集属性同时生效。",c.hint or "默认御剑不增加收集属性。"},
        {"喂养与突破","喂养提升共享等级，突破需消耗裂界灵核。",
            "一键喂养只用所选材料补足本级经验，不足时用完现有数量。"},
        {"骑装与鉴定","骑装可在藏经楼获取，喂养至 0、3、5、7 级依次开启骑装槽。",
            "穿戴后属性生效，神品需先鉴定。","神品每升一星增加一条技能，最高五星。",
            "勾选品质会同时选中更低品质，可点骑装单独取消。",
            "批量分解会跳过神品、已锁定和穿戴中的骑装。"}
    })
end

local equipmentSlots
local function top(c,p,bag)
    local sky=put(p,UI.Panel{pointerEvents='box-none'},360,340,720,680)
    local show=rider(sky)
    if c.hint then caption(sky,c.hint,360,91,600,38,20,ivory,ink) end
    if bag then
        F.glyph(sky,21,651,40,48)
        caption(sky,'收集属性',651,75,108,33,21,'#FFFFFF','#284C70')
        hot(sky,'collection',651,50,116,94,function() details(c) end)
        local info=put(sky,UI.Panel{pointerEvents='box-none'},360,338,720,676)
        return function(id)
            show(id)
            destroyContents(info)
            local star=c.v.stars[mounts[id].item]
            if star and star>0 then stars(info,360,506,star,28) end
            local item=mounts[id].item
            if star~=nil and Mount.nextStar(c.v,item) then
                primary(info,'mount_star','升星',96,147,142,function()advance(c)end,not c.open)
                if c.open and Mount.ready(c.st,c.v,item) then dot(info,157,123,'mount_star_dot') end
            end
            Skin.art(info,'df_ys_16',360,466,322,46)
            mountName(info,id,360,466,190,28,star==nil)
        end
    else
        local id=Mount.riding(c.st)
        show(id)
        F.glyph(sky,39,659,39,52)
        caption(sky,'图鉴',659,73,84,30,21,'#FFFFFF','#284C70')
        hot(sky,'atlas',659,49,92,94,function() c.page='bag' render(c) end)
        equipmentSlots(c,sky)
        local row=c.v.row
        ribbon(sky,360,466,322,mounts[id].nameCN,row.display)
        local star=c.v.stars[mounts[id].item]
        if star and star>0 then stars(sky,360,506,star,28) end
        Skin.art(sky,'qc_bg_02',251,584,468,82)
        for i,pair in ipairs({{'怪物增伤',row.pveUp},{'怪物减伤',row.pveDown}}) do
            local x=118+199*(i-1)
            txt(sky,pair[1],x-29,583,121,45,24,blue)
            txt(sky,percent(pair[2]),x+59,583,72,45,25,'#13805B')
        end
        F.glyph(sky,21,449,584,45)
        hot(sky,'attrs',251,584,468,82,function() details(c) end)
        local label=not c.v.next and '已满级' or c.v.next.core>0 and '突 破' or '喂 养'
        Skin.art(sky,'hz_btn_02',601,584,190,75)
        txt(sky,label,601,582,164,58,32,'#A46220')
        hot(sky,'food',601,584,190,75,function() train(c) end)
        if c.open and Mount.feedReady(c.st,c.v) then dot(sky,682,553,'mount_feed_ready') end
    end
end

local function bagActions(c,p)
    local item=mounts[c.selected].item
    local owned=c.v.stars[item]~=nil
    local riding=owned and c.v.riding==item
    local label=riding and '乘骑中' or owned and '乘骑' or Mount.canClaim(c.v,item) and '领取' or '解锁'
    local button=hot(p,owned and 'ride' or 'unlock',74,34,148,68,function()
        if riding then return end
        if not owned then advance(c) return end
        transact(c,{op='ride',item=item},'已乘骑'..mounts[c.selected].nameCN)
    end)
    local face=Skin.art(button,riding and 'hz_btn_01' or 'hz_btn_02',74,34,138,55)
    txt(button,label,74,33,129,47,25,riding and '#FFFFFF' or '#98551E')
    if not riding and c.opt.bindPressFeedback then c.opt.bindPressFeedback(button,face,1.05) end
    if c.open and not owned and Mount.ready(c.st,c.v,item) then dot(p,137,10,'mount_can_unlock') end
end

local function bagpage(c,p)
    local preview=put(p,UI.Panel{pointerEvents='box-none'},360,380,720,760)
    local selectLook=top(c,preview,true)
    selectLook(c.selected)
    ribbon(p,360,579,310,'选择坐骑')
    local stableHeight=c.height-730
    c.stableHeight=stableHeight
    local listY=622+stableHeight/2
    Skin.art(p,'js_bg_02',360,listY,684,stableHeight+24)
    local list=put(p,UI.ScrollView{id='mount_list',scrollY=true,showScrollbar=false},360,listY,638,stableHeight)
    c.opt.setupScroll(list)
    local order=Mount.cfg.order
    local view=UI.Panel{width=638*1.5,height=(math.ceil(#order/4)*180+6)*1.5,flexShrink=0,pointerEvents='box-none'}
    list:AddChild(view)
    c.list=list
    local actions=put(p,UI.Panel{pointerEvents='box-none'},562,466,148,68)
    local markers,icons={},{}
    for i,id in ipairs(order) do
        local x,y=85+156*((i-1)%4),93+180*((i-1)//4)
        markers[id],icons[i]=slot(c,view,x,y,id)
        hot(view,'look_'..id,x,y,148,173,function()
            if c.selected==id then return end
            -- 浏览不重建列表，保持滚动位置、惯性和小图帧序。
            markers[c.selected](false)
            c.selected=id
            markers[id](true)
            destroyContents(actions)
            selectLook(id)
            bagActions(c,actions)
        end)
    end
    -- 快速滚动时只保留最新可见行的请求，每帧最多补两张，避免整屏同时解码。
    local pending={}
    local onScroll,update=list.props.onScroll,list.Update
    list.props.onScroll=function(self,sx,sy)
        if onScroll then onScroll(self,sx,sy) end
        pending={}
        for _,updateIcon in ipairs(icons) do
            local loadIcon=updateIcon(sy/1.5)
            if loadIcon then pending[#pending+1]=loadIcon end
        end
    end
    function list:Update(dt)
        update(self,dt)
        for i=1,math.min(2,#pending) do
            local loadIcon=table.remove(pending,1)
            loadIcon()
        end
    end
    list:SetScrollDirect(0,math.min(c.offset or 0,math.max(0,view.props.height-stableHeight*1.5)))
    -- 首次构建时直接接手旧页面的纹理。
    for _,loadIcon in ipairs(pending) do loadIcon() end
    pending={}
    bagActions(c,actions)
end


local function gear(p,x,y,size,kind,t)
    local a,b,c=table.unpack(({
        {0x23616B,0x5FBEAD,0xCEF7D1},{0x5D3B78,0xA278C1,0xF9D1FF},
        {0x873A22,0xE1793B,0xFFD774},{0x254370,0x5696BB,0xA7E5F2}
    })[t])
    local e,g=0x442514,0xFFBF49
    S.ornament(p,x,y,size,size,function(path,box,vg)
        nvgScale(vg,size/100,size/100)
        nvgLineJoin(vg,NVG_ROUND)
        if kind==1 then
            path({15,48,35,32,78,27,92,59,74,83,43,91,16,67},a,e,4)
            path({19,49,75,37,87,58,70,77,44,84,19,65},b,e,3)
            path({16,23,33,20,45,36,62,34,75,13,85,15,91,41,78,54,43,63,19,52,9,32},0x985127,e,4)
            path({13,32,27,30,39,44,65,41,78,21,85,25,74,48,42,54,22,46},g,e,3)
            path({40,53,52,53,58,75,48,80},0x995433,e,3)
            path({43,75,58,68,69,79,47,88},g,e,3)
            path({50,78,57,74,61,78,52,82},a)
            path({17,24,30,22,35,28,21,30},c)
        elseif kind==2 then
            path({12,40,24,21,48,11,72,15,90,33,83,67,66,89,54,81,66,59,72,38,57,28,40,30,30,44,31,63,42,80,28,88,12,68},b,e,5)
            path({18,43,29,26,49,18,69,21,80,33,69,28,47,24,31,31,21,49},c)
            path({23,58,35,77,26,81,16,61},a)
            path({69,58,80,53,72,73,65,82,58,79},a)
            for _,v in ipairs({{25,43},{44,22},{74,31},{28,70},{72,65}}) do box(v[1]-4,v[2]-4,8,8,4,g,e,2.4) end
        elseif kind==3 then
            path({10,55,22,25,46,12,81,19,93,36,70,47,52,65,41,90,22,83},a,e,4)
            path({16,53,26,30,46,18,78,24,55,35,37,57,32,78},b,e,3)
            path({24,38,32,28,54,21,40,32},c)
            path({42,13,52,11,69,46,58,55},g,e,3)
            path({15,46,23,42,52,59,45,70},g,e,3)
            path({53,38,71,30,79,45,68,61,49,54},g,e,3)
            path({56,46,66,39,71,45,66,53},b,e,2)
        else
            path({12,42,23,20,54,12,79,20,91,41,83,62,64,82,46,86,25,72},a,e,4)
            path({24,43,36,29,61,27,77,39,73,54,54,70,39,64},0xFFF0C8,e,3)
            path({20,38,31,24,57,18,74,28,51,24,33,31},c)
            path({26,29,62,65,56,78,18,37},g,e,3)
            path({59,60,72,55,87,77,81,75,84,88,62,82},0xDB442F,e,3)
            box(50,53,20,20,10,g,e,3)
            box(55,58,10,10,5,b,e,2)
        end
    end)
end

local parts={'鞍座','面甲','蹄铁','护铠'}
local shapes={1,3,2,4}
local tints={[2]=1,[3]=4,[4]=2,[5]=3,[6]=3}
local function trinketIcon(p,x,y,n,row)
    local frame=put(p,UI.Panel(art.frame('helmet',row.quality)),x,y,n,n)
    gear(frame,n/2,n/2,n*.86,shapes[row.part],tints[row.quality])
    local badge=row.identified==0 and '未鉴定' or row.star>0 and row.star..'星'
    if badge then caption(frame,badge,n/2,n-14,n-4,28,18,'#FFE594',ink) end
    if row.locked then F.glyph(frame,15,15,26,28) end
end

local function recycle(c,rows)
    local sums,ids={},{}
    for _,v in ipairs(rows) do
        if not v.locked and v.identified==1 and (#rows==1 or v.quality<6) then
            local id,n,stars=T.refund(v)
            sums[id]=(sums[id] or 0)+n
            sums[1606]=(sums[1606] or 0)+stars
            ids[#ids+1]=v.uid
        end
    end
    if #ids==0 then return c.opt.notify('暂无可分解骑装') end
    local sheet=popup(c,'分解确认',506)
    local one=#rows==1 and rows[1]
    txt(sheet,one and one.name..'  '..one.star..'星' or '本次将分解 '..#ids..' 件骑装',305,128,534,40,26,ink)
    txt(sheet,'分解后无法找回，将返还',305,180,515,38,22,brown)
    local i=0
    for _,id in ipairs({1601,1602,1603,1606}) do
        if (sums[id] or 0)>0 then
            txt(sheet,require('hero_resources').item(id).nameCN..' × '..sums[id],305,233+i*44,506,40,24,jade)
            i=i+1
        end
    end
    primary(sheet,'mount_cancel','取消',180,434,181,function() c.modal:Destroy() c.modal=nil end)
    primary(sheet,'mount_confirm','确认分解',430,434,203,function()
        if c.modal and sheet==c.confirm then
            transact(c,{op='salvage',uids=ids,star=one and one.star},'已分解')
        end
    end)
    c.confirm=sheet
end

local function trinketDetail(c,row,worn)
    local def=T.cfg.items[row.id]
    local sheet=popup(c,'骑装详情',840)
    require("hero_item_access_ui").bindShopReturn(sheet,function()
        render(c)
        trinketDetail(c,row,worn)
    end)
    trinketIcon(sheet,100,166,106,row)
    local q=palette[row.quality]
    caption(sheet,row.name,311,137,288,42,26,q.fill,q.outline)
    txt(sheet,parts[row.part]..'   '..(worn and '已穿戴' or '背包')..'   '..row.star..'星',311,191,300,39,22,brown)
    primary(sheet,'mount_lock',row.locked and '解锁' or '锁定',508,163,126,function()
        transact(c,{op='lockGear',uid=row.uid,previous=row.locked or 0},row.locked and '已解锁' or '已锁定')
    end)
    local current=c.v.slots[row.part]
    local need=Mount.slotLevels[row.part]
    local locked=c.v.level<need
    rect(sheet,305,279,536,71,'#E6C897',nil,12)
    txt(sheet,T.describe(def,row.star),305,279,530,50,21,ink)
    local unknown=row.identified==0
    if unknown then
        txt(sheet,'鉴定后获得随机技能，鉴定不消耗材料',305,450,544,54,23,brown)
    else
        txt(sheet,'骑装技能   '..#row.skills..' / '..def.cap,305,349,512,38,24,ink)
        for i,s in ipairs(row.skills) do
            local sk=T.cfg.skills[s.id]
            txt(sheet,T.describe(sk,s.level),305,363+34*i,536,34,21,sk.grade>=5 and jade or brown)
        end
        local extra=T.extra(row)
        if extra then txt(sheet,extra,305,669,536,29,18,jade) end
    end
    local cost=T.cfg.stars[row.star+1]
    local raise=not unknown and row.star<def.maxStar
    local stars=Mount.count(c.st,1606)
    if raise then
        txt(sheet,'升星增加一条技能   神品骑装星 '..stars..' / '..cost.cost,305,707,547,40,22,stars>=cost.cost and jade or brown)
        require("hero_item_access_ui").hit(sheet,1606,305,707,547,44,cost.cost)
        primary(sheet,'mount_raise','升星',305,774,152,function()
            if stars<cost.cost then return require("hero_item_access_ui").show(1606,cost.cost) end
            transact(c,{op='raise',uid=row.uid,star=row.star},'已升至 '..(row.star+1)..' 星')
        end,stars<cost.cost)
    end
    if not worn and not unknown then
        primary(sheet,'mount_recycle','分解',123,774,145,function()
            if row.locked then return c.opt.notify('请先解锁骑装') end
            recycle(c,{row})
        end,row.locked~=nil)
    end
    local label=unknown and '鉴定' or worn and '卸下' or locked and need..'级解锁' or current and '替换' or '穿戴'
    primary(sheet,'mount_wear',label,unknown and 305 or 484,774,166,function()
        if unknown then return transact(c,{op='identify',uid=row.uid},'鉴定完成，请查看骑装技能') end
        if locked then return c.opt.notify('坐骑喂养至'..need..'级解锁') end
        transact(c,{op=worn and 'takeOff' or 'wear',uid=row.uid,previous=current and current.uid or 0},
            (worn and '已卸下' or '已穿戴')..row.name)
    end,not c.open or locked and not unknown)
end

local M={}
local current
local function visitLibrary(c)
    if c.closed or current~=c then return end
    local opt,close,part=c.opt,c.onClose,c.part
    require("hero_item_access_ui").visitBagSource("library",function()
        c.closed=true
        c.root:Destroy()
    end,function()
        if not current then M.open(opt,close,part) end
    end)
end

local function boxes(c,total)
    local sheet=popup(c,'骑装开箱',686)
    for id=1690,1694 do
        local n=Mount.count(c.st,id)
        local y=142+89*(id-1690)
        local name=require('hero_resources').item(id).nameCN
        txt(sheet,name..' × '..n,213,y,334,52,22,ink)
        require("hero_item_access_ui").hit(sheet,id,213,y,334,52,1)
        primary(sheet,'mount_box_'..id,'开启',476,y,150,function()
            if n==0 then return require("hero_item_access_ui").show(id,1) end
            if total>=T.limit then return c.opt.notify('骑装背包已满，请先分解') end
            transact(c,{op='openBox',item=id},'开箱成功')
        end,n==0 or total>=T.limit)
    end
    txt(sheet,'藏经楼寻宝可得青匣，赤焰、七彩神像可得金匣',305,556,551,40,21,brown)
    primary(sheet,'mount_library','前往藏经楼',305,618,234,function() visitLibrary(c) end)
end

function equipmentSlots(c,sky)
    for part,pos in ipairs({{88,193},{632,193},{88,351},{632,351}}) do
        local x,y=pos[1],pos[2]
        local row=c.v.slots[part]
        local need=Mount.slotLevels[part]
        local locked=c.v.level<need
        if row then
            trinketIcon(sky,x,y,98,row)
        else
            local cell=rect(sky,x,y,83,83,{68,67,67,180},'#624834',40)
            if locked then F.glyph(cell,35,40,40,44)
            else D.symbol(cell,"slotPlus",40,40,44) end
        end
        local label=row and row.name or locked and need..'级解锁' or '待穿戴'
        caption(sky,label,x,y+69,145,36,22,'#FFFFFF','#1D405E')
        hot(sky,'slot_'..part,x,y+15,136,125,function()
            if locked then c.opt.notify('坐骑喂养至'..need..'级解锁') return end
            if row then trinketDetail(c,row,true) return end
            c.part=part
            render(c)
        end)
    end
end

-- 选择只属于当前背包视图。切页、换部位、取消或结算后都丢弃。
local function salvagePicker(c,p,rows,y)
    local checked,chosen,ticks,marks={},{},{},{}
    local total=txt(p,'',356,y,278,50,23,blue)
    local function eligible(row)
        return row.quality<6 and row.identified==1 and not row.locked
    end
    local function refresh()
        local n=0
        for _,v in ipairs(rows) do
            local on=chosen[v.uid]==true
            if on then n=n+1 end
            if marks[v.uid] then marks[v.uid]:SetVisible(on) end
        end
        for q,tick in pairs(ticks) do tick:SetVisible(checked[q]==true) end
        total:SetText((parts[c.part] or '全部')..'  ·  已选 '..n..' 件')
    end
    for q=2,5 do
        local hit=hot(p,'quality_'..q,111+(q-2)*166,677,156,62,function()
            local on=not checked[q]
            local first=on and 2 or q
            for k=first,q do checked[k]=on end
            for _,v in ipairs(rows) do
                if eligible(v) and v.quality>=first and v.quality<=q then chosen[v.uid]=on end
            end
            refresh()
        end)
        plate(hit,78,31,151,52,'#F9F0DC','#BD9766')
        ticks[q]=checkmark(hit,34,31)
        local style=palette[q]
        caption(hit,style.name,98,30,85,42,25,style.fill,style.outline)
    end
    primary(p,'mount_salvage_cancel','取消',118,y,174,function() render(c) end)
    primary(p,'mount_salvage_review','确认分解',591,y,194,function()
        local selected={}
        for _,v in ipairs(rows) do
            if chosen[v.uid] and eligible(v) then selected[#selected+1]=v end
        end
        if #selected==0 then return c.opt.notify('请先选择要分解的骑装') end
        recycle(c,selected)
    end)
    refresh()
    return function(view,x,y,row)
        if eligible(row) then
            local mark=put(view,UI.Panel{pointerEvents='none'},x,y,96,96)
            D.selection(mark,48,48,96)
            checkmark(mark,75,21)
            mark:SetVisible(false)
            marks[row.uid]=mark
        end
        hot(view,'trinket_'..row.uid,x,y,99,99,function()
            if not eligible(row) then return c.opt.notify(row.locked and '请先解锁骑装' or '神品骑装请单独分解') end
            chosen[row.uid]=not chosen[row.uid]
            refresh()
        end)
    end
end

local function equip(c,p,selecting)
    top(c,p,false)
    local rows,total=Mount.trinkets(c.st,c.part)
    local listH=c.height-895
    local listY=716.5+listH/2
    local actionsY=c.height-134
    Skin.art(p,'js_bg_02',360,listY,686,listH)
    local pick
    if selecting then
        pick=salvagePicker(c,p,rows,actionsY)
    else
        for i=0,#parts do
            local x=92+i*134
            local selected=(c.part or 0)==i
            local button=hot(p,'filter_'..i,x,677,127,60,function()
                if selected then return end
                c.part=i>0 and i or nil
                render(c)
            end)
            Skin.art(button,selected and 'js_btn_02' or 'js_btn_03',63.5,30,126,55)
            caption(button,parts[i] or '全部',63.5,28,106,45,27,selected and '#AE691D' or '#FFFFFF',not selected and '#247DAB' or nil)
        end
        txt(p,'骑装  '..total..' / '..Mount.trinketCapacity,151,actionsY,262,50,26,blue)
        primary(p,'mount_box','开箱',378,actionsY,173,function() boxes(c,total) end)
        if c.open and Mount.boxReady(c.st) then dot(p,450,actionsY-22,'mount_box_dot') end
        primary(p,'mount_decompose','批量分解',581,actionsY,190,function()
            if not c.open then return c.opt.notify(c.hint) end
            render(c,true)
        end)
    end
    if #rows==0 then
        local hint=total==0 and '暂无骑装' or c.part and '暂无该部位骑装' or '暂无未穿戴的骑装'
        D.emptyLink(p,"mount_empty_library",hint.."，可前往藏经楼获取骑装箱，",360,listY,652,function()
            visitLibrary(c)
        end)
        return
    end
    local list=put(p,UI.ScrollView{id='mount_equipment',scrollY=true,showScrollbar=false},360,listY,668,listH-16)
    c.opt.setupScroll(list)
    local view=UI.Panel{width=668*1.5,height=(math.ceil(#rows/6)*110+12)*1.5,flexShrink=0,pointerEvents='box-none'}
    list:AddChild(view)
    for i,row in ipairs(rows) do
        local x,y=59+110*((i-1)%6),61+110*((i-1)//6)
        trinketIcon(view,x,y,96,row)
        if pick then pick(view,x,y,row)
        else hot(view,'trinket_'..row.uid,x,y,99,99,function() trinketDetail(c,row,false) end) end
    end
end
function render(c,selecting)
    if c.list then c.offset=select(2,c.list:GetScroll()) c.list=nil end
    -- 整页、弹窗和领奖遮罩分层，避免遮罩排序改变同层文字和底板的绘制顺序。
    -- 先让新页面接手可见图集，避免乘骑或升星时释放后立即重载整屏纹理。
    local previous=c.body
    local h=c.height
    local p=put(c.content,UI.Panel{pointerEvents='box-none'},360,h/2,720,h)
    c.body=p
    c.st=require('hero_resource_save').read(GD.main)
    c.v=Mount.view(c.st)
    c.open,c.hint=Mount.open(c.st,Book.day())
    local page=c.page
    if page=='bag' then bagpage(c,p)
    else equip(c,p,selecting) end
    if previous then previous:Destroy() end
    S.titlePlate(p,page=='bag' and bagName or '坐骑',360,50,214,35,53)
    Skin.art(p,'phb_btn_01',54,49,46,46)
    hot(p,'help',54,49,89,85,function() details(c,true) end)
    local navY=h-46
    F.back(p,c.opt,'mount_back',function()
        c.closed=true
        c.root:Destroy()
        c.onClose()
    end,navY)
    for i,t in ipairs({{'equip','坐骑'},{'bag',bagName}}) do
        local x=F.tabX(i,2)
        F.bottomTab(p,x,navY,t[2],page==t[1],false)
        hot(p,'tab_'..t[1],x,navY,160,76,function()
            if c.page~=t[1] then c.page=t[1] render(c) end
        end)
        if c.open then
            local ready=t[1]=='equip' and (Mount.feedReady(c.st,c.v) or Mount.boxReady(c.st))
            if t[1]=='bag' then
                for item in pairs(Mount.items) do if Mount.ready(c.st,c.v,item) then ready=true break end end
            end
            if ready then dot(p,x+67,navY-26,'mount_dot_'..t[1]) end
        end
    end
end

-- 按实际事务结果继续首骑教学。取消确认、领取失败和手动换外观都不会跳过解锁。
function M.guideAction()
    local c=current
    if not c or c.closed or not c.v or not c.open or c.busy or require("hero_reward_ui").isOpen(c.root) then return end
    local look=mounts[11]
    local item=look.item
    if c.modal then
        if c.selected==look.id and c.modal:FindById("mount_star_confirm") and not c.v.stars[item]
            and Mount.ready(c.st,c.v,item) then
            return "mount_star_confirm","确认消耗本体，解锁"..look.nameCN
        end
        return
    end
    if c.v.riding>0 then
        if c.page=="bag" then return "mount_tab_equip","返回坐骑页" end
        return "mount_food","查看喂养材料和共享等级",true
    end
    if c.page~="bag" then return "mount_tab_bag","进入仙乘阁，领取首只坐骑" end
    if c.selected~=look.id then return "mount_look_"..look.id,"选择"..look.nameCN end
    if c.v.stars[item] then return "mount_ride","乘骑"..look.nameCN.."，带它出战" end
    if Mount.canClaim(c.v,item) then return "mount_unlock","领取赠送的"..look.nameCN end
    if Mount.ready(c.st,c.v,item) then return "mount_unlock","查看解锁消耗" end
end

function M.closeForSource()
    local c=current
    if c and not c.closed then
        c.closed=true
        c.root:Destroy()
        c.onClose(true)
    end
end
function M.open(opt,onClose,part)
    local st=GD.main.heroResources
    local p=UI.Panel{id='mount_screen',zIndex=420,backgroundColor='#E0F2FF',onClick=noop}
    opt.root:AddChild(p)
    F.mount(p,'js_bg_01')
    local c={opt=opt,root=p,part=part,onClose=onClose,page='equip',selected=Mount.riding(st),food=1601}
    current=c
    local destroy=p.Destroy
    function p:Destroy()
        if current==c then current=nil end
        return destroy(self)
    end
    -- 渐变延伸到安全区和宽屏两侧，只有可点击的页签需要内收。
    local fade=UI.Panel{position='absolute',left=0,bottom=0,width='100%',pointerEvents='none',
        backgroundGradient={type='linear',direction='to-bottom',from={162,214,246,0},to={136,196,241,225}}}
    p:AddChild(fade)
    F.watchPage(p,1040,function(content,h,area)
        fade:SetStyle{height=112*1.5+area.bottomInset}
        c.content,c.height=content,h
        render(c)
    end)
end
return M
