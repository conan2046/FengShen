-- 用同一份开战资源、固定步长和已确认的输入复演。不序列化引擎节点和协程。
local Save=require("hero_resource_save")
local M={}
local function shallow(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end

function M.new(gd,req)
    local main=gd.main
    local source=main.heroResources
    local previous=source.gear.rift and source.gear.rift.active
    local log=previous and shallow(previous) or {
        affixVersion="1",
        floor=tostring(req.floor),count=tostring(req.count or 1),gift=req.gift and tostring(req.gift),
        actor=Save.stage({},Save.read(main)).heroResources,frame="0"
    }
    log.inputs=shallow(log.inputs or {})
    if not previous and req.gifts then
        log.gifts={}
        for key,n in pairs(req.gifts) do log.gifts[key]=tostring(n) end
    end
    local cursor,resume=0,tonumber(log.frame)
    local j={frame=0}
    function j:check()
        assert(main==gd.main and main.heroResources==source,"角色资源已变化，请重新进入秘境")
    end
    function j:save()
        self:check()
        assert(self.frame>=resume,"正在恢复秘境")
        log.frame=tostring(self.frame)
        local nextSection=shallow(source)
        nextSection.gear=shallow(source.gear)
        nextSection.gear.rift=shallow(source.gear.rift or {})
        local stored=shallow(log)
        stored.inputs=shallow(log.inputs)
        nextSection.gear.rift.active=stored
        local at,last=main.saveUpdatedAt,main.lastActivityAt
        main.heroResources=nextSection
        local ok,saved=pcall(gd.SaveNow)
        if not ok or not saved then
            main.heroResources,main.saveUpdatedAt,main.lastActivityAt=source,at,last
            error("秘境进度保存失败，请从上次保存处继续")
        end
        source=nextSection
    end
    function j:play(kind,v,show)
        self.frame=v.report.frames
        if kind=="frame" then
            if self.frame<resume then
                if self.frame%240==0 then show("loading",v) end
                return
            end
            if self.frame%90==0 and (self.frame>resume or not previous) then self:save() end
            show(kind,v)
            self:check()
            return
        end
        cursor=cursor+1
        local input=log.inputs[cursor]
        if input then
            assert(input.frame==tostring(self.frame) and input[kind],"秘境进度与当前配置不符")
            return tonumber(input[kind])
        end
        self:save()
        local result=assert(math.tointeger(show(kind,v)))
        log.inputs[cursor]={frame=tostring(self.frame),[kind]=tostring(result)}
        self:save()
        return result
    end
    return j
end
return M
