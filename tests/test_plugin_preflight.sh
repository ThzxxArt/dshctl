#!/usr/bin/env bash
# 安装/升级前的插件兼容性预检：目标 dsh 版本 vs profile bundle 的 engines.dsh / dsh peers
# 背景：0.3.0 起 dsh 会跳过不兼容的 profile bundle，但错误只在启动日志里出现；
#       升级前先列出会被跳过的插件，避免“升级后插件全消失”的意外。

set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
trap teardown EXIT

setup

# ---------- 抽取被测函数 ----------
extract_fn() { sed -n "/^$1() {/,/^}/p" "$DSHCTL"; }
for fn in repo_dsh_version plugin_engine_preflight; do
  fn_src="$(extract_fn "$fn")"
  assert_command "能从 dshctl.sh 抽取 $fn" test -n "$fn_src"
  eval "$fn_src"
done
assert_command "plugin_engine_preflight 已定义" declare -F plugin_engine_preflight

# 日志桩：只输出前缀，便于断言
step() { printf '\n== %s ==\n' "$*"; }
info() { printf 'INFO %s\n' "$*"; }
ok()   { printf 'OK %s\n' "$*"; }
warn() { printf 'WARN %s\n' "$*"; }

# ---------- 夹具 ----------
DSH_DIR="$TEST_HOME/target"
mkdir -p "$DSH_DIR"
printf '{"name":"@deepseek-ai/dsh","version":"0.3.0-rc.2"}\n' > "$DSH_DIR/package.json"
PROFILES_DIR="$TEST_HOME/.dsh/profiles"

make_profile() { # $1=profile 名；其余 bundle 名
  local name="$1"; shift
  local dir="$PROFILES_DIR/$name" bundle bundles=""
  mkdir -p "$dir/node_modules"
  for bundle in "$@"; do
    bundles="${bundles}${bundles:+,}\"$bundle\""
  done
  printf '{"name":"dsh-profile-%s","dsh":{"profile":{"bundles":[%s]}}}\n' "$name" "$bundles" > "$dir/package.json"
}

make_pkg() { # $1=profile $2=包名 $3=package.json 内容
  local dir="$PROFILES_DIR/$1/node_modules/$2"
  mkdir -p "$dir"
  printf '%s\n' "$3" > "$dir/package.json"
}

make_profile web @deepseek-ai/dsh-base dsh-old dsh-new dsh-peer dsh-noreq dsh-broken dsh-missing
make_pkg web dsh-old '{"name":"dsh-old","version":"1.2.3","engines":{"dsh":">=0.2.1-rc.2 <0.3.0-0"}}'
make_pkg web dsh-new '{"name":"dsh-new","version":"2.0.0","engines":{"dsh":"^0.3.0-rc.2"}}'
make_pkg web dsh-peer '{"name":"dsh-peer","version":"3.0.0","peerDependencies":{"@deepseek-ai/dsh":"^0.2.0"}}'
make_pkg web dsh-noreq '{"name":"dsh-noreq","version":"4.0.0"}'
make_pkg web dsh-broken '{"name":"dsh-broken","version":"5.0.0","engines":{"dsh":123}}'
# 另一个 profile 也启用旧插件，验证 profile 计数按“有跳过的 profile”而不是“有插件的 profile”
make_profile work dsh-work-old
make_pkg work dsh-work-old '{"name":"dsh-work-old","version":"0.9.0","engines":{"dsh":"^0.2.2-rc.5"}}'
# 没有 bundles 的 profile 不参与
make_profile empty

# 用真实 node 覆盖 lib.sh 的桩，才能解析 JSON 与 semver
REAL_NODE="$(command -v node 2>/dev/null || true)"
if [ -z "$REAL_NODE" ]; then
  printf '# 未找到 node，跳过硬编码版本比较断言\n'
  finish
fi
printf '#!/usr/bin/env bash\nexec %q "$@"\n' "$REAL_NODE" > "$FAKE_BIN/node"
chmod 0755 "$FAKE_BIN/node"

# ---------- 目标版本读取 ----------
assert_equals "$(DSH_DIR="$DSH_DIR" repo_dsh_version)" "0.3.0-rc.2" "读取目标 dsh 版本"
rm -f "$DSH_DIR/package.json"
if DSH_DIR="$DSH_DIR" repo_dsh_version >/dev/null 2>&1; then
  _fail "缺少 package.json 时读取目标版本应失败"
else
  _pass "缺少 package.json 时读取目标版本失败"
fi

# ---------- 不兼容预检 ----------
printf '{"name":"@deepseek-ai/dsh","version":"0.3.0-rc.2"}\n' > "$DSH_DIR/package.json"
out="$(plugin_engine_preflight)"
assert_equals "$?" "0" "发现不兼容插件时仍返回 0（只提醒、不阻断）"
assert_command "输出跳过标题与数量" grep -qF "会被跳过（共 4 个，涉及 2 个 profile）" <<< "$out"
assert_command "列出 engines.dsh 不兼容的插件" grep -qF "[web] dsh-old@1.2.3（engines.dsh: >=0.2.1-rc.2 <0.3.0-0）" <<< "$out"
assert_command "按 peerDependencies 判定不兼容" grep -qF "[web] dsh-peer@3.0.0（peerDependencies: @deepseek-ai/dsh: ^0.2.0）" <<< "$out"
assert_command "非法 engines.dsh 也提示" grep -qF "[web] dsh-broken@5.0.0（engines.dsh: 非法声明）" <<< "$out"
assert_command "多处 profile 都被统计" grep -qF "[work] dsh-work-old@0.9.0（engines.dsh: ^0.2.2-rc.5）" <<< "$out"
assert_command "兼容插件不出现在告警里" bash -c '! grep -qF "dsh-new" <<< "$1"' _ "$out"
assert_command "官方 bundle 不参与检查" bash -c '! grep -qF "dsh-base" <<< "$1"' _ "$out"
assert_command "未安装的 bundle 静默跳过" bash -c '! grep -qF "dsh-missing" <<< "$1"' _ "$out"
assert_command "提示升级与豁免路径" grep -qF "dshctl --plugin-allow <包名>@<精确版本>" <<< "$out"
assert_command "明确只提醒不阻断" grep -qF "只提醒，不阻断安装" <<< "$out"

# ---------- 精确版本豁免：与 dsh 启动门禁一致，不再算作跳过 ----------
printf '{"dsh-old@1.2.3":["0.3.0-rc.2"]}\n' > "$PROFILES_DIR/web/compatibility.json"
out="$(plugin_engine_preflight)"
assert_command "已豁免插件不再出现在跳过列表" bash -c '! grep -qF "dsh-old@" <<< "$1"' _ "$out"
assert_command "跳过数量扣除已豁免插件" grep -qF "会被跳过（共 3 个" <<< "$out"
assert_command "提示已豁免数量" grep -qF "另有 1 个已按精确版本豁免" <<< "$out"
assert_command "其他不兼容插件仍被列出" grep -qF "dsh-peer@3.0.0" <<< "$out"
rm -f "$PROFILES_DIR/web/compatibility.json"

# ---------- 全部兼容 ----------
rm -rf "$PROFILES_DIR/web" "$PROFILES_DIR/work"
make_profile web dsh-new
make_pkg web dsh-new '{"name":"dsh-new","version":"2.0.0","engines":{"dsh":"^0.3.0-rc.2"}}'
out="$(plugin_engine_preflight)"
assert_command "全部兼容时输出成功结论" grep -qF "已装 profile 插件均声明兼容 dsh 0.3.0-rc.2" <<< "$out"
assert_command "成功结论包含检查数量" grep -qF "检查 1 个 bundle" <<< "$out"
assert_command "成功结论不出现跳过告警" bash -c '! grep -qF "会被跳过" <<< "$1"' _ "$out"

# ---------- 无 profile / 无版本 ----------
PROFILES_DIR="$TEST_HOME/absent"
out="$(plugin_engine_preflight)"
assert_command "无 profile 目录时提示并跳过" grep -qF "未发现 profile 目录" <<< "$out"

rm -f "$DSH_DIR/package.json"
PROFILES_DIR="$TEST_HOME/.dsh/profiles"
out="$(plugin_engine_preflight)"
assert_command "读不到目标版本时提示并跳过" grep -qF "无法读取目标 dsh 版本" <<< "$out"

# ---------- 接线：安装在拿到目标源码版本后、备份前预检 ----------
assert_command "安装主流程调用 plugin_engine_preflight" \
  grep -qxF '  plugin_engine_preflight' "$DSHCTL"
assert_command "预检位于 check_repo_node_engines 之后、preupgrade_backup_if_needed 之前" \
  awk '/^  ensure_repo$/{r=NR} /^  check_repo_node_engines$/{c=NR} /^  plugin_engine_preflight$/{p=NR} /^  preupgrade_backup_if_needed$/{b=NR} END{exit !(r && c && p && b && c > r && p > c && b > p)}' "$DSHCTL"

finish
