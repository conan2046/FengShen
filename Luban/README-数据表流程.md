# 游戏配置打表流程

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
