# Agent notes for this repo

## Git

- **Never run git operations in this repo.** No `add`, `commit`, `restore`,
  `checkout`, `stash`, `push`, `rebase`, or config changes — not even to tidy
  up or to undo staging.
- Edit files on disk and stop there. The repo uses commit signing with a key
  that may not be available in every session; leaving changes uncommitted is
  intentional and expected.
- Report any leftover git state (e.g. a staged file) instead of fixing it.
- **Consequence to know about:** flakes only see git-*tracked* files. A brand
  new file (a new module, or a new `./foo.nix` import) is invisible to Nix
  until it is added, and evaluation fails with "path ... does not exist ...
  run git add". Do **not** fix that with `git add`. Instead evaluate the repo
  as a plain path, which uses the filesystem fetcher and sees untracked files:
  `home-manager switch --flake "path:$HOME/.nix#$(uname -n)"`, or
  `nix build "path:$HOME/.nix#<attr>"`. Edits to already-tracked files are
  unaffected — they evaluate normally as a dirty tree.

## Comments

- Keep comments brief: a short label of **what** it is and **why** it is there.
- No history in comments — no dates, version numbers, incident write-ups, or
  "changed on X because Y" narratives.
