# 任务配置

任务策划源表为 `Datas/func/R-任务_Task.xlsx`。修改后运行：

```powershell
python Luban/gen_tasks.py
python Luban/gen_tasks.py --check
```

脚本需要 `openpyxl`，仅生成 `scripts/task_data.lua`，不重建其他游戏配置。`id` 是任务接取顺序，`code` 是存档用的稳定编号；已发布的任务不要更改或复用编号。品质引导暂不可接取时顺延，单次只持有一条任务。
