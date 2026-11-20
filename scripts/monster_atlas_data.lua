-- 图鉴 ID 和片位次序关系到存档，请勿随意改名或重排。
local system = require("system_config_data")
local config = system.atlas
config.unlockLayer = system.featureUnlock.atlas
return config
