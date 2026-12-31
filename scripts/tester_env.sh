# shellcheck shell=bash
# Sourced by scripts/*/run_agent.sh just before the agent starts.
# - PROGRESS_LOG: where screen.py notes what each screenshot showed (scripts/progress.py). It is
#   outside results/, the only folder the agent writes in: scripts/run_facts.py judges the run on it.
# - TEST_ACCOUNT (a secret): how to sign in to the app, as text. It goes to test_account.md, which
#   the agent may read, and nowhere else. Test accounts only: the agent types it into the app.
PROGRESS_LOG="${RUNNER_TEMP:-/tmp}/progress-$PERSONA.jsonl"
export PROGRESS_LOG
: > "$PROGRESS_LOG"
# shellcheck disable=SC2034  # read by the scripts that source this file
ACCOUNT_NOTE=""
rm -f test_account.md
if [ -n "${TEST_ACCOUNT:-}" ]; then
  # TEST_ACCOUNT 可以是多行「persona 手机号 密码」表：按 $PERSONA 取本机专用账号，
  # 避免多台模拟器共用一个号互踢（登录会轮换 token_version + 每账号限 5 台设备）。
  ACCOUNT_TEXT=$(printf '%s\n' "$TEST_ACCOUNT" | awk -v p="${PERSONA:-}" '
    $1 == p { line = $2 " " $3; found = 1 }
    $1 == "default" { def = $2 " " $3 }
    END {
      if (!found) line = def;
      if (line != "") {
        split(line, a, " ");
        printf "极光之恋测试账号（本机专用，不要用别的账号）：手机号 %s 密码 %s", a[1], a[2];
      }
    }')
  if [ -n "$ACCOUNT_TEXT" ]; then
    printf '%s\n' "$ACCOUNT_TEXT" > test_account.md
  else
    printf '%s\n' "$TEST_ACCOUNT" > test_account.md
  fi
  # shellcheck disable=SC2034
  ACCOUNT_NOTE=" A test account for this app is in test_account.md: read it, use it when the app asks you to sign in, and never write its password in your report."
fi
unset TEST_ACCOUNT
