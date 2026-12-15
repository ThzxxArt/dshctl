# 更新日志

本项目遵循[语义化版本](https://semver.org/lang/zh-CN/)，
格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)。

> 说明：1.4.0 是本项目首个以开源仓库形式发布的版本，更早的内部迭代历史不再追溯。

## [1.6.7] - 2026-12-15

### 新增

- **构建失败诊断覆盖磁盘空间不足与 OOM**：`build_failure_hint` 新增识别
  `No space left on device` / `ENOSPC` 与 `signal SIGKILL` / `out of memory` /
  `Killed signal terminated`：
  - 空间不足时明确说明此场景与旧构建产物无关、`--clean-build` / `--clean` 通常无效，
    给出临时目录（`TMPDIR`，默认 `/tmp`）的 `df -h` / `df -i` / `du` 排查命令，
    以及通过 `TMPDIR=<大分区目录>` 重试的做法；
  - 进程被 SIGKILL 时提示检查内存/Swap 与 tmpfs 占用。
- **`--doctor` 新增构建临时盘检查**：读取 `TMPDIR`（默认 `/tmp`）所在文件系统的
  可用空间与剩余 inode；空间不足 2 GB、inode 不足 1000 或 `TMPDIR` 不存在时计入问题，
  避免 `/tmp` tmpfs 被占满导致编译器写临时文件失败或构建进程被 OOM 杀死。

### 修复

- **连续安装失败重复生成升级前备份**：`preupgrade_backup_if_needed` 成功后把目标 HEAD
  与备份路径写入 `~/.local/state/dsh/preupgrade.state`；目标 HEAD 相同且备份文件仍存在时
  跳过重复打包（此前每次失败重试都会再生成一份数百 MB 备份）。备份文件被删除后仍会重新
  打包，需要额外备份时可使用 `--data-backup`。

### 文档

- 排障手册、使用手册与中英文 README 补充构建时 `/tmp` 满（ENOSPC）和内存不足（SIGKILL）
  的排查与 `TMPDIR` 切换方法，以及升级前备份去重说明。

### 测试

- 新增 `tests/test_build_diagnostics.sh`（33 个断言）：ENOSPC / SIGKILL / MISSING_EXPORT /
  通用构建失败指引，`--doctor` 构建临时盘空间、inode、缺失 TMPDIR 分支，以及升级前备份
  首次生成、同 HEAD 去重、切换 HEAD 重打、备份被删重打。

## [1.6.6] - 2026-12-14

### 新增

- **安装/升级前的插件兼容性预检**：`--install` 在切换到目标源码版本后，读取目标
  dsh 的 `package.json` 版本，逐个检查各 profile 已启用的 bundle 是否兼容。判定规则与
  dsh 启动门禁一致：插件声明了 `engines.dsh` 时由它单独决定，否则回退
  `@deepseek-ai/dsh` / `@deepseek-ai/dsh-*` 的 `peerDependencies`；预发布版本参与比较。
  不兼容时在安装前列出「插件@版本（要求: 范围）」以及受影响的 profile 数，并提示升级
  插件或等待兼容版本。**只提醒、不阻断**，`--dry-run` 行为不变。
- 预检覆盖所有 profile（不只 `web`），跳过 `@deepseek-ai/*` 官方 bundle 与未安装的
  bundle；semver 优先取自目标源码依赖，其次使用 Node 自带 npm 的副本，两者都不可用时
  明确提示「无法判定」，不猜结论。
- 版本豁免按精确 dsh 版本生效：预检会读取 profile 的 `compatibility.json`，已对目标版本
  豁免的插件不计入跳过；未豁免的会提示升级后需重新授予（`--plugin-allow`）。

### 测试

- 新增 `tests/test_plugin_preflight.sh`（27 个断言）：目标版本读取、engines.dsh /
  peerDependencies / 非法声明 / 多 profile 计数、精确版本豁免、全部兼容、无 profile、
  无版本、只提醒不阻断，以及主流程接线顺序。

## [1.6.5] - 2026-11-24

### 新增

- **`--plugin-registry URL`（别名 `--registry URL` / `--registry=URL`）**：为
  `--plugin-add` / `--plugin-update` / `--plugin-repair` 指定本次操作的 npm 注册表，
  透传为 `dsh plugin ... --registry=URL`。用于镜像同步滞后或需要临时走官方源的场景，
  只影响本次进程，不写入 profile 配置。`--plugin-repair` 仅把注册表传给 `install`
  步骤，`clean --lockfile` 保持原样。
- 注册表 URL 做基础校验：仅接受 http(s)、拒绝空白 / 查询串 / 片段，自动去除末尾斜杠；
  用于其他插件命令或安装模式时直接报错。

### 修复

- **`--npm-mirror` 对 pnpm 不生效**：此前只导出 `npm_config_registry`，而 pnpm 11
  读取的是 `pnpm_config_registry`（实测 `npm_config_registry` 不会改变 pnpm 的
  registry 解析）。现在两者同时导出，镜像在 pnpm 侧真正生效。

### 文档

- 帮助、`docs/usage.md`、README 中英文补充插件注册表用法与边界。

## [1.6.4] - 2026-11-20

### 修复

- **安装完成提示的过时说明**：`@next` 临时体验一行原附带「npm 的 `latest` 标签落后于仓库线」。
  上游 npm 已把 `latest` 指向最新 rc（本次核查为 `0.2.2-rc.5`），该说法不再成立。现改为与标签
  状态无关的「免本地构建，用 npm 发布版」，避免上游发版节奏变化后提示再次失真。

## [1.6.3] - 2026-11-12

### 新增

- **URL 规格安装提示**：`--plugin-add` 接受 http(s) 的 `.tgz` / `.tar.gz`（例如 GitHub
  Release 里的 npm tarball；此前已可透传，但没有文档与诊断）。安装失败时按 URL 形态给出
  可操作提示：`.zip`、GitHub “Source code” 源码归档（`archive/` / `tarball/`）、release 中
  非 tarball 资产，以及 `.tgz` 下载失败（私有仓库凭据 / 未声明 `dsh.bundle`）。
- **URL 依赖升级提示**：以 URL 安装的插件会被 pnpm 锁定到该地址。安装成功后提示
  `--plugin-update` 不会替换它；`--plugin-update` 执行前扫描 profile 依赖，列出 URL 依赖
  并说明升级方式。

### 文档

- `--plugin-add` 帮助与示例补充 GitHub Release `.tgz` 写法；`docs/usage.md` 新增
  「从 GitHub Release 安装」小节，说明 npm pack 布局、`dsh.bundle` 要求、与 `github:`
  源码安装的区别及构建授权差异；README 中英文同步。

### 测试

- 新增 `tests/test_plugin_url_specs.sh`（21 个断言）：URL 规格透传、成功后锁定提示、
  `.zip` / 源码归档 / 无扩展名 URL 的失败提示、`--plugin-update` 的 URL 依赖检测与
  普通版本范围依赖不误报。

## [1.6.2] - 2026-10-28

### 修复

- **`--upgrade-check` 跨发布阶段误报升级**：上游同时存在 `dsh-v0.2.1-rc.4` 与
  `dsh-v0.2.2-alpha.2` 时，旧实现把所有 tag 混在一起取「最新」，于是 0.2.1-rc.3 的用户
  会被推荐安装下一版本线的 alpha（`0.2.2-alpha.2`），看起来像「rc 已经过期」。现在按
  stable / rc / alpha 通道分别列出最新 tag，结论只在本地通道的晋级阶梯内比较。

### 新增

- **发布通道归类与晋级阶梯**：`version_channel` 按预发布后缀归类为 stable / rc / alpha /
  other；`channel_ladder` 定义晋级方向——stable 只比 stable，rc 比 rc/stable，alpha 比
  alpha/rc/stable，beta/dev 等 other 不设限。同一版本线的 alpha → rc → stable 属正常晋级，
  不会被当成「跨通道」拦掉；rc 用户也不会再被推荐下一版本线的 alpha。
- **`--channel auto|stable|rc|alpha|any`**：配合 `--upgrade-check` 指定比较通道；
  `auto`（默认）跟随本地版本所在通道，`any` 保留旧的「全通道最新」视角。该选项仅能与
  `--upgrade-check` 一起使用，非法取值在参数校验阶段拒绝。
- **`--upgrade-check` 输出增强**：新增「上游通道」（各通道最新 tag，无则显示「无」）、
  「比较通道」（当前通道与比较范围）、「升级」（可直接复制的 `--install --ref` 命令）与
  「跨通道参考」（其它通道还有更新时提示，避免误以为已是最新）。
- **上游 tag 缓存**：一次 `git ls-remote` 供通道统计与 master 比较复用，避免按通道重复联网。
- 新增 `tests/test_upgrade_channels.sh`（54 个断言）：覆盖通道归类、晋级阶梯、通道内取最新、
  跨版本线不误推、`--channel` 四种取值、无正式版、两位数序号与非法用法；
  `tests/test_version_compare.sh` 同步更新为通道化输出断言。

### 变更

- `--upgrade-check` 输出格式调整：原「上游最新tag / 结论：本地不低于上游最新 tag」两行
  拆分为「上游通道 / 比较通道 / 结论 / 升级 / 跨通道参考」，便于区分版本线与通道。

## [1.6.1] - 2026-10-24

### 修复

- **Node 版本校验与实际要求脱节**：`node_ok` 只检查引导下界（22.19+ / 24+），而上游 `master`
  自 2026-10-15 起已把 `engines.node` 抬到 `>=24.9.0`。脚本仍以「已满足要求」放行
  Node 22.19～24.8 的机器，用户会带着不满足声明的运行时去 `pnpm install`，等到构建或运行期
  才暴露问题。现在获取源码后，按 `package.json → engines.node` 的实际声明再校验一次。

### 新增

- `node_ver_pad` / `node_spec_ok` / `node_range_satisfied`：内置 npm range 判定，支持
  `>=` `>` `<=` `<` `=` `^` `~`、`||` 多分支、逗号复合约束、两段版本与 `*` 通配；
  无法解析的写法标记为「未校验」，不再静默放行。
- `repo_node_engines`：读取源码 `engines.node`，兼容字符串与数组两种写法。
- `check_repo_node_engines`：克隆/更新后输出判定结果；不满足时给出当前版本、要求原文、
  升级命令，以及「固定到要求更低的 tag」的退路。**只告警不阻断**，与 git 版本检查策略一致。
- `--dry-run` 与 `--doctor` 增加「源码要求」一行：前者展示 `engines.node` 原文，
  后者显示满足、不满足或写法无法解析。
- 新增 `tests/test_node_engines.sh`（69 个断言）：覆盖 range 解析、engines 读取、
  告警/成功/无法解析三种结论，以及 dry-run 展示与主流程接线顺序。

### 变更

- `ensure_node` 措辞改为「满足引导要求」，并说明源码的实际要求稍后校验；`--doctor` 的
  Node 行同步标注「引导要求」，不再暗示已按源码要求完成校验。

## [1.6.0] - 2026-10-22

### 新增

- **网关心跳参数的命令化管理**：新增 `--gateway-heartbeat`（查看）、`--gateway-heartbeat-set MS`
  （设置）、`--gateway-heartbeat-reset`（移除）三条命令，直接维护 profile 的 `cordis.patch.yml`
  中 `typert-gateway` 条目的 `websocketHeartbeatIntervalMs`，免去手工编辑 YAML。此前 v1.5.2
  的接入手册只教「手改配置文件」，跨公网或经反向代理部署的用户得自己动文件才能缓解断连。
- **幂等的 YAML 定点读写**：新增 `patch_read_key` / `patch_set_key` / `patch_delete_key`，
  按 `id` 定位条目、只匹配 `config:` 的直接子键——文件为 `[]` 时追加条目；条目已存在但无该键时
  插入现有 `config:` 段末；键已存在时原地替换单行（不产生重复行）；嵌套层里的同名字段不会误伤；
  `config:` 写成内联 `{...}` 时明确报错拒绝改写。写入前自动备份
  `cordis.patch.yml.bak.<时间戳>`，保留最近 3 份；查看命令同时给出「容忍窗口 = 2 × 间隔」。
- **接入手册第 9 节「调大 WebSocket 心跳窗口」**：说明 dsh 的心跳机制（默认 2 秒 Ping，
  连续 2 个周期无响应即 `terminate()`，容忍窗口仅约 4 秒）、取值参考与重启生效，并附
  「各类断连现象的责任分工」表，把服务端心跳、反向代理、NAT 与浏览器重连行为区分开。
- 新增 `tests/test_gateway_heartbeat.sh`（37 个断言），覆盖首次写入、重复设置替换、
  保留其他键与条目、嵌套同名字段不误伤、边界值 1 / 2147483647、非法值拒绝、重置、选项互斥与缺值。

### 变更

- **反向代理模板拆分长连接路径**：站点配置新增 `location = /api/remote.mux`（WebSocket）与
  `location = /plugins/events`（SSE 事件流），两条路径显式关闭 `proxy_buffering` 与 `gzip`，
  并启用 `proxy_socket_keepalive on`（nginx ≥ 1.15.6）——此前长连接与普通页面共用 `location /`，
  给页面加规则会连带影响长连接；SSE 被 gzip 缓冲还会攒帧。
- **第 2 节新增第 8 条硬性要求**：长连接会被 dsh 自身心跳终结，反向代理只能减少触发、无法阻止。
- **验证清单新增第 ⑦ 条**：以 `/api/remote.mux` 的 WebSocket 关闭码判定归属，`1006` 且约 4 秒
  一次指向心跳窗口不足。
- 排障手册新增「通过域名访问 Web UI 用一会儿就断开、过几秒又自动重连」条目；
  `docs/usage.md` 对外地址一节与 `README.md` 排障索引补充对应指引。

## [1.5.2] - 2026-10-18

### 新增

- **反向代理接入手册** `docs/reverse-proxy.md`：实测确认三类互不相同的故障源——
  dsh 的启动 token（首次访问必须带 `?token=`，反代参数无法关闭）、dsh 的 Host 栅栏
  （`--trusted-host` 只放行、不认证）、反代自身的 basic auth 与 CSP 响应头
  （会拦下 `/manifest.webmanifest` 等免鉴权静态资源，并拦截前端所需的内联字体与 `eval`）。
  含可直接套用的完整 nginx 模板（basic auth 放行 / WebSocket 升级 / 后端故障页）、
  `add_header` 的追加与继承语义、最小可用 CSP、六条 curl 验证清单与控制台现象对照表。
- 同一手册另补两项反代视角的实测结论：**dsh 自身不设防的路径**——`/plugins/events` 与
  `/plugins/*` 免凭证返回完整插件清单与插件源码（11 条路径逐一实测），故反代认证层往往是
  唯一覆盖它的那一层；**token 与 cookie 的生命周期**——token 每次启动重新生成且会进反代
  访问日志，cookie 默认 30 天、绑定 authority、不带 `Secure`（须以 HSTS 补偿），
  并给出访问日志脱敏写法。
- 排障手册新增「反向代理访问报 dsh web authentication required」「浏览器控制台报 CSP 错误」
  两条；`--url` 条目补充反代场景说明；使用手册对外地址一节补充反代要点。

### 修复

- **systemd 模式下 `--url` / `--status` / `--doctor` 读不到服务日志**：`--logs` 早已按
  `service_mode()` 在 journald 与日志文件之间分流，但 `--url` 取访问地址、`--status` 探测
  端口、`--doctor` 的插件诊断仍各自硬编码读 `web.log`。systemd 服务的输出只进 journald
  （单元文件写死 `StandardOutput=journal`），于是 `--url` 因文件不存在直接失败，或更隐蔽地
  吐出上一次后台进程模式遗留的**已失效 token**；`--status` 丢失端口（报「由系统分配」）；
  `--doctor` 静默漏报插件加载错误。现新增 `service_log_text()` 与 `service_log_source()`
  作为「服务日志来源」的唯一所有者，三处统一经其取日志；抽出 `parse_logged_port()`
  供 `--status` 与 `detect_logged_port()` 共用；并新增 `service_log_active()`，
  在服务实际未运行时明确提示地址取自历史日志、可能已失效。
- **README 安全说明的事实错误**：原称 Web UI「无登录鉴权」，实际 dsh 有启动 token 认证门
  （首次访问须用带 `?token=` 的完整地址）。现改为「有 token 认证门，但监听端口本身不受保护」，
  并明确经反代暴露时建议在反代再加一道认证。中英文同步。

## [1.5.1] - 2026-10-17

核对 DeepSeek Harness 0.2.1 候选版（`dsh-v0.2.1-rc.1` / `dsh-v0.2.1-rc.2`）。
结论：脚本依赖的上游接口面（`dsh web` 参数、`dsh plugin` 子命令与豁免命令、profile 目录结构、
兼容门禁、Node/pnpm 版本要求、构建脚本、会话格式）自 `0.2.1-alpha.4` 起**无变化**，
本次无需兼容性改造；`rc.1` 相对 `alpha.5` 仅改动各 `package.json` 的版本号。

### 修复

- **`--upgrade-check` 漏报同 `X.Y.Z` 内的预发布升级**：`version_ge` 原先只比较前三个数字段、
  忽略预发布后缀，会把 `0.2.1-alpha.5` 判成「不低于上游最新 tag」（上游为 `0.2.1-rc.2`）。
  现按 semver 2.0.0 预发布优先级比较：数字段相同后，正式版 > 预发布版；两者都带预发布时
  逐段比较——数字标识符按数值（忽略前导零）、数字标识符 < 非数字标识符、非数字标识符按
  ASCII 顺序（`LC_ALL=C` 固定，不受语言环境影响），公共前缀相同时标识符多者更大。
- **上游 tag 定序统一到同一实现**：`latest_upstream_tag` 原先依赖 `sort -V`，而 GNU 与 BSD
  （macOS）的 `-V` 语义不同——BSD 把预发布后缀当字符串比较，`alpha.10` 会排在 `alpha.9` 之前，
  使 `--upgrade-check` 与构建失败指引在 macOS 上可能锁定过旧的 tag。现改为复用 `version_ge`
  取最大值，版本定序只有一个归属实现。新增 `tests/test_version_compare.sh` 覆盖定序表与
  `--upgrade-check` 结论行（stub git，不触网）。

### 变更

- 「临时体验」提示由 `npx @deepseek-ai/dsh web` 改为 `npx @deepseek-ai/dsh@next web`：
  npm 的 `latest` 标签仍停在 `0.2.0-rc.2`，0.2.1 候选线挂在 `next` 上。
- 首次使用步骤补充账号登录路径：仅本机 HTTP 访问时（dsh 0.2.1+）可在「设置 → 账号」登录
  DeepSeek 账号而无需 API Key；经 `--web-lan` / `--public-url` / `--tls-cert` / `--trusted-host`
  暴露的部署仍须使用 API Key（上游只接受回环 HTTP 作为登录回调 origin）。README（中/英）同步。
- 插件变更后的重启说明放宽：dsh 0.2.1+ 支持依赖同步与热重载，dshctl 仍会重启服务以确保生效。

## [1.5.0] - 2026-10-16

适配 DeepSeek Harness 0.2.1（当前最新 `dsh-v0.2.1-alpha.4`），并新增 Web 对外访问能力。

### 修复（破坏性变更适配）

- **`--web-lan` 重写以适配 dsh 0.2.1**：0.2.1-alpha.2 起上游 webserver 拒绝
  `0.0.0.0` 等通配地址（加载即报错，导致 Web 启动失败）。现在按版本分流：
  0.2.1-alpha.2+ 自动绑定本机主网卡 IPv4（启动时探测，网卡变化自动重试）；
  ≤0.2.1-alpha.1（含 0.2.0）仍沿用 `0.0.0.0` 补丁方式。
- **headless 凭据语义修正**：dsh 0.2.1-alpha.3 起 headless 不再读取 GUI 保存的凭据
  （只读环境变量 / `.env`）。`--model-check` 与 `--headless-selfcheck` 不再把
  `~/.dsh/.credentials.yaml` 当作 headless 可用密钥，必要时临时注入以免自检假阴性。
- **`--port 0` 实际端口探测**：只读取本次启动新写入的日志（避免读到上一次运行的历史 URL），
  并在启动成功后记录实际端口，`--status` / `--url` 随之准确。
- **`--url` / `--doctor` 健壮性**：`--url` 取日志中最新一次启动的地址（不再被历史地址干扰）；
  `--doctor` 的一句「Web UI 可达性」按真实绑定地址与协议（含 HTTPS）探测，并绕过代理。

### 新增

- **`--host HOST`**：绑定一个具体 IPv4/IPv6 网卡地址（dsh 0.2.1+；通配地址仍兼容为局域网请求）。
- **`--public-url URL`**：反向代理对外地址（`http(s)://`，可带路径前缀）。
- **`--tls-cert FILE` / `--tls-key FILE`**：原生 HTTPS 证书链与私钥（须成对；相对路径安装时转绝对）。
- **`--port 0`**：由系统分配空闲端口，启动后从日志读取实际端口。
- 以上选项随 `--install` 写入启动器，也支持 `--start` 临时生效；`--status` / `--url` / `--doctor`
  展示局域网绑定、对外地址、HTTPS 与信任主机。

### 变更

- 插件兼容性说明更新为 0.2.1+ 优先 `engines.dsh`、未声明时回退 `peerDependencies`。
- `DSH_PNPM_FALLBACK` 默认值更新为 `11.28.5`（与上游仓库锁定版本一致）。
- `--web-lan` 不再声称「设置/模型等页面仅 loopback 可用」（0.2.1 已支持非 loopback / 反向代理访问）。

## [1.4.2] - 2026-10-12

### 新增

- `--clean-build`：安装依赖后先运行仓库自带的 `pnpm run clean`（清理 `lib/` 等构建产物）
  再强制重建。用于修复「更新源码后残留旧构建产物」导致的构建失败（隐式 `--rebuild`）。

### 变更

- 构建失败时输出针对性指引：识别 `MISSING_EXPORT` / `Build failed with` 特征，
  依次建议 `--clean-build`、`--force-update --clean-build`、`--clean`，并自动查询最新上游
  tag 供 `--ref` 锁定；其他构建失败也给出清理/重克隆建议。
- `--upgrade-check` 与构建失败指引共用 `latest_upstream_tag` 查询逻辑。

## [1.4.1] - 2026-10-02

适配 DeepSeek Harness 0.1.7+ / 0.2.0（当前最新 `dsh-v0.2.0-rc.2`），保持 ≤0.1.6 兼容。

### 新增

- **插件兼容性门禁支持**（dsh 0.2.0+）：`--plugin-exemptions` 查看 profile 的精确版本
  豁免、`--plugin-allow` 授予豁免（含风险确认，自动使用已装 dsh 版本）、`--plugin-revoke`
  撤销豁免；插件失败提示新增不兼容文案识别与豁免指引，`--doctor` 可检测启动拒载。
- `--profile` 现在可用于模型维护命令（`--model-*`）。

### 变更

- **模型配置适配 dsh 0.1.7+**：设置从 `~/.dsh/settings.yaml` 迁移到
  `~/.dsh/profiles/<profile>/cordis.patch.yml`（`llm-deepseek` 条目的 `config.baseURL`）。
  `--model-set-base` / `--install --base-url` 按版本选择写入位置；
  `--model-show` 读取 profile/home 配置并标注来源与优先级。
- `--model-fix` 支持移除 0.1.7+ 不再支持、0.2.0 会拒绝启动的 `protocol` 字段（自动备份）。
- `--data-archive-sessions` 与 `--rollback` 补充 0.2.0 会话 v4 / 配置迁移说明；
  `--typecheck` 提示 0.2.0+ 会连带构建 desktop bundle。
- `--backups-list` 纳入 `settings.yaml` / `cordis.patch.yml` 的 `.bak` 备份。

### 修复

- `installed_dsh_version` 在 node 不可用时增加纯 shell 兜底，版本检测不再依赖 node 可执行。
- 模型配置展示与实际生效来源一致（home 配置 > profile 配置 > 启动环境变量）。

### 工程

- 新增 `tests/test_model_settings.sh`、`tests/test_plugin_exemptions.sh`，测试套件增至
  8 个文件、165 个断言。

## [1.4.0] - 2026-09-18

### 新增

- **安装 / 更新**：源码克隆与更新（分支 / tag / commit，支持 `--shallow` 浅克隆）、
  Node.js 自动就绪（nvm 优先、官方二进制 tar 包兜底）、Corepack 激活仓库锁定的 pnpm、
  `pnpm install`（含 lefthook 钩子自愈）与 `pnpm run build`、`.env` 生成、
  `dsh` 启动器安装、`systemd --user` 服务、无头模式自检。
- **智能增量**：`--rebuild` 之外的场景在源码未变化时跳过 install/build；
  `--force-update` 丢弃本地修改强制更新。
- **网络适配**：本地代理端口自动探测（7890/7891/7897/1080 等）、git 按 URL 代理与
  `--proxy-scope` 控制、GitHub 镜像、npm/Node 镜像自动回退、`--no-proxy` / `--no-mirror`。
- **运维**：`--status` 状态总览、`--doctor` 环境与网络体检、
  `--start|--stop|--restart|--logs` 服务控制（systemd 与后台进程双模式）。
- **插件管理**：`--plugin-list|add|remove|update|why`（profile 级，本地路径规格自动转绝对路径）。
- **插件供应链策略**：`--plugin-policy` 审计 `minimumReleaseAge`、`--plugin-policy-set|reset`、
  `--plugin-repair` 重建 profile 锁文件，并预估违规包的自动通过时间。
- **模型维护**：`--model-show` 配置总览（脱敏）、`--model-check` 连通性自检、
  `--model-fix` 修复 `.env` 中非法的 `DEEPSEEK_BASE_URL`、`--model-set-base` 写入 `settings.yaml`。
- **数据维护**：`--data-backup|restore|archive-sessions|prune`；升级前自动备份运行数据（保留最近 3 份）。
- **版本管理**：`--rollback [REF]` 回退、`--upgrade-check` 上游对比、安装历史记录（最近 5 条）。
- **访问助手**：`--url` 打印带 token 的地址、`--web-lan` 局域网访问（patch 方式绑定 `0.0.0.0`）、
  `--trusted-host`。
- **备份管理**：`--backups-list`、`--backups-prune [N]`（默认每类保留 3 份）。
- **生命周期**：`--register` / `--unregister` 全局命令、`--uninstall` 部分卸载、
  `--purge` 完全卸载（删除前自动备份数据）。
- **安全与健壮性**：并发锁（flock / 目录锁兜底）、危险路径删除防护、`.env` 权限 600、
  日志轮转、失败行号定位、`--dry-run` 全操作预览。

### 工程化

- 初始化开源仓库：MIT 许可证、中英文 README、场景化使用文档与排障手册、贡献指南、
  行为准则、安全政策、Issue / PR 模板。
- 增加 ShellCheck 静态检查、CLI 测试套件与 GitHub Actions CI；发布工作流在打 tag 时
  自动校验版本一致性并创建 Release。

[Unreleased]: https://github.com/ThzxxArt/dshctl/compare/v1.5.2...HEAD
[1.5.2]: https://github.com/ThzxxArt/dshctl/releases/tag/v1.5.2
[1.5.1]: https://github.com/ThzxxArt/dshctl/releases/tag/v1.5.1
[1.5.0]: https://github.com/ThzxxArt/dshctl/releases/tag/v1.5.0
[1.4.2]: https://github.com/ThzxxArt/dshctl/releases/tag/v1.4.2
[1.4.1]: https://github.com/ThzxxArt/dshctl/releases/tag/v1.4.1
[1.4.0]: https://github.com/ThzxxArt/dshctl/releases/tag/v1.4.0
