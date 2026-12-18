# 粒子演出

在 Godot 中打开 [TheatreGallery.tscn](../../../../test/visual/particle_assembly_art/preview/TheatreGallery.tscn)，按 F6 启动。预览使用正式的粒子渲染路径和一段可回放的本地事件记录，不会启动 Agent 或调用工具。

| 操作 | 作用 |
| --- | --- |
| 单击底部圆点或按左右方向键 | 选择片段 |
| 拖动进度条，或按逗号、句号 | 定位时间，或按每帧 1/60 秒前后查看 |
| 空格、L | 暂停或继续、单段循环 |
| T、H、Esc | 切换主题、隐藏或显示控件、退出预览 |
| 1、2、3 | 《一根金线》《破色》《解锁时刻》 |
| 4–0，Shift + 1–0 | 第 4 至 20 段 |
| B、G、F | 《解开书线》《织光机》《开卷生光》 |

Windows 下也可以从仓库根目录运行 [PlayTheatre.ps1](../../../../test/visual/particle_assembly_art/preview/PlayTheatre.ps1)。脚本优先使用仓库内的 Godot，在独立的预览数据目录里运行。全局 WebServer 会在加载场景时读取配置。缺少 `web/.env` 时，脚本会临时复制 `web/.env.example`，正常退出后移除这份未被更改的副本。已有配置会保留。

```powershell
.\agent\test\visual\particle_assembly_art\preview\PlayTheatre.ps1
.\agent\test\visual\particle_assembly_art\preview\PlayTheatre.ps1 -Test
```

## 连续镜头

《一根金线》在 2.36 秒落珠，4.50 秒触水，6.76 秒双滴相撞，7.87 秒从液膜边缘牵线，8.95 秒入梭，14.20 秒抽出最后一根线，16.75 秒回到起跳动作。单独播放《织锦》时，3.58 秒抽回失败的线，4.68 秒开始补织。

《开卷生光》先用 4.12 秒把书脊的线拉成弦。中段沿用《一根金线》的动作和坐标，末段把线引到机械光圈。正式运行时，如果有工具在《一根金线》的织造阶段启动，画面从当前梭子的位置接入这个结尾。

## 运行时

- [Score.gd](Score.gd) 接收任务、推理、回答、工具和中断事件。原有造型与空间错视先完成各自的动作。阅读和编辑期间暂停选取新片段，已在画面中的表演缩小并让出文字区域。
- [Reel.gd](Reel.gd) 按局部秒数计算动作和接力位置。[Performer.gd](Performer.gd) 计算关节、受力、脚尖与道具坐标。[Stage.gd](Stage.gd) 在原有的粒子视口内按需绘制。水膜、粉末、拉丝和玻璃使用解析曲面与粒子轨迹，可直接跳到指定时间。
- [Tapestry.gd](Tapestry.gd) 保留至多 16 行可见记录，优先保留进行中的调用，最多同时绘制 6 枚梭子。每次调用以会话和调用 ID 配对。由于工具事件没有显式的重试关系，同一会话内同名工具的下一次调用会尝试补上最近未修复的缺口。耗时取自演出时钟。织纹不保存消息正文、参数、返回内容或文件路径。
- [Ledges.gd](Ledges.gd) 和 [Crossing.gd](Crossing.gd) 使用可见卡片的矩形、圆角和间隙。输入栏以上的区域同时约束主场景和工具轨道。卡片之间空间足够时，舞者可以踏在两张卡片之间的弦上。

## 回归检查

从仓库根目录运行粒子测试场景。无界面模式检查事件、动作和几何约束。图形模式还会逐段回读视口，检查材质实际绘制的像素。

```powershell
godot --headless --path . res://agent/test/visual/particle_assembly_art/ParticleAssemblyArtTest.tscn
godot --rendering-method gl_compatibility --path . res://agent/test/visual/particle_assembly_art/ParticleAssemblyArtTest.tscn
godot --rendering-method mobile --rendering-driver vulkan --path . res://agent/test/visual/particle_assembly_art/ParticleAssemblyArtTest.tscn
```
