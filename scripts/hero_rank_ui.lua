-- 排行榜共用蓝金底框、表头和列表。排名来源、刷新与关闭由各入口负责。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local M={ink="#214B70",muted="#41678A",header="#BDDEEF",line="#96C3DE"}
local medals={"#FFE3A4","#D7E5F6","#F6D2B6"}

function M.rowColor(rank,mine)
    if mine then return "#3279B4" end
    return medals[rank] or (rank%2==0 and "#F4FAFD" or "#DDEFF8")
end

function M.card(mask,x,y,w,h,id,title,closeId,close,opt)
    return S.titledCard(mask,x,y,w,h,id,title,closeId,close,62,opt.bindPressFeedback)
end

-- 三列表头与 gameui_ranking 的行共用宽度、内边距与列比例。
M.listWidth=825
M.padding=24
function M.list(mask,x,y,opt,args)
    local h=args.height
    local panel=M.card(mask,x,y,646,h,nil,args.title,args.closeId,args.close,opt)
    local w=M.listWidth/1.5
    local header=D.put(panel,UI.Row{alignItems="center",backgroundColor=M.header,borderRadius=10,
        paddingHorizontal=M.padding,pointerEvents="none"},323,110,w,52)
    for _,col in ipairs({{"名次","12%"},{"玩家","60%"},{args.metric,"28%"}}) do
        local label=D.label(col[1],25,M.ink)
        label:SetStyle{width=col[2],height=64}
        header:AddChild(label)
    end
    local statusY=h-(args.note and 155 or 77)
    local top,bottom=148,statusY-68
    local sc=D.put(panel,UI.ScrollView{scrollY=true,showScrollbar=false},323,(top+bottom)/2,w,bottom-top)
    opt.setupScroll(sc)
    local body=UI.Column{width=M.listWidth,gap=9,flexShrink=0}
    sc:AddChild(body)
    D.rect(panel,323,statusY-41,w,1,M.line)
    local status=D.word(panel,"榜单加载中",323,statusY,w,44,26,M.ink)
    if args.note then D.word(panel,args.note,323,h-76,558,42,25,M.muted) end
    local function empty(message)
        D.word(panel,message,323,(top+bottom)/2,w,46,27,M.muted)
    end
    return panel,body,status,empty
end
return M
