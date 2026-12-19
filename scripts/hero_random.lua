-- OfflineRandom。状态由业务事务保存，不修改 math.random 的全局状态。
local DOMAIN=0xffffffff
return function(seed)
    assert(type(seed)=="number" and math.tointeger(seed) and seed>0 and seed<=DOMAIN,"随机状态无效")
    local rng={state=math.tointeger(seed)}
    function rng:nextInt(bound)
        assert(math.tointeger(bound) and bound>0 and bound<=9007199254740991,"随机范围无效")
        if bound>DOMAIN then
            -- 将 64 位无符号域按 32 位拆开。模运算逐位加倍，避免 Lua 有符号整数溢出。
            local function remainder(high,low)
                local result=high%bound
                for i=31,0,-1 do result=(result*2+((low>>i)&1))%bound end
                return result
            end
            -- DOMAIN^2 = 0xfffffffe00000001，尾部拒绝量按同一个无符号域计算。
            local tail=remainder(DOMAIN-1,1)
            while true do
                local a,b=self:nextInt(DOMAIN),self:nextInt(DOMAIN)
                local distance=DOMAIN-1-a
                if distance>tail//DOMAIN or distance*DOMAIN+DOMAIN-b>tail then
                    local low=(b-a)&DOMAIN
                    return remainder(a-(b<a and 1 or 0),low)
                end
            end
        end
        local limit=DOMAIN-DOMAIN%bound
        repeat
            local x=self.state
            x=(x~(x<<13))&DOMAIN
            x=x~(x>>17)
            self.state=(x~(x<<5))&DOMAIN
        until self.state-1<limit
        return (self.state-1)%bound
    end
    return rng
end
