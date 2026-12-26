# 游戏配置打表流程

## 器灵和装备扩展图集

运行页 hero_spirit 与 hero_equipment_extra 单边最多 2048，帧四周各留 2 像素。首页与原画母版维持原有规格。旧排版重排时先确保 PNG 和 JSON 对应，执行 `py -3 Luban/home_atlases.py --apply`，再用 `py -3 Luban/home_atlases.py --check` 校验。工具核对逐帧像素，禁止缩放。重新生成装备时先导表，再按母版 TSV 重建和分页，最后校验。

## 五行聚灵阵

正式源表 [R-五行聚灵阵_HeroJuling.xlsx](Datas/func/R-五行聚灵阵_HeroJuling.xlsx)。在工程根执行 `py -3 Luban/gen_hero_juling.py --apply` 和 `py -3 Luban/gen_hero_juling.py --check`。五行表 perLevel 为每阶增加的万分点，阵法表 ticks 为产出一套材料的结算次数。灵根表 level 为当前等级，qi 为升级至下一级的消耗。首次导入或对照使用含 game_julingzhen.json、game_linggen.json 的修仙导出目录，日常导表不依赖该目录。

## 羽翼

正式数据源为 [R-羽翼_HeroWing.xlsx](Datas/func/R-羽翼_HeroWing.xlsx)。在工程根执行 `py -3 Luban/gen_hero_wing.py --apply`，再执行 `py -3 Luban/gen_hero_wing.py --check`。核对首次导入的基表和补丁可在检查时加 `--compare E:/yx-local/creator-client/assets/resources`。日常导表无需参考工程。导出 27 套名录和按阶延迟读取的 21 个分片。阶内等级仅展示，存档主键为累计等级。满级行不消耗材料。表中 arenaUp 和 arenaDown 均为万分点，仅供擂台结算。

激活按外观表 stage 升序，0 阶首套默认激活。sourceId 用于追溯持有属性，造型编号按封神自身 id 读取。进阶时按新阶同时激活全部达标外观，不消耗专属道具，不生成星级表。功课 6011 的条件与奖励见 HeroProgress，界面入口维护在 HeroDaily。

缩略图打包使用 `node tools/pack_wing_icons.cjs`，需要 Node 可解析 @napi-rs/canvas。由已选的 27 张动画预览帧生成共用图集与首页安全显示尺寸。调整数值无需重新打图。

## 统一属性与战斗参数

`Datas/func/R-统一属性_HeroStats.xlsx` 由独立入口 `gen_hero_stats.py` 维护。与即时制养成表分开生成。命令在工程根目录执行。

```powershell
py -3 Luban/gen_hero_stats.py --check --compare E:/yx-local/creator-client/assets/resources
py -3 Luban/gen_hero_stats.py --apply
py -3 Luban/gen_hero_stats.py --check
```

首行还会检查源包版本及所选字段。日常打表只需后两行，读取 Excel 并生成 `scripts/hero_stats_config.lua`。已有源表严禁用导入覆盖。`--import-from <resources>` 仅在首次建表时使用。版本页记录六个包的 SHA-256。职业、角色只投影属性链需要的字段。分组顺序按 stage，组内来源、rule 及模板 atrs 按 JSON 数组原顺序。属性主键用 key，正编号可反查，0 号辅助项只能按 key 查询。

角色模板直接赋值，字典 def 保留供查询。战斗合并用 `hero_attributes.role(roleId, sources, true)`，按来源传入带 type、arg、up、scale、res 的数组。第三参开启分组明细。面板用 `hero_attributes.get(panel, key, arg)` 取值，战力用 `hero_power.calculate(panel)`。旧装备和旧战力没有接入此链。

弹道击回按 gBullet.id 查 bullets，流血按 gSkillBuff.id 查 bleeds。流血保留原始 time、bleed 数组，打表限制为现配的攻击分支和转伤害分支。动态筛选由 Buff 调用方传入。

## 统一战斗资源

`Datas/func/R-战斗资源_HeroResources.xlsx` 使用相同入口参数。

```powershell
py -3 Luban/gen_hero_resources.py --apply
py -3 Luban/gen_hero_resources.py --check --compare E:/yx-local/creator-client/assets/resources
```

物品页投影 tItem 的编号、名称键、类型、品质、堆叠、ownnum 和中文名。未找到译文的名称保持为空。按编号排序分片生成 hero_items_*.lua，经 hero_resources.item(id) 按需读。施法与历练秘典由 hero_resources_config.lua 提供。日常生成只使用 Excel，两个入口共同使用 hero_workbook.py，改写前备份到 .local/data-table-backups。

## 统一掉落

`Datas/func/R-掉落组_HeroDrops.xlsx` 分掉落组、掉落内容与版本三页。保留职业分支、冷却、重复与展示列，数量、权重、抽取次数保留原始嵌套数组。分片数组可能共享，运行时只能读取。

```powershell
py -3 Luban/gen_hero_drops.py --apply
py -3 Luban/gen_hero_drops.py --check --compare E:/yx-local/creator-client/assets/resources
```

读取用 hero_drops.group、content，固定奖励用 fixed，权重抽取用 randomized。后者按源服务跳过缺失组，业务接入前应核对所有组号。不能将未支持组转成展示奖励发放。掉落组、内容和物品各用独立编号。

### 初始角色、特殊掉落与进度

| 源表（Datas/func） | 生成入口 | 运行时用途 |
|---|---|---|
| R-初始角色_HeroOrigin.xlsx | gen_hero_origin.py | 角色种子、升级经验和称号限制。hero_origin.panel 先扣除快照中的初始装备与称号，再合并当前来源。 |
| R-特殊奖励_HeroSpecial.xlsx | gen_hero_special.py | 符文整卡映射、威能、词条及候选组。按主键分片。 |
| R-进度结算_HeroProgress.xlsx | gen_hero_progress.py | 事件、领取条件、触发保底、消耗和跨日计数。开放状态由业务传入，无默认解锁。 |

三个入口与前面一致，首次导入后保留 Excel，日常只改 Excel。按修改范围运行对应命令，例如

```powershell
py -3 Luban/gen_hero_origin.py --check --compare E:/yx-local/creator-client/assets/resources
py -3 Luban/gen_hero_special.py --check --compare E:/yx-local/creator-client/assets/resources
py -3 Luban/gen_hero_progress.py --check --compare E:/yx-local/creator-client/assets/resources
```

核实源表变更后以同名脚本加 `--apply` 重新生成。正式角色页使用统一属性表的 nameCN、type、viewType、isView 和 skillAtrType。更新后同时检查各分页、单位、长数字与原始面板。调试核对页保留原始点数，不将格式化值回写到数值层。

## 既有配置

策划源表在 `Luban/Datas/`。常规游戏配置由 `gen_data.py` 生成 `scripts/data.lua`；任务表由现有 `gen_tasks.py` 单独生成 `scripts/task_data.lua`，不要用旧工程的任务表替换本工程任务表。

```powershell
py -3 Luban/gen_data.py --check
py -3 Luban/gen_system_config.py --check
py -3 Luban/gen_tasks.py --check
```

修改源表后，先执行 `gen_data.py --check` 查看差异并核对；确认差异均为预期后，运行 `py -3 Luban/gen_data.py --apply --allow-change`，再运行上述三项检查。生成前自动进行外键和配置合法性校验，缺表时报错；原 `data.lua` 备份到 `.local/data-table-backups/`。生成器保留 `data.lua` 中原有的长注释块，无法确定保留位置时停止写入。

扩展系统源表为 `func/X-扩展系统_SystemConfig.xlsx`，按工作表区分功能解锁、转盘权重、主线强度、试炼、图鉴、进化、宠物、技能规则、流派、离线收益和排行榜。标量填写数值；对象和数组按单元格原有 JSON 格式填写。图鉴 ID、碎片位置和宠物 ID 涉及存档，不能随意更改或重排。

兑换开放条件与允许品质、流派前期权重规则、转盘拨针音效保存在 `func/B-补充配置_Additional.xlsx`；它与扩展系统表共同生成 `system_config_data.lua`。兑换每种品质的具体消耗及奖励仍以品质表为准。

变更扩展表后先核对具体表格差异，再运行 `py -3 Luban/gen_system_config.py --apply --allow-change`；若调整试炼或自动合成开放层，还需运行 `py -3 Luban/gen_data.py --apply --allow-change`。调整图鉴或进化开放层时，须同步核对任务表中 `MAIN_024` 或 `MAIN_038` 的目标及说明，再运行 `py -3 Luban/gen_tasks.py`。最后运行上面的三项 `--check`。扩展配置的旧 Lua 也会备份到 `.local/data-table-backups/`。

功能解锁页是图鉴、宠物、进化、排行榜、试炼和自动合成的开放层唯一生效来源。原模式表中的试炼 `unlockLayer` 和 Config 表中的 `autoSynthUnlockLayer` 保留原值供历史追溯，但生成 `data.lua` 时以功能解锁页为准；不要再修改这两个旧字段。单只宠物的激活层仍在宠物配置对应行。任务表是独立的任务顺序与奖励来源，不等同于功能开放表。

技能槽、宝石槽、品质和速度档位的开放条件属于对应子系统，仍分别维护在 Config 的 `skillSlotUnlockLayers`、宝石配置表、品质规则表和加速规则表；它们没有被复制到功能解锁页。

转盘奖励数值仍在 Config 的 `crazyTime.slots` 中；扩展表“转盘权重”页的 `slot:1` 至 `slot:32` 分别控制对应格位的相对权重，所有值为 1 即当前的等概率，右侧显示每格概率。主线批量转盘仍一次抽取后乘次数，试炼仍逐次抽取。修改奖励或权重后分别运行对应生成器，不必维持旧版固定的格位奖励总和。

资源、道具、类型分别在 `base/Z-资源_Asset.xlsx`、`base/D-道具表_Item.xlsx`、`base/L-类型定义_TypeDefine.xlsx`。`func/P-配置_Config.xlsx` 中 `petUpgrade` 行的 JSON 配置宠物升级材料 ID、击杀掉率、每次掉落量、最高等级和消耗曲线；所有宠物共用。修改资源路径需确保资源已存在。

`schema_def.py` 是表结构定义；增减字段后运行 `py -3 Luban/gen_define.py` 更新 `define.xml`。此流程需要 Python 和 openpyxl。旧工程的初始化脚本及硬编码本机路径的一键脚本没有直接迁入，以免误覆盖当前源表或引用其他工程。

本机可选的 Luban 原生交叉校验（产物仅写入 `.local`）：

```powershell
dotnet D:\CodeProjects\rouge\Tools\Luban\Luban.dll -t lua -d lua --conf Luban\luban.conf -x "outputDataDir=$PWD\.local\luban-native"
```
