-- 自动构筑配置由扩展系统源表生成。
local M = {list = require("system_config_data").builds, byId = {}}
for _, build in ipairs(M.list) do M.byId[build.id] = build end
return M
