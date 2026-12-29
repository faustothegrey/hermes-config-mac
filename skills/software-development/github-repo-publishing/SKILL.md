---
name: github-repo-publishing
description: Publish local projects to GitHub; check push status.
version: 1.0.0
metadata:
  hermes:
    tags: [git, github, publishing, auth, ssh]
    category: software-development
---

# GitHub repo publishing

Use when asked "is project X pushed upstream?" or to get a local project onto
GitHub (create remote + first push). The hard part is almost never git — it is
**auth**: which credential can *create* a repository versus which can only
*push* to one that already exists.

## Hard facts (do not re-derive)

- **SSH keys cannot create a GitHub repository.** SSH authenticates an identity
  and permits push/fetch on repos that exist. There is no repo-creation verb over
  SSH. `git push` to a nonexistent repo fails with
  `ERROR: Repository not found.`
- **Creating requires one of**: a PAT (`POST /user/repos`), a `gh repo create`
  session, or the web UI.
- `git ls-remote origin` is the cheapest existence probe: `Repository not found`
  means creation is still pending, not that auth is broken.

## Step 1 — state check (answer "is it pushed?")

```sh
cd <project>
git remote -v; git branch -vv --all; git status -sb; git log --oneline -3
```

A `fatal: not a git repository` means the answer is emphatically **no** — the
folder has never been versioned. Also check no nested `.git`, and that any
`github.com` strings are only inside `package-lock.json` (npm dep URLs, not a
remote). Do not mistake dependency URLs for a remote.

## Step 2 — probe auth routes, in order

Run `scripts/probe_github_auth.sh` rather than typing the probes by hand; it
prints one line per route and never echoes a secret.

Order: `gh auth status` → SSH identity (`ssh -T git@github.com`) → PAT in
`~/.hermes/.env` / env → `git credential-osxkeychain get` → browser session
cookies (last resort).

**Always validate a found token** with `GET https://api.github.com/user` before
trusting it. `401 Bad credentials` = dead, stop and say so. A regex over
`~/.hermes/.env` can also match a **commented** line (`# GITHUB_TOKEN=...`), so
report that and never print the value.

## Step 3 — if creation is blocked, still do all the local work

Blocked on credentials is not a reason to return empty-handed. Leave the project
push-ready in one commit, then ask for exactly one thing:

```sh
cd <project>
cat .gitignore                       # must ignore node_modules/, .DS_Store
grep -rn "ghp_\|sk-\|Bearer [A-Za-z0-9]\{20,\}" . --exclude-dir=node_modules
git init -b main && git add -A && git commit -m "Initial commit: ..."
git remote add origin git@github.com:<account>/<repo>.git
git ls-remote origin                 # confirm: Repository not found (expected)
```

Then use `clarify` with the three concrete routes, recommended one first:
fresh PAT (`repo` scope) → toggle *Allow JavaScript from Apple Events* to reuse
the logged-in browser session → user creates an **empty** repo at
github.com/new and you push. Report what was done, what blocked, and what you
did NOT change (no settings touched, nothing pushed).

## Step 4 — finish once a PAT exists

```sh
curl -s -X POST -H "Authorization: Bearer $TOK" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/user/repos \
  -d '{"name":"<repo>","private":true,"description":"..."}' | head -20
git push -u origin main
git ls-remote origin            # verify: main SHA now listed
```

With `gh` installed: `gh repo create <account>/<repo> --private --source . --remote origin --push`.

Verify with a real read-back (remote SHA matches `git rev-parse HEAD`), not the
API's 201 alone.

## Pitfalls

- **Commit only after `.gitignore` is right.** A `node_modules`-heavy dir (tens of
  MB) will land in git history and be painful to undo.
- **Visibility is a decision, not a default.** If the README calls the project
  private/internal, propose `private` and say why; ask before ever making it public.
- **Never print token values.** Redact when grepping `~/.hermes/.env`.
- **A stale Chrome `DevToolsActivePort`** (in `~/Library/Application Support/Google/Chrome/`)
  can point at a port that answers HTTP 404 on `/json/version` — that browser is
  not drivable via CDP. Recent Chrome also refuses `--remote-debugging-port` on the
  default profile dir. AppleScript JS (`execute tab javascript`) needs
  *View → Developer → Allow JavaScript from Apple Events*, which is **off** by
  default and is a browser config change — ask before flipping it.
- Don't claim a repo was created/pushed unless `git ls-remote` shows the branch.

See `references/auth-routes.md` for the probe command outputs and what each
failure line means.
