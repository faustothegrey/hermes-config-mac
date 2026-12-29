#!/usr/bin/env bash
# Probe GitHub auth routes without printing any secret.
# Usage: probe_github_auth.sh [project_dir]
set -u

TOK=""
say() { printf '%-22s %s\n' "$1" "$2"; }

echo "== route: gh CLI =="
if command -v gh >/dev/null 2>&1; then
  if gh auth status >/dev/null 2>&1; then say gh "authenticated"; else say gh "installed, not logged in"; fi
else
  say gh "not installed"
fi

echo "== route: SSH key =="
ident=$(ssh -T git@github.com -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 2>&1 | head -1)
say ssh "$ident"

echo "== route: env tokens =="
if env | grep -qiE '^(GITHUB_TOKEN|GH_TOKEN)='; then say env "GITHUB_TOKEN/GH_TOKEN present in environment"; else say env "none in environment"; fi

echo "== route: ~/.hermes/.env =="
if [ -f "$HOME/.hermes/.env" ]; then
  line=$(grep -nE '(^|#\s*)(GITHUB_TOKEN|GH_TOKEN)\s*=' "$HOME/.hermes/.env" | head -1)
  if [ -n "$line" ]; then
    case "$line" in
      *'#'*) say dotenv "token line present but COMMENTED" ;;
      *)     say dotenv "token line present" ;;
    esac
    cand=$(printf '%s' "$line" | sed -E 's/.*=\s*//; s/^["'\'']//; s/["'\'']$//')
    case "$cand" in
      ghp_*|github_pat_*) TOK="$cand" ;;
    esac
  else
    say dotenv "no token line"
  fi
else
  say dotenv "no ~/.hermes/.env"
fi

if [ -n "$TOK" ]; then
  code=$(curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $TOK" https://api.github.com/user)
  say token-validity "HTTP $code  (200=usable, 401=expired/revoked)"
fi

echo "== route: keychain git helper =="
kc=$(printf "protocol=https\nhost=github.com\n\n" | git credential-osxkeychain get 2>/dev/null | grep -c '^password=' || true)
say keychain "$([ "$kc" -gt 0 ] && echo 'credential stored' || echo 'no stored credential')"

echo "== local repo state =="
if [ -n "${1:-}" ]; then
  cd "$1" || exit 1
  if [ -d .git ]; then
    say repo "git repo on branch $(git rev-parse --abbrev-ref HEAD)"
    say remote "$(git remote -v | head -1 || echo 'no remote')"
    say tracked-files "$(git ls-files | wc -l | tr -d ' ')"
  else
    say repo "NOT a git repository — never pushed"
  fi
fi

echo
echo "Reminder: SSH authenticates identity only. Creating a repository needs a"
echo "PAT, a gh session, or the web UI. Confirm creation with: git ls-remote origin"
