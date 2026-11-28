# cc-account

在多个 **Claude 官方账号**（claude.ai Pro / Max 订阅）之间切换 Claude Code 的登录。

- 登录走官方 `claude auth login`：出链接 → 浏览器授权 → 粘贴 code，和平时登录完全一样。
- 切换只换"登录"本身；聊天历史、项目、设置、memory、MCP、插件所有账号共用，不受影响。
- `cc list` 显示每个账号的套餐、登录有效期和剩余额度（进度条）。
- 网络请求（登录、额度查询）走 Claude Code `settings.json` 里配置的代理；配置了代理但连不上时拒绝执行，不会退回直连。

版本 1.1.0 · 只依赖 Python 3.9+ 标准库 · Linux + bash · [MIT License](LICENSE)

---

## 安装

### 前提

- Python 3.9+（`python3`）
- Claude Code，`claude` 在 PATH 上（或用 `CC_ACCOUNT_CLAUDE` 指定）
- 用 claude.ai 账号登录 Claude Code（不是 API key / Console 账号）
- 可选：`CLAUDE_CONFIG_DIR`。不设置时使用默认的 `~/.claude` 和 `~/.claude.json`
- 可选：在 `settings.json` 的 `env` 里配置 `HTTPS_PROXY` / `HTTP_PROXY`，`cc` 的网络请求会走它（见下文"代理"）

### 步骤

```bash
git clone https://github.com/JianrongYan/cc-account.git
cd cc-account
./install.sh          # 可重复执行
source ~/.bashrc      # 或新开一个终端
cc version            # 检查：显示版本、配置目录、快照目录、代理
```

`install.sh` 做两件事：

1. 把 `bin/cc-account` 链接到 `~/.local/bin/cc-account`（用 `--bin-dir DIR` 换目录）。
2. 在 `~/.bashrc` 末尾加一段（`# >>> cc-account >>>` … `# <<< cc-account <<<`），加载 `shell/cc.sh` 里的 `cc` 函数（用 `--rc FILE` 换文件）。改之前备份为 `~/.bashrc.bak-cc-account`。

加 `--require-proxy` 会在这段里写入 `export CC_ACCOUNT_REQUIRE_PROXY=1`：没配置代理时也拒绝联网（严格模式，适合必须翻墙的环境）。

仓库目录装好后不要移动；移动了就重新执行一次 `./install.sh`。`~/.bashrc` 被重置（例如容器重建）后也重新执行一次，账号快照不受影响。

**卸载**：`./install.sh --uninstall`（参数同安装）。去掉 rc 里的那段和 `cc-account` 链接，账号快照保留。

**测试**：`tests/run.sh`。离线运行：用假的 `claude` 和临时配置目录，不碰真实登录，也不联网。

---

## 使用

### 命令

| 命令 | 作用 |
|---|---|
| `cc list` | 列出账号、套餐、登录有效期、剩余额度（● = 当前账号） |
| `cc add <邮箱>` | 官方登录一个账号并保存（当前账号会先自动保存） |
| `cc add <邮箱> --relogin` | 对已有 / 当前账号强制重新登录（刷新套餐等登录信息、重新计算有效期） |
| `cc switch <邮箱>` | 切换到已保存的账号 |
| `cc remove <邮箱>` | 删除一个账号的本地快照 |
| `cc help` | 帮助 |
| `cc version` | 版本、路径、代理 |

- 选项 `--force`：有 claude 进程在运行时仍执行；`remove` 时不确认。
- 别名：`ls` = `list`，`rm` = `remove`。
- 在脚本或非交互 shell 里用 `cc-account` 代替 `cc`（参数相同）。
- `cc` 只接管上面这些子命令；其他参数（如 `cc foo.c`）交给系统的 C 编译器；没装编译器时提示"未知命令"。

### 哪些操作需要先退出 claude

| 操作 | 需要退出所有 claude？ |
|---|---|
| `cc list` / `help` / `version` / `remove` | 不需要 |
| `cc add <当前登录的邮箱>`（只保存，不登录） | 不需要 |
| `cc add` 新账号、`--relogin`、`cc switch` | **需要**，包括后台进程：`claude daemon stop --any` |

原因：运行中的 claude 内存里拿着旧账号的 token，几小时后自动续期时，会把旧账号写回凭据文件，覆盖切换结果，还会让快照里的 refresh token 失效。`cc` 会自动检查，发现 claude 进程就列出 PID 并拒绝执行。检查是否都退出了：`pgrep -a claude`。

### 典型流程

**1. 第一次：把现在登录的账号存起来（不用重新登录，也不用退出 claude）**

```bash
cc add a@example.com      # a@example.com = 当前登录的邮箱
```

**2. 添加第二个账号**

```bash
# 先退出所有 claude（/exit），再：
claude daemon stop --any
cc add b@example.com
```

1. 自动保存当前账号的最新登录状态，并把它移开。这里不调用 logout，所以旧登录不会被作废。
2. 运行 `claude auth login --claudeai --email b@example.com`，终端出现链接。
3. 在浏览器打开链接，用 **b@example.com** 授权，复制页面上的 code，粘贴回终端。
   浏览器里已登着别的 claude.ai 账号时，建议用**无痕窗口**打开链接。
4. 核对登录进来的邮箱：
   - 一致：保存，b 成为当前账号。
   - 不一致：问你是否按实际邮箱保存；不保存就自动恢复原账号。
   - 登录失败或按 Ctrl-C 中断：自动恢复原账号。

**3. 日常切换**

```bash
# 先退出所有 claude，再：
cc switch b@example.com
claude --continue          # 或 claude --resume，历史照常接上
```

**4. 查看账号和额度**

```text
$ cc list

● a@example.com  Max 5x  当前   登录有效至 2026-12-05（还剩 7 天）  保存于 2026-11-28
    5小时       ████████████████░░░░░░░░  剩  66%   3小时31分后重置
    本周        ██████████████████░░░░░░  剩  73%   16小时31分后重置
    本周·Fable  ████████████░░░░░░░░░░░░  剩  48%   16小时31分后重置

○ b@example.com  Pro            登录有效至 2026-12-25（还剩 27 天）  保存于 2026-11-28
    5小时       ████████████████████████  剩 100%   未开始计时
    本周        ████████████████████████  剩 100%   3天15小时后重置
```

- 进度条表示**剩余**额度：绿色 > 50%，黄色 20–50%，红色 < 20%。只在终端里显示颜色；输出到管道或设置了 `NO_COLOR=1` 时为纯文本。
- 额度来自官方接口 `GET https://api.anthropic.com/api/oauth/usage`，Claude Code 自己查额度用的也是它。只读，不刷新 token。
- 非当前账号的 access token 几小时就过期，过期后显示上次查到的缓存，并注明是"x 小时前的数据"。切到该账号用一下 claude 就能刷新。

**5. 登录过期后重新登录**

`cc list` 里显示"登录已过期，需重新 cc add"时：

```bash
cc add b@example.com       # 已过期的账号直接进入登录，不再询问是否覆盖
```

**6. 删除账号**

```bash
cc remove b@example.com    # 只删本地快照；当前账号不能删，先 switch 到别的账号
```

本地删除不会作废服务器上的登录；需要的话，在 claude.ai 的设置里退出该设备。

---

## 原理

一个"登录"由两部分组成：

1. `<配置目录>/.credentials.json`：access token、refresh token、过期时间等。
2. `.claude.json` 里与账号相关的少数键：`oauthAccount`（邮箱、组织、套餐），以及几个不按账号 uuid 区分的缓存（见 `bin/cc-account` 的 `ACCOUNT_KEYS`）。

`.claude.json` 的其余内容和整个配置目录（`projects/` 历史、`settings.json`、memory、插件等）所有账号共用，`cc` 不碰。

- **switch**：先把当前登录存回它的快照，再把目标快照装回去。要先存回，是因为 refresh token 会轮换，不存回的话旧快照会失效。
- **add**：先保存并移开当前登录，再运行官方 `claude auth login`，核对邮箱后保存为快照。
- **从不调用 `claude auth logout`**：logout 会在服务器上作废旧 token；在已有登录上直接 login 也会。旧 token 一旦作废，快照就没用了。
- 写文件时先写临时文件，再原子替换。每次改 `.claude.json` 前备份一份，保留最近 20 份。
- 用文件锁防止两个 `cc` 同时运行。

### 套餐显示

`.credentials.json` 里的 `subscriptionType` 只在登录那一刻写一次，订阅升级后会过时（例如显示 pro，实际是 max）。`cc list` 改读 `oauthAccount.organizationType` 和 `organizationRateLimitTier`，这两项 Claude Code 会定期从服务器刷新。想让 Claude Code 自己的记录也更新，用 `cc add <邮箱> --relogin`。

### 登录有效期

"登录有效至"是 refresh token 的过期时间，一次登录大约 4 周。目前观察到自动续期不会延长它，到期后需要重新 `cc add`；`--relogin` 也会重新计时。

### 代理

- 代理地址取自 `settings.json` 的 `env`（`HTTPS_PROXY` / `HTTP_PROXY` 等），没有时再看 shell 环境变量。
- `cc` 调用 `claude`（`auth login`、`auth status`、`--version`）时，会显式传入这些变量，不依赖 shell 环境。
- 配置了代理时：`cc add` 在改动任何登录状态之前先检查代理端口，连不上就取消，当前登录保持不变；`cc list` 查额度也只走该代理，代理不通时不查询，显示缓存。
- 没配置代理时：默认直连；设置了 `CC_ACCOUNT_REQUIRE_PROXY=1`（或用 `./install.sh --require-proxy` 安装）则拒绝联网。
- 浏览器授权那一步在你自己的电脑上完成，走的是那台电脑自己的网络。

---

## 文件

```text
cc-account/
├── README.md          本文件
├── install.sh         安装 / 卸载
├── bin/cc-account     主程序（Python 标准库）
├── shell/cc.sh        bash 函数 cc（由 ~/.bashrc 加载）
└── tests/run.sh       离线测试
```

账号快照不在仓库里，存放在快照目录（默认是配置目录旁边的 `accounts/`）：

```text
accounts/                        700
├── <邮箱>/                      每个账号一个目录（700，文件 600）
│   ├── credentials.json         .credentials.json 的副本
│   ├── config.json              ACCOUNT_KEYS 的值 + 保存时间
│   └── usage.json               上次查到的额度（缓存）
├── .backup/claude.json.<时间>   改 .claude.json 前的备份（最近 20 份）
└── .lock                        文件锁
```

快照里是登录凭据，等同于账号密码：不要分享给别人，也不要提交到 git。

### 环境变量

| 变量 | 作用 | 默认 |
|---|---|---|
| `CLAUDE_CONFIG_DIR` | Claude Code 配置目录 | `~/.claude`（此时全局配置为 `~/.claude.json`） |
| `CC_ACCOUNTS_DIR` | 快照目录 | `$CLAUDE_CONFIG_DIR/../accounts`；未设置 `CLAUDE_CONFIG_DIR` 时为 `~/.claude-accounts` |
| `CC_ACCOUNT_CLAUDE` | `claude` 可执行文件 | PATH 上的 `claude` |
| `CC_ACCOUNT_REQUIRE_PROXY` | 设为 `1`：没配置代理时也拒绝联网 | 未设置（没配置代理就直连） |
| `NO_COLOR` | 设为任意值关闭颜色 | — |

---

## 故障排查

| 现象 | 处理 |
|---|---|
| `还有 claude 进程在运行` | 退出所有 claude 会话，执行 `claude daemon stop --any`，再用 `pgrep -a claude` 确认 |
| `… 为避免直连已取消` | 启动 `settings.json` 里配置的代理，或检查代理地址是否正确；严格模式下还需要配置代理 |
| 粘贴 code 后卡住或报网络错误 | 代理或网络问题；`cc` 已自动恢复原账号，网络恢复后再 `cc add` |
| `登录进来的还是原账号` | 浏览器里登着原账号；用无痕窗口重新 `cc add` |
| `登录已过期` | `cc add <邮箱>` 重新登录 |
| 额度显示"x 小时前的数据" | 该账号的 access token 已过期；切过去用一下 claude 就能刷新 |
| 切换后 claude 仍是旧账号 | 检查 shell 里是否设置了 `CLAUDE_CODE_OAUTH_TOKEN` 或 `ANTHROPIC_API_KEY`（`cc` 会提示），用 `unset` 去掉 |
| 出问题想回到切换前 | 快照目录 `.backup/` 里有 `.claude.json` 的备份；凭据在各账号的快照里 |
| `找不到 claude` | 把 Claude Code 加到 PATH，或设置 `CC_ACCOUNT_CLAUDE` |
| `cc: command not found` | `~/.bashrc` 被重置或仓库被移动；重新执行 `./install.sh` |

---

## 版本记录

- **1.1.0**（2026-11-28）：整理为 `bin/` + `shell/` + `install.sh` + `tests/` 结构，路径不再写死；错误输出到 stderr；
  `cc add` 登录中按 Ctrl-C 自动恢复原账号；登错账号且拒绝保存时清掉错误登录；`switch` 先检查过期再动手；
  找不到 `claude` 时在改动任何状态前报错；没配置代理时默认直连，`CC_ACCOUNT_REQUIRE_PROXY` / `--require-proxy` 开启严格模式。
- **1.0.0**（2026-11-28）：list / add / switch / remove / help / version；额度进度条；套餐按账号资料显示；
  `--relogin`；强制走 settings.json 代理。
