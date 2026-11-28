# cc: shell function for cc-account (switch official Claude accounts). Installed by ../install.sh, which
# adds `source <this file>` to ~/.bashrc. Only cc-account subcommands are handled here; anything else
# (e.g. `cc foo.c`) goes to the real C compiler if one is installed.
_cc_account_bin="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/../bin" && pwd)/cc-account"

cc() {
    case "${1-}" in
        ""|list|ls|add|switch|remove|rm|help|-h|--help|version|-v|--version)
            "$_cc_account_bin" "$@" ;;
        *)
            if type -P cc >/dev/null; then
                command cc "$@"
            else
                "$_cc_account_bin" "$@"     # prints "未知命令" + help, exit 2
            fi ;;
    esac
}
