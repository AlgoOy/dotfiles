# oc / tmux-opencode

`oc` / `tmux-opencode` 是这套仓库里的可选增强模块。它们不是“只要装了 opencode 就能运行”的薄包装，而是一个 **OMO-aware** 的入口：如果你要用它，就需要先把 OMO / oh-my-openagent 的 tmux integration 配置到位。

## Contract

- `oc` / `tmux-opencode` 会在启动前检查 OMO tmux integration 是否启用
- 如果缺少支持的配置文件、缺少 `tmux` block，或者 `tmux.enabled` 不是 `true`，命令会直接退出
- `pj doctor --with-opencode` 是这条路径的严格检查入口

## Requirements

- `opencode` 已安装，并且命令在 `PATH` 中
- `tmux` 已安装
- OMO / oh-my-openagent tmux integration 已启用
- 推荐安装 `lsof` 或 `nc`，这样自动端口探测会更可靠

仓库当前会检查这些 OMO 配置文件位置：

- `.opencode/oh-my-openagent.jsonc`
- `.opencode/oh-my-openagent.json`
- `.opencode/oh-my-opencode.jsonc`
- `.opencode/oh-my-opencode.json`
- `~/.config/opencode/oh-my-openagent.jsonc`
- `~/.config/opencode/oh-my-openagent.json`
- `~/.config/opencode/oh-my-opencode.jsonc`
- `~/.config/opencode/oh-my-opencode.json`

检查顺序就是上面这个顺序：项目级 `.opencode/...` 配置优先于全局 `~/.config/opencode/...` 配置；在同名文件同时存在时，`.jsonc` 会优先于 `.json`；命中第一个存在的文件后就停止继续向后查找。

要让 `oc` 进入 ready 状态，最小要求是 OMO 配置里存在这样一个块：

```json
{
  "tmux": {
    "enabled": true
  }
}
```

如果你希望得到和你当前工作流一致的布局效果，建议直接用完整块：

```json
{
  "tmux": {
    "enabled": true,
    "layout": "main-vertical",
    "main_pane_size": 60,
    "main_pane_min_width": 120,
    "agent_pane_min_width": 40
  }
}
```

## Common usage

```bash
# Verify the full oc path first
pj doctor --with-opencode

# Start or focus the OMO-aware opencode workflow for the current project
oc

# Restart the window and relaunch opencode
oc --restart

# Pick a port explicitly
oc --port 4097

# Pass arguments through to opencode
oc -- --model gpt-5.4
```

## Notes

- 如果 `opencode` window 已存在，默认行为是 **直接聚焦**，不重复启动进程
- 如果你传入了新的 `opencode` 参数，但 window 已存在，命令会提醒你使用 `--restart`
- `tmux-opencode` 会设置 `OPENCODE_PORT`，并同时用 `--port` 把端口显式传给 `opencode`
- 运行时硬检查只要求 `tmux.enabled=true`；`layout`、`main_pane_size`、`main_pane_min_width`、`agent_pane_min_width` 仍然属于推荐的布局调优项

## Config ownership

这套仓库会检查 OMO 配置是否存在且是否启用了 tmux integration，但它**不会自动替你写入**任何 `opencode` / OMO 私有配置。配置文件仍然由用户自己维护。

如果你只想“在 tmux 里手动运行 opencode”，那是另一条更宽松的工作流；当前仓库的 `oc` 并没有把自己定义成那种薄包装，它刻意要求 OMO tmux integration 先处于 ready 状态。

`EDITOR`、`~/.config/opencode/opencode.json`、`~/.config/opencode/tui.json` 仍然是各自独立的 `opencode` 配置边界，但它们不是 `oc` readiness 的替代品。
