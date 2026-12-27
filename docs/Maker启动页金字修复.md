# Maker 启动页金字尺寸修复

## 项目内实现（2026-12-27）

1. Maker 启动阶段使用固定路径 `assets/Textures/LogoLarge.png`。这里放一张全透明的 1 × 1 占位图，保留平台原有蓝条、百分比、文案和重试流程。删除该文件会引起缺图，换回金字可能再次缩成小图。
2. 原金字和原资源标识一起移至 `assets/image/startup_title.png`。通过 `.project/resources.json` 的 `startup` 组预加载。原图 432 × 243，包含字形四周的透明边距。
3. 游戏接管后，`scripts/main.lua` 在检查存档时调用 `page_loading.checkingSave`，在等待征战首屏时调用 `page_loading.waitStartup`。两处由 `scripts/page_loading.lua` 的 `startupPanel` 统一绘制。720 × 1280 下图片和轨道起点均为 x = 144，宽 432，高度分别为 243 和 6。蓝色亮条往返表示正在等待。资源已缓存时仍分帧准备征战首页，完成后立即进入，不额外等待 0.3 秒。
4. 其他切页继续调用 `page_loading.wait` 或 `page_loading.config`。灵田、聚灵阵也会传入额外下载项，不能根据是否传入这些资源判断启动阶段。

## 征战首页启动性能（2026-12-27）

- 原先 `GameUI.PrepareLayer` 创建战斗测试列表时，逐项调用 `BalanceSim.GetTestScenario`。7 组构筑 × 3 档 × (1,000 + 5,000 + 10,000) 点，启动就会执行 336,000 次逐点分配。现在列表只取 `GetTestScenarioInfo` 的名称、档位和预算，查看或运行单项时再按原算法计算。老号同段打点从 845 ms 降至 11 ms。
- 原先进入首页时，切页、全量刷新和切换垃圾回收模式挤在同一帧。现在复用加载遮罩，按帧准备页面、顶部、其他面板和回收模式，去掉重复的首页与任务刷新。资源和准备步骤都完成后才挂载首页、检查引导和离线奖励、订阅战斗更新。普通切页以及 Windows、Web 的回收参数保持不变。
- 本地 Maker Windows 720 × 1280，隔离存档，使用同一新号入口，跳过真实云存档读写。基线为 Maker `930012f`。按日志从 `[page-load] wait 征战` 到 `[main] 游戏启动完成`，两次均需加载 5 个文件，单次对照约 904 ms → 362 ms。此段不含平台启动、存档校验和玩家实际网络等待。238 帧验证区间最长帧 88.4 ms → 71.9 ms。最长帧与加载耗时分别统计。
- Lua 5.4 隔离对照 63 组预设，列表顺序、预算、加点和装备一致。加载流程覆盖命中缓存、取消、失败重试、过期回调、其他宿主、普通切页和无头回退。没有改战斗数值或存档结构。
- 2,044 级、主线第 79 层的隔离老号跑 248 帧，最长 85.0 ms。另用相同测试入口依次打开、关闭藏宝阁、多宝殿、玉虚宫、藏经楼，1,170 帧最长从 173.3 ms（原第 8 帧）降至 96.3 ms。试验过延迟加载这四个界面，首次打开藏宝阁时出现过 109.3 ms 帧，最终保留原有加载方式。
- 普通秘境商店 1,590 帧点击路径，原第 8 帧 175.3 ms 的启动尖峰未再出现。改后首次完整回归在切回普通秘境、尚未点开商店时有一帧 130.3 ms（第 696 帧），当轮性能检查未通过，商店操作段最长 48 ms。同路径再测全程最长 82.8 ms，商店操作段最长 47 ms。两次交互断言均通过，100 ms 阈值未改。普通秘境停留时的偶发尖峰原因待查。手机端、平台外层启动和真实云存档未验证。

以下保留 12 月 25 日对平台首段绘制的诊断和补丁建议，供将来复核。当前项目方案无需修改引擎或缓存。

## 现象与定位

在 720 × 1280 的竖屏冷启动中，黑底蓝条宽 432 px，金字只占约 16 px。Maker 启动日志显示，第 90 帧载入 `engine-startup/loading_ui.lua`，第 94 帧完成图片下载，第 155 帧的画面仍是小图。另一轮将图片加入项目预加载组，启动 UI 仍然先于项目预加载运行。项目同名 Lua 模块的探针也未触发。

本地可读的 engine-startup 1.0.47 在 `M.Init` 创建图像时缓存宽高，`RenderLoading` 再按缓存值限制缩放。若初始化读到 16 × 16 的占位纹理，下载完成后虽能看到新图，绘制矩形仍沿用旧尺寸。另外 `GetLogoMaxWidth()` 和 `GetBarWidth()` 使用不同上限，即使缓存命中也不能保证等宽。当前实跑用的启动入口以 `119ad847.lua` 结尾，具体行号和实现需以 Maker 当前源码为准。

## 历史方案，供 Maker 启动包维护方参考

1. 在启动包的 `engine-startup/loading_ui.lua` 中保留初始化时创建图像、退出时释放图像的逻辑。移除仅供该标志使用的 `logoW, logoH` 缓存及初始化时的尺寸读取。
2. 在 `RenderLoading` 前放入以下函数，替换原先的 `GetLogoMaxWidth`。每帧查询同一图像句柄，未就绪只跳过标志，蓝条和进度文字继续绘制。若当前引擎能直接判断纹理就绪状态，优先用该状态替代 16 × 16 的占位判断。
3. 在 `RenderLoading` 算出 `barX, barY, barW` 后，用 `DrawLoadingLogo(vg, logoImg, barX, barY, barW, a)` 替换原标志绘制块。使用整条轨道宽度，保留现有淡入淡出、进度回调和重试逻辑。共享启动包如服务多款游戏，应将此等宽策略限制在选择该布局的项目中。

```lua
local function DrawLoadingLogo(vg, image, barX, barY, barW, alpha)
    if not image or image < 0 or barW <= 0 then return end
    -- DWP 可以在同一图像句柄上替换占位纹理。用当前帧的真实尺寸算比例。
    local w, h = nvgImageSize(vg, image)
    if not w or not h or w <= 0 or h <= 0 or (w == 16 and h == 16) then
        return
    end
    -- barW 已经是逻辑宽度。图像宽高只用于取比例，无需再乘除 DPR。
    local height = barW * h / w
    local y = barY - 6 - height
    local paint = nvgImagePattern(vg, barX, y, barW, height, 0, image, alpha)
    nvgBeginPath(vg)
    nvgRect(vg, barX, y, barW, height)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end
```

## 验证标准

- 冷缓存时，未就绪不绘制占位图。纹理就绪后下一帧恢复金字，热缓存首帧直接按真实比例绘制。
- 720 × 1280、轨道左端 x = 144、宽 432 时，图片矩形同样从 x = 144 开始，宽 432、高 243。字形本身含透明边距。进度从 0% 变化到 100% 时宽度不变。
- 同句柄自动更新尺寸的参考实现见 `urhox-libs/UI/Core/ImageCache.lua` 的 `ImageCache.GetSize`。隔离样例中实测同句柄从 16 × 16 更新至 432 × 243。平台合入后仍需对正式启动页验收。
