-- S05.entry 绑定标题、至多三组卡片和操作按钮，位移以 720 宽下的显示像素计。
local LuaTween=require("LuaTween")
local M={}

function M.stop(c)
    if not c or not c.entry then return end
    local entry=c.entry
    c.entry=nil
    entry.sequence:Kill()
    entry.restore()
end

function M.play(c,heading,cards,button,finished)
    M.stop(c)
    local entry={sequence=LuaTween.Sequence(c)}
    local sequence=entry.sequence
    local tracks={}
    local function bind(widget,dy,at,duration)
        local events=widget.props.pointerEvents or "auto"
        local pose={dy=dy,opacity=0}
        local function draw()
            widget:SetStyle{translateY=pose.dy*1.5,opacity=pose.opacity}
        end
        local function restore()
            widget:SetStyle{translateY=0,opacity=1,pointerEvents=events}
        end
        tracks[#tracks+1]=restore
        widget:SetStyle{pointerEvents="none"}
        draw()
        local tween=LuaTween.To(pose,dy==0 and {opacity=1} or {dy=0,opacity=1},duration,"outCubic"):OnUpdate(draw)
        -- 原版嵌套序列按子段起点推进，等待时间放在段内。
        sequence:Join(LuaTween.Sequence():AppendInterval(at):Append(tween))
    end
    bind(heading,-15,0,.60)
    for i,at in ipairs({.06,.21,.36}) do if cards[i] then bind(cards[i],55,at,.65) end end
    bind(button,0,.50,.50)
    function entry.restore()
        for _,restore in ipairs(tracks) do restore() end
    end
    c.entry=entry
    sequence:AppendInterval(1.2-sequence.duration):OnComplete(function()
        if c.entry~=entry then return end
        entry.restore()
        c.entry=nil
        if finished then finished() end
    end)
end
return M
