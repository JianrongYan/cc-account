#!/usr/bin/env bash
# Install / uninstall cc-account. Idempotent: safe to run again (e.g. after ~/.bashrc was reset).
#
#   ./install.sh [--bin-dir DIR] [--rc FILE] [--require-proxy]   install
#   ./install.sh --uninstall [--bin-dir DIR] [--rc FILE]   uninstall (account snapshots are kept)
#
#   --bin-dir DIR   where to link the `cc-account` command   (default: ~/.local/bin)
#   --rc FILE       shell rc that loads the `cc` function     (default: ~/.bashrc)
#   --require-proxy refuse network steps when no proxy is configured (sets CC_ACCOUNT_REQUIRE_PROXY=1)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
RC="$HOME/.bashrc"
ACTION=install
REQUIRE_PROXY=
while [ $# -gt 0 ]; do
    case "$1" in
        --uninstall) ACTION=uninstall ;;
        --bin-dir)   BIN_DIR="$2"; shift ;;
        --rc)        RC="$2"; shift ;;
        --require-proxy) REQUIRE_PROXY=1 ;;
        -h|--help)   sed -n '2,10p' "$0"; exit 0 ;;
        *)           echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done
BEGIN="# >>> cc-account >>>"
END="# <<< cc-account <<<"

strip_rc() {  # remove our block from $RC
    [ -f "$RC" ] || return 0
    python3 -I - "$RC" "$BEGIN" "$END" <<'EOF'
import sys
path, begin, end = sys.argv[1:4]
lines = open(path, encoding="utf-8").read().split("\n")
out, skip = [], False
for ln in lines:
    if ln.strip() == begin:
        skip = True
    elif skip:
        skip = ln.strip() != end
    else:
        out.append(ln)
while len(out) > 1 and out[-1] == "" and out[-2] == "":
    out.pop()
open(path, "w", encoding="utf-8").write("\n".join(out))
EOF
}

if [ "$ACTION" = uninstall ]; then
    strip_rc
    [ -L "$BIN_DIR/cc-account" ] && rm -f "$BIN_DIR/cc-account"
    echo "已卸载：去掉了 $RC 里的 cc 函数和 $BIN_DIR/cc-account。账号快照保留在原处。"
    exit 0
fi

command -v python3 >/dev/null || { echo "需要 python3（3.9+）" >&2; exit 1; }
chmod 755 "$HERE/bin/cc-account"
mkdir -p "$BIN_DIR"
ln -sfn "$HERE/bin/cc-account" "$BIN_DIR/cc-account"

touch "$RC"
cp "$RC" "$RC.bak-cc-account"
strip_rc
[ -s "$RC" ] && [ "$(tail -c1 "$RC")" != "" ] && echo >> "$RC"   # never glue onto a last line without newline
cat >> "$RC" <<EOF

$BEGIN
# cc list/add/switch/remove: switch official Claude accounts (cc-account)
[ -f "$HERE/shell/cc.sh" ] && source "$HERE/shell/cc.sh"${REQUIRE_PROXY:+
export CC_ACCOUNT_REQUIRE_PROXY=1}
$END
EOF

echo "已安装 cc-account $(python3 -I "$HERE/bin/cc-account" help | head -1 | awk '{print $2}')"
echo "  命令      $BIN_DIR/cc-account -> $HERE/bin/cc-account"
echo "  函数 cc   已加入 $RC（原文件备份为 $RC.bak-cc-account）"
case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "  注意：$BIN_DIR 不在 PATH 上，cc 函数仍可用；要直接用 cc-account 请把它加入 PATH" ;; esac
echo "新开终端或执行 source $RC 后即可使用：cc help"
