# 8. Git and GitHub

The delivered folder already contains a Git repository: branch `main` holds the initial commit and branch
`feature/sokotrust-system` holds the development commits. Check it with `git log --oneline --graph --all`.

## 8.1 Publish to GitHub (first time)

```bash
cd sokotrust
git config user.name  "UGANJE Lorie Altessa"
git config user.email "you@example.com"
# create an EMPTY repository named sokotrust on github.com first (no README), then:
git remote add origin https://github.com/<your-username>/sokotrust.git
git push -u origin main
git push -u origin feature/sokotrust-system
```

## 8.2 Commands to demonstrate (Section 16)

```bash
git branch                                   # list branches, * marks the current one
git switch -c feature/live-rule-change       # create + switch to a new branch
git switch feature/sokotrust-system          # switch back
git status
git add database/60_live_rule_change.sql
git commit -m "feat(rules): Rule 8 v2 - immediate suspension on CRITICAL violations"
git log --oneline --graph --decorate --all   # commit history
git diff main..feature/sokotrust-system --stat
git switch main
git merge --no-ff feature/sokotrust-system -m "Merge SokoTrust system into main"
git push origin main
```

## 8.3 Commit message convention

`type(scope): summary`. Types: `feat`, `fix`, `test`, `docs`, `data`, `refactor`. Examples:
`feat(db): Rule 1 licence triggers`, `test(rule6): payment mismatch cases`, `docs: trust score formula`.

Never commit `.env` (passwords, API key) or the Olist CSV files; `.gitignore` already excludes them.
