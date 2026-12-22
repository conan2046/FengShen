-- 神通与符文共用按实际字宽排版的效果说明。数字整体换行，标点跟随前词。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local M={}
local terms={
    "物理伤害","雷系伤害","火系伤害","冰系伤害","荆棘伤害","持续伤害","额外打击","免控效果",
    "离火旋风","玉清神雷","地涌金锥","金莲护盾","护盾","重击","创伤","易伤","点燃","冻伤","荆棘",
    "寒冷","眩晕","虚弱","重伤","狂暴","免控","神将","神雷","真火","旋风","缚灵","流血",
}
function M.layout(text,w,size,active,face)
    face=face or Theme.FontFace(nil,"bold")
    local font=Theme.FontSize(size)
    local function width(str) return UI.MeasureTextWidth(str,font,face) end
    local lines={{}}
    local used,pos=0,1
    local function append(part,c)
        local line=lines[#lines]
        local last=line[#line]
        if last and last.color==c then last.text=last.text..part
        else line[#line+1]={text=part,x=used,color=c} end
        used=used+width(part)
    end
    local ink=active and 0x331700 or 0x5f523d
    while pos<=#text do
        local token=text:match("^%d+%.?%d*%%?",pos)
        local tint=token and 0x840707
        if not token then
            for _,term in ipairs(terms) do
                if text:sub(pos,pos+#term-1)==term then token,tint=term,0x8f3605;break end
            end
        end
        token=token or text:match(utf8.charpattern,pos)
        pos=pos+#token
        local tail=text:match(utf8.charpattern,pos)
        if not tail or not ("。！、，；？：）"):find(tail,1,true) then tail="" end
        if used>0 and used+width(token..tail)>w-6 then
            lines[#lines+1]={}
            used=0
        end
        append(token,tint and (active and tint or 0x7b5a44) or ink)
        if tail~="" then append(tail,ink);pos=pos+#tail end
    end
    return lines
end
function M.lineHeight(size)
    return math.ceil(Theme.FontSize(size)*1.47)
end
function M.draw(word,host,lines,x,y,w,size)
    local step=M.lineHeight(size)
    for i,line in ipairs(lines) do
        for _,span in ipairs(line) do
            local width=w-span.x
            word(host,span.text,x+span.x+width/2,y+(i-(#lines+1)/2)*step,width,step,size,span.color,"left")
        end
    end
end
return M
