# Auth route probes — what each answer means

Cheap, read-only, no secrets printed. Run from the project directory.

## 1. gh CLI

```sh
which gh && gh auth status 2>&1 | head -10
```

- `which gh` silent → no CLI. Do not install it just to check status; installing
  it does not help either, because it still needs an interactive login.
- Output present but "not logged in" → no token via gh.

## 2. SSH identity

```sh
ssh -T git@github.com -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15
```

- `Hi <login>! You've successfully authenticated, but GitHub does not provide
  shell access.` → SSH works **and** reveals the account to use in the remote URL.
  It says nothing about the ability to create repos.
- `Permission denied (publickey)` → no usable key.

## 3. Tokens in the environment / dotenv

```sh
grep -in "github_token\|gh_token" ~/.hermes/.env | sed -E 's/[A-Za-z0-9_]{20,}/<REDACTED>/g'
env | grep -i -E "github|gh_token" | sed 's/=.*/=<set>/'
```

Check the **prefix and length only**, then validate:

```sh
curl -s -o /dev/null -w '%{http_code}\n' \
  -H "Authorization: Bearer $TOK" https://api.github.com/user
```

- `200` → usable. Confirm the login via the same endpoint with body.
- `401` + `{"message":"Bad credentials"}` → expired/revoked. Say so plainly;
  this is the single most common reason a "just push it" request stalls.
- A leading `#` in the grep output means the token line is **commented out** —
  still worth testing in case the user parked a live one there, but report the
  comment state.

## 4. git credential helper (macOS keychain)

```sh
printf "protocol=https\nhost=github.com\n\n" | git credential-osxkeychain get
```

Empty output = nothing stored. Non-empty: redact `password=` before printing.

`security find-internet-password -s github.com` prints nothing useful — and
`The specified item could not be found in the keychain` is the normal answer
even when the git helper has an entry; do not read it as proof of no auth.

## 5. Browser session (last resort)

Cookies for `github.com` in Chrome's `Default/Cookies` SQLite (copy the file
first, it is locked) show `user_session` / `_gh_sess` presence — that only
proves a logged-in session exists, not that it can be automated:

- `~/Library/Application Support/Google/Chrome/DevToolsActivePort` may be a
  **stale** file: the port can listen while `/json/version` returns 404, and a
  CDP WebSocket handshake to its `/devtools/browser/<id>` path just times out.
- `osascript -e 'tell application "Google Chrome" to execute front window'"'"'s active tab javascript "document.title"'`
  fails with `Executing JavaScript through AppleScript is turned off` until
  *View → Developer → Allow JavaScript from Apple Events* is enabled. That is a
  browser setting change — ask the user before enabling, never flip it silently.
- AppleScript can still read `URL of active tab` and `count of windows` without
  any JS permission, useful for confirming the browser is up.

## Outcome mapping

| Probes that succeed | What you can do |
|---------------------|-----------------|
| SSH only | push to an **existing** repo; cannot create |
| PAT (200) | create via API + push over SSH (or HTTPS with the PAT) |
| PAT + `gh` | `gh repo create --source . --remote origin --push` in one call |
| none | local prep only, then hand the user the three routes |
