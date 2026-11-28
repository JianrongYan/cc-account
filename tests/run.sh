#!/usr/bin/env bash
# Offline tests for cc-account: a fake `claude` and a throwaway CLAUDE_CONFIG_DIR. Never touches the real
# login and never hits the network (settings.json points the proxy at a closed port).
#   tests/run.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$HERE/bin/cc-account"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
export CLAUDE_CONFIG_DIR="$T/cfg" CC_ACCOUNTS_DIR="$T/acct" CC_ACCOUNT_CLAUDE="$T/claude" NO_COLOR=1
mkdir -p "$CLAUDE_CONFIG_DIR"
pass=0 fail=0

# write a login for <email> <token> [refresh-expiry-ms] into the config dir
mklogin() {
    python3 -I - "$CLAUDE_CONFIG_DIR" "$1" "$2" "${3:-1900000000000}" <<'EOF'
import json, sys
cfg, email, tok, rexp = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
json.dump({"claudeAiOauth": {"accessToken": "at-" + tok, "refreshToken": "rt-" + tok, "expiresAt": 1,
           "refreshTokenExpiresAt": rexp, "scopes": ["user:inference"], "subscriptionType": "pro"}},
          open(cfg + "/.credentials.json", "w"))
try:
    g = json.load(open(cfg + "/.claude.json"))
except OSError:
    g = {"numStartups": 1, "projects": {"/x": {"note": "中文"}}}
g["oauthAccount"] = {"emailAddress": email, "accountUuid": tok, "organizationType": "claude_max",
                     "organizationRateLimitTier": "default_claude_max_5x"}
g["modelAccessCache"] = [tok]
json.dump(g, open(cfg + "/.claude.json", "w"), indent=2, ensure_ascii=False)
EOF
}
export -f mklogin

# fake claude: `auth login --claudeai --email X` logs in as $FAKE_LOGIN_AS (default X); FAKE_FAIL=1 fails
cat > "$CC_ACCOUNT_CLAUDE" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "auth login") [ -n "${FAKE_FAIL-}" ] && exit 1
                echo "proxy=$HTTPS_PROXY" >> "$CLAUDE_CONFIG_DIR/../login.log"
                mklogin "${FAKE_LOGIN_AS:-$5}" "new$RANDOM"; echo "Login successful." ;;
  "auth status") python3 -c 'import json,os;print("Email:",json.load(open(os.environ["CLAUDE_CONFIG_DIR"]+"/.claude.json")).get("oauthAccount",{}).get("emailAddress"))' ;;
  *) echo "9.9.9 (Claude Code)" ;;
esac
EOF
chmod +x "$CC_ACCOUNT_CLAUDE"

settings() {  # $1 = proxy url
    printf '{"env":{"HTTP_PROXY":"%s","HTTPS_PROXY":"%s"}}' "$1" "$1" > "$CLAUDE_CONFIG_DIR/settings.json"
}
# a local port that accepts connections, to stand in for the proxy (no traffic is sent through it)
python3 -I -c 'import socket,time;s=socket.socket();s.bind(("127.0.0.1",0));s.listen(50);open("'"$T"'/port","w").write(str(s.getsockname()[1]));time.sleep(120)' &
LISTENER=$!
trap 'kill $LISTENER 2>/dev/null; rm -rf "$T"' EXIT
for _ in $(seq 50); do [ -s "$T/port" ] && break; sleep 0.1; done
LIVE_PROXY="http://127.0.0.1:$(cat "$T/port")"
DEAD_PROXY="http://127.0.0.1:1"

live() { python3 -I -c 'import json,os;d=os.environ["CLAUDE_CONFIG_DIR"];print(json.load(open(d+"/.claude.json")).get("oauthAccount",{}).get("emailAddress"),json.load(open(d+"/.credentials.json"))["claudeAiOauth"]["refreshToken"])' 2>/dev/null || echo "none"; }
check() {  # check <name> <expected-substring> <actual>
    if [[ "$3" == *"$2"* ]]; then pass=$((pass+1)); echo "ok   $1"
    else fail=$((fail+1)); echo "FAIL $1"; echo "     expected: $2"; echo "     got: $3"; fi
}
cc() { "$BIN" "$@" </dev/null 2>&1; }

settings "$LIVE_PROXY"
mklogin a@x.com tokA

check "help"                        "cc add <邮箱>"           "$(cc help)"
check "version"                     "Claude Code 9.9.9"        "$(cc version)"
check "unknown command"             "未知命令"                 "$(cc bogus; echo "rc=$?")"
check "unknown command rc"          "rc=2"                     "$(cc bogus >/dev/null; echo "rc=$?")"
check "list shows unsaved current"  "尚未保存"                 "$(cc list)"
check "add current = save only"     "已直接保存"               "$(cc add A@X.com)"
check "add b"                       "已添加并切换到 b@x.com"   "$(cc add b@x.com --force)"
check "login used settings proxy"   "proxy=$LIVE_PROXY"        "$(cat "$T/login.log")"
check "live is b"                   "b@x.com rt-new"           "$(live)"
check "switch a"                    "已切换到 a@x.com"         "$(cc switch a@x.com --force)"
check "live is a with old token"    "a@x.com rt-tokA"          "$(live)"
check "account keys restored"       '"tokA"'                   "$(grep -A2 modelAccessCache "$CLAUDE_CONFIG_DIR/.claude.json")"
check "shared data untouched"       "中文"                     "$(cat "$CLAUDE_CONFIG_DIR/.claude.json")"
check "switch to self"              "当前已经是"               "$(cc switch a@x.com)"
check "switch unknown"              "没有 z@x.com"             "$(cc switch z@x.com)"
check "bad email"                   "邮箱格式不对"             "$(cc add not-an-email)"
check "login fails -> rollback"     "已恢复到原账号 a@x.com"   "$(FAKE_FAIL=1 cc add c@x.com --force)"
check "live still a"                "a@x.com rt-tokA"          "$(live)"
check "wrong account, decline"      "已恢复到原账号 a@x.com"   "$(FAKE_LOGIN_AS=e@x.com cc add d@x.com --force)"
check "browser on prev account"     "还是原账号 a@x.com"       "$(FAKE_LOGIN_AS=a@x.com cc add f@x.com --force)"
check "no slots for c/d/e/f"        "a@x.com b@x.com"          "$(ls "$CC_ACCOUNTS_DIR" | tr '\n' ' ')"
check "re-add valid b asks"         "已存在且未过期"           "$(cc add b@x.com --force)"
check "relogin b, no prompt"        "已添加并切换到 b@x.com"   "$(cc add b@x.com --relogin --force)"
check "relogin current b"           "重新登录当前账号"         "$(cc add b@x.com --relogin --force)"
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p));d["claudeAiOauth"]["refreshTokenExpiresAt"]=1000;json.dump(d,open(p,"w"))' "$CC_ACCOUNTS_DIR/a@x.com/credentials.json"
check "list marks expired"          "登录已过期"               "$(cc list)"
check "switch to expired refused"   "的登录已过期"             "$(cc switch a@x.com --force)"
check "re-add expired, no prompt"   "快照已过期，重新登录"     "$(cc add a@x.com --force)"
check "remove current refused"      "是当前登录的账号"         "$(cc remove a@x.com)"
check "remove b"                    "已删除 b@x.com"           "$(cc remove b@x.com --force)"
check "plan from profile"           "Max 5x"                   "$(cc list)"
settings "$DEAD_PROXY"
check "add refused when proxy dead" "为避免直连已取消"         "$(cc add g@x.com --force)"
check "live untouched"              "a@x.com"                  "$(live)"
check "list without proxy"          "未查询"                   "$(cc list)"
check "pipe into head is quiet"     ""                         "$("$BIN" list 2>&1 | head -1 >/dev/null; "$BIN" list 2>&1 | head -1)"
rm "$CLAUDE_CONFIG_DIR/settings.json"
check "no proxy: add goes direct"   "未配置代理，网络请求直连" "$(env -u HTTPS_PROXY -u https_proxy -u HTTP_PROXY -u http_proxy "$BIN" add i@x.com --force </dev/null 2>&1)"
check "no proxy + REQUIRE refused"  "为避免直连已取消"         "$(env -u HTTPS_PROXY -u https_proxy -u HTTP_PROXY -u http_proxy CC_ACCOUNT_REQUIRE_PROXY=1 "$BIN" add j@x.com --force </dev/null 2>&1)"
cc switch a@x.com --force >/dev/null 2>&1 || cc add a@x.com --force >/dev/null
settings "$DEAD_PROXY"
check "missing claude, add refused" "找不到 claude"            "$(CC_ACCOUNT_CLAUDE=/nonexistent cc add h@x.com --force)"
check "live untouched again"        "a@x.com"                  "$(live)"
check "missing claude, version"     "找不到 claude"            "$(CC_ACCOUNT_CLAUDE=/nonexistent cc version)"
check "snapshot perms"              "700"                      "$(stat -c %a "$CC_ACCOUNTS_DIR/a@x.com")"
check "credential perms"            "600"                      "$(stat -c %a "$CC_ACCOUNTS_DIR/a@x.com/credentials.json")"

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
