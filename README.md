# developer productivity dotfiles

这是一个面向 vibe coding 时代的开发者生产力 dotfiles 仓库。它的目标不是接管你整套 shell，而是逐步沉淀一组真正能提高日常效率的命令、工作流和配置模块；当前第一个完成度最高、已经可以直接复用的模块，是围绕 `pj` / `pjp` / `oc` 展开的项目级 tmux 工作流。

## 当前你可以直接获得什么

- 从任意 git 项目目录，一条命令进入对应的 tmux session
- 在 tmux 里快速扩展 / 收缩固定 pane 布局
- 为 AI coding 场景提供一个 OMO-aware 的 `oc` 入口
- 用最小安装脚本把命令暴露到 `PATH`
- 用 doctor 命令检查依赖是否齐全
- 在不破坏现有配置的前提下，把这套工作流接进 shell 和 tmux

这不是“只做 tmux 的仓库”，而是一个会持续扩展的开发者 dotfiles 项目。tmux project workflow 只是当前第一块已经打磨到可公开复用的能力模块；后续完全可以继续加入主题、美化、shell 辅助功能和其他生产力增强。

## Requirements

核心依赖：

- `bash`
- `git`
- `tmux`
- `md5sum` 或 `md5`

可选依赖：

- `opencode`：启用 `oc` / `tmux-opencode`
- OMO / oh-my-openagent 的 tmux integration 配置：让 `oc` 进入可用状态
- `lsof` 或 `nc`：让 `tmux-opencode` 自动挑选可用端口更稳

支持目标：macOS 和 Linux。

## Quick install

```bash
git clone git@github.com:AlgoOy/dotfiles.git ~/.dotfiles
~/.dotfiles/bootstrap/install.sh --yes --activate-shell --activate-tmux
```

安装完成后，先跑一遍检查：

```bash
pj doctor
pj doctor --with-opencode
```

然后开始使用：

```bash
cd ~/Dev/code/some-project
pj
pjp
# only after pj doctor --with-opencode passes
oc
```

## Manual install

如果你只想快速试用，不想改任何 profile 文件：

```bash
git clone git@github.com:AlgoOy/dotfiles.git ~/.dotfiles
export PATH="$HOME/.dotfiles/bin:$PATH"
```

如果你使用默认安装前缀 `~/.local/bin`，也可以把下面这一行加到 `~/.tmux.conf`：

```tmux
source-file ~/.dotfiles/tmux/tmux-project.conf
```

如果你使用了自定义 `--prefix`，更稳的方式是直接运行：

```bash
~/.dotfiles/bootstrap/install.sh --yes --activate-tmux --prefix /your/custom/bin
```

这会把绝对路径绑定直接写进你的 tmux 配置，不依赖 tmux server 当前的 `PATH`。

默认情况下，安装器会同时安装短命令和长命令；但如果它检测到 `pj` / `pjp` / `oc` 已经被你系统里的其他工具占用，它会跳过这些短命令，并明确提示你改用长命令，或者在清理冲突后重新安装。

## Command surface

### Primary commands

这些是推荐日常使用的主命令：

| Command | Purpose |
| --- | --- |
| `pj` | 打开 / 进入当前项目的 tmux session |
| `pj kill` | 在 tmux 外杀掉当前项目对应的 session |
| `pj name` | 打印当前项目对应的 session 名 |
| `pj path` | 打印当前命令会绑定到的目录 |
| `pj doctor` | 检查核心依赖和可选依赖 |
| `pjp` | 在当前 tmux window 中按固定规则增加 pane |
| `pjp window` | 新建 tmux window |
| `pjp remove` | 删除当前 pane；必要时删除 window / session |
| `oc` | 在当前项目 session 里启动 OMO-aware 的 `opencode` workflow |

旧参数仍然可用：

- `pj -ng`：允许当前命令在非 git 目录里绑定当前目录
- `pj -k`：在 tmux 外杀掉当前项目对应的 session
- `pjp -w`：在当前 session 里新建一个 tmux window
- `pjp -r`：删除当前 pane；如果已经是最后一个 pane，就继续删除 window / session

### Verbose aliases

这些长命令和上面的主命令行为完全一致，只是名字更显式：

| Command | Purpose |
| --- | --- |
| `tmux-project` | 打开 / 进入当前项目的 tmux session |
| `tmux-project kill` | 在 tmux 外杀掉当前项目对应的 session |
| `tmux-project name` | 打印当前项目对应的 session 名 |
| `tmux-project path` | 打印当前命令会绑定到的目录 |
| `tmux-project doctor` | 检查核心依赖和可选依赖 |
| `tmux-project-pane` | 在当前 tmux window 中按固定规则增加 pane |
| `tmux-project-pane window` | 新建 tmux window |
| `tmux-project-pane remove` | 删除当前 pane；必要时删除 window / session |
| `tmux-opencode` | 在当前项目 session 里启动 OMO-aware 的 `opencode` workflow |

如果你更偏好显式、可读性更强的名字，可以一直使用长命令；但 README 和 quick start 会默认优先展示短命令。

## Session model

- 默认情况下，`pj` / `tmux-project` 会把当前目录解析到 **git root**
- 如果当前目录不在 git 仓库内，命令会失败
- 用 `--allow-non-git` 或 `pj -ng` 可以退化为绑定当前目录
- session 名格式是：`<basename>-<hash>`

这意味着两个同名目录只要路径不同，就不会撞 session 名。

## Pane model

`pjp` / `tmux-project-pane` 的布局规则保持克制：

- 1 pane → 2 panes：左右分栏
- 2 panes → 3 panes：左大右上下
- 3 panes → 4 panes：平铺
- 4 panes：封顶，不再继续加 pane

`remove` 会反向收缩；如果当前 window 只剩一个 pane，就关闭 window；如果整个 session 也只剩这一个 window，就关闭 session。

## Optional OMO-aware opencode workflow

`oc` / `tmux-opencode` 是可选增强，不会影响核心 tmux project workflow；但它们不再只是“在 tmux 里执行 opencode”的薄封装，而是把自己定义成 **依赖 OMO tmux integration 已启用** 的入口。

- 它会复用和 `pj` / `tmux-project` 一样的项目路径与 session 命名逻辑
- 它会在项目 session 中使用一个默认叫 `opencode` 的 window
- 如果 window 已存在，默认只聚焦，不重复启动
- 想重新拉起 `opencode`，用 `oc --restart` 或 `tmux-opencode --restart`
- 如果 OMO tmux integration 没有配置好，`oc` 会直接报错并给出配置提示

在运行 `oc` 之前，请先把 OMO tmux integration 配到可检查的配置文件里，并确保 `pj doctor --with-opencode` 通过。仓库当前会检查这些位置：

- `.opencode/oh-my-openagent.jsonc`
- `.opencode/oh-my-openagent.json`
- `.opencode/oh-my-opencode.jsonc`
- `.opencode/oh-my-opencode.json`
- `~/.config/opencode/oh-my-openagent.jsonc`
- `~/.config/opencode/oh-my-openagent.json`
- `~/.config/opencode/oh-my-opencode.jsonc`
- `~/.config/opencode/oh-my-opencode.json`

检查顺序就是上面这个顺序：项目级 `.opencode/...` 配置优先于全局 `~/.config/opencode/...` 配置；在同名文件同时存在时，`.jsonc` 会优先于 `.json`；命中第一个存在的文件后就停止继续向后查找。

一个可直接复用的最小块如下：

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

更细的说明见 `docs/opencode.md`。

## Testing

本仓库提供了一个最小 smoke test，覆盖安装器 dry-run、`pj doctor`、`pj doctor --with-opencode` 以及 `oc` 的 OMO readiness 契约。

本地运行：

```bash
/bin/bash tests/smoke.sh
```

GitHub Actions 也会在 Ubuntu 和 macOS 上执行同一条命令，其中 macOS runner 还会顺带覆盖系统自带 Bash 3.2 这条兼容路径。

## Shell activation note

正常使用这套仓库时，你只需要让 `bin/` 里的命令进入 `PATH`。`shell/init.sh` 是仓库内部的 Bash 装配文件，主要给命令入口和开发测试使用，不是推荐给 zsh 直接 `source` 的公共接口。

## Repo layout

```text
bin/        Public commands added to PATH
bootstrap/  Installer and doctor wrappers
docs/       Optional workflow docs
shell/      Shared bash implementation
tmux/       Optional tmux snippet and bindings
```

## Non-goals

这版仓库暂时 **不会** 做这些事情：

- 接管完整的 `~/.zshrc`
- 提供完整 tmux 主题 / TPM 插件栈
- 管理你的 prompt、alias、secret、editor 全家桶
- 假设 `oc` 不需要 OMO 配置就能提供完整的 OMO tmux integration 行为

目标是先把最核心的项目工作流打磨到可以直接复用，再逐步向更完整的 dotfiles 演进。
