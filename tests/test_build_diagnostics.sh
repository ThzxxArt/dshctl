#!/usr/bin/env bash
# 构建诊断：ENOSPC / OOM 构建失败指引、--doctor 构建临时盘检查、升级前备份去重

set -uo pipefail
# shellcheck source=tests/lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
trap teardown EXIT

setup

extract_fn() { sed -n "/^$1() {/,/^}/p" "$DSHCTL"; }

# ---------- 构建失败指引：ENOSPC / SIGKILL / 原有分支 ----------
hint_src="$(extract_fn build_failure_hint)"
assert_command "能从 dshctl.sh 抽取 build_failure_hint" test -n "$hint_src"
eval "$hint_src"

warn() { printf 'WARN %s\n' "$*"; }
latest_upstream_tag() { printf 'dsh-v0.3.0-rc.2'; }

hint_run() {
  printf '%s\n' "$1" > "$TEST_HOME/build-hint.log"
  # shellcheck disable=SC2034  # 由 eval 出来的 build_failure_hint 读取
  LOG_FILE="$TEST_HOME/build-hint.log"
  build_failure_hint 2>&1
}

out="$(hint_run '/home/u/repo/native.c:164: fatal error: error writing to /tmp/ccBqscM1.s: No space left on device')"
assert_command "ENOSPC 指引指出磁盘/临时目录空间不足" grep -qF "No space left on device" <<< "$out"
assert_command "ENOSPC 指引给出临时目录排查命令" grep -qF 'df -h' <<< "$out"
assert_command "ENOSPC 指引给出 TMPDIR 切换方案" grep -qF 'TMPDIR=' <<< "$out"
assert_command "ENOSPC 指引说明 clean-build/clean 无效" grep -qF -- '--clean-build / --clean 通常无效' <<< "$out"

out="$(hint_run '== FAILED host aggregate check ==
outcome: signal SIGKILL')"
assert_command "SIGKILL 指引识别 OOM" grep -qF "SIGKILL" <<< "$out"
assert_command "SIGKILL 指引提示内存/Swap" grep -qF "内存或 Swap" <<< "$out"
assert_command "SIGKILL 指引给出 free -h" grep -qF "free -h" <<< "$out"

out="$(hint_run 'error TS2307: [MISSING_EXPORT] foo is not exported by bar')"
assert_command "MISSING_EXPORT 原指引仍保留" grep -qF "MISSING_EXPORT" <<< "$out"
assert_command "MISSING_EXPORT 指引仍建议 --clean-build" grep -qF "dshctl --install --clean-build" <<< "$out"
assert_command "MISSING_EXPORT 指引仍查询上游 tag" grep -qF "dshctl --install --ref dsh-v0.3.0-rc.2" <<< "$out"

out="$(hint_run 'some unknown build error')"
assert_command "未知错误仍给通用建议" grep -qF "彻底重克隆" <<< "$out"

# ---------- --doctor：构建临时盘（TMPDIR）空间与 inode 检查 ----------
make_stub "$FAKE_BIN/df" '#!/usr/bin/env bash
mode="$(cat "$HOME/df-mode" 2>/dev/null || echo normal)"
path="${2:-}"
if [ "${1:-}" = "-Pi" ]; then
  case "$mode" in
    low-inode) free=42 ;;
    *) free=500000 ;;
  esac
  echo "Filesystem Inodes IUsed IFree IUse% Mounted on"
  echo "tmpfs 1000000 1 $free 1% /tmp"
  exit 0
fi
if [ "${1:-}" = "-Pk" ]; then
  avail=52428800
  if [ "$mode" = "low-space" ] && [ "$path" = "$HOME/build-tmp" ]; then
    avail=1048576
  fi
  echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
  echo "tmpfs 1000000 1 $avail 1% /tmp"
  exit 0
fi
exit 1'
make_stub "$FAKE_BIN/curl" '#!/usr/bin/env bash
exit 22'

mkdir -p "$TEST_HOME/build-tmp"
OLD_TMPDIR="${TMPDIR:-}"
export TMPDIR="$TEST_HOME/build-tmp"

printf 'normal\n' > "$TEST_HOME/df-mode"
run_dshctl --doctor
assert_output_contains "构建临时盘 : ✔" "空间充足时 --doctor 显示构建临时盘正常"
assert_output_contains "inode 余量 : ✔" "inode 充足时 --doctor 显示 inode 正常"

printf 'low-space\n' > "$TEST_HOME/df-mode"
run_dshctl --doctor
assert_output_contains "构建临时盘 : ⚠" "空间不足时 --doctor 给出构建临时盘告警"
assert_output_contains "建议 ≥2 GB" "空间不足时提示建议阈值"
assert_output_contains "TMPDIR=" "告警中展示 TMPDIR 路径"

printf 'low-inode\n' > "$TEST_HOME/df-mode"
run_dshctl --doctor
assert_output_contains "inode 余量 : ⚠" "inode 不足时 --doctor 给出告警"
assert_output_contains "仅 42 个可用" "inode 告警展示剩余数量"

export TMPDIR="$TEST_HOME/no-such-tmp"
run_dshctl --doctor
assert_output_contains "TMPDIR 不存在" "TMPDIR 不存在时 --doctor 给出告警"
if [ -n "$OLD_TMPDIR" ]; then export TMPDIR="$OLD_TMPDIR"; else unset TMPDIR; fi

# ---------- 升级前备份去重：同一目标 HEAD 连续失败不重复打包 ----------
pre_src="$(extract_fn preupgrade_backup_if_needed)"
assert_command "能从 dshctl.sh 抽取 preupgrade_backup_if_needed" test -n "$pre_src"
eval "$pre_src"

info() { printf 'INFO %s\n' "$*"; }
ok()   { printf 'OK %s\n' "$*"; }

HOME="$TEST_HOME"
STATE_DIR="$TEST_HOME/.local/state/dsh"
mkdir -p "$STATE_DIR"
STATE_INSTALL_HEAD_FILE="$STATE_DIR/installed.head"
STATE_PREUPGRADE_STATE_FILE="$STATE_DIR/preupgrade.state"
DSH_HOME_ABS="$TEST_HOME/.dsh"
mkdir -p "$DSH_HOME_ABS"
printf 'session data\n' > "$DSH_HOME_ABS/data.txt"
printf 'oldhead' > "$STATE_INSTALL_HEAD_FILE"
# shellcheck disable=SC2034  # 由 eval 出来的 preupgrade_backup_if_needed 读取
DO_BACKUP=1

backup_count() {
  local n=0 f
  for f in "$TEST_HOME"/dshctl-preupgrade-*.tar.gz; do
    [ -f "$f" ] && n=$((n + 1))
  done
  printf '%s' "$n"
}

REPO_HEAD="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
out1="$(preupgrade_backup_if_needed 2>&1)"
assert_equals "$(backup_count)" "1" "首次遇到新 HEAD 生成备份"
assert_file_exists "$STATE_PREUPGRADE_STATE_FILE" "记录升级前备份状态文件"
assert_equals "$(sed -n '1p' "$STATE_PREUPGRADE_STATE_FILE")" "$REPO_HEAD" "状态文件记录目标 HEAD"
assert_command "状态文件记录的备份路径存在" test -f "$(sed -n '2p' "$STATE_PREUPGRADE_STATE_FILE")"

out2="$(preupgrade_backup_if_needed 2>&1)"
assert_equals "$(backup_count)" "1" "同一目标 HEAD 重试不重复备份"
assert_command "跳过时给出明确提示" grep -qF "跳过重复打包" <<< "$out2"
assert_command "首次备份输出包含备份成功信息" grep -qF "升级前数据保护" <<< "$out1"

sleep 1
REPO_HEAD="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
out3="$(preupgrade_backup_if_needed 2>&1)"
assert_equals "$(backup_count)" "2" "切换到新的目标 HEAD 重新备份"
assert_command "切换目标 HEAD 后输出备份提示" grep -qF "升级前数据保护" <<< "$out3"
assert_equals "$(sed -n '1p' "$STATE_PREUPGRADE_STATE_FILE")" "$REPO_HEAD" "状态文件更新为新 HEAD"

latest_backup="$(sed -n '2p' "$STATE_PREUPGRADE_STATE_FILE")"
rm -f -- "$latest_backup"
out4="$(preupgrade_backup_if_needed 2>&1)"
assert_equals "$(backup_count)" "2" "备份文件被删除后同 HEAD 会重新打包"
assert_command "重新打包时不输出跳过提示" bash -c '! grep -qF "跳过重复打包" <<< "$1"' _ "$out4"

finish
