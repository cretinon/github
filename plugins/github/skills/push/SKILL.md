---
name: push
description: "Push the commits of the local repositories with the token the environment already carries, bypassing the gpg netrc helper. Use when asked to push commits or a repository, to list which repositories are unpushed, or when a push fails with 'could not read Username' or 'Bad session key'."
---

## MANDATORY

If any tool, CLI, command line or anything fails while loading or running this skill: stop immediately and report the failure to the user.

# Push commits

## Inputs

`{{repo}}`: the repositories to push, one directory name each, all of them under the git root of the owner. Empty means every repository of that root, and the inventory of step 1 is then the list the owner approves before anything leaves.

## Why the helper is replaced

The global configuration sets `credential.helper=netrc`, which decrypts `~/.authinfo.gpg` with `gpg`. No non-interactive shell has that passphrase: the helper prints `gpg: decryption failed: Bad session key`, then `fatal: could not read Username for 'https://github.com'`, and the `pinentry` it may start takes over the terminal the editor runs in. Replacing the helper for that one call keeps `gpg` out of the process tree and leaves the interactive setup untouched.

The `git-credential-guard` hook of this plugin denies every other git call that reaches a remote, so the form of step 3 is the only one that runs: a call without `-c credential.helper=` is stopped before git starts.

## 1. Inventory

Run this from the git root of the owner, one row per repository:

```shell
for d in */; do
  r=${d%/}
  printf '%s ahead=%s dirty=%s upstream=%s\n' "$r" \
    "$(git -C "$r" rev-list --count '@{u}..HEAD' 2>/dev/null || echo no-upstream)" \
    "$(git -C "$r" status --porcelain | wc -l)" \
    "$(git -C "$r" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || echo none)"
done
```

- `ahead=0` means nothing to push, whatever the other cells say.
- `upstream=none` on a branch that holds commits means the repository never got a remote-tracking ref: read step 4 before pushing it.
- `dirty` above `0` is uncommitted work. Report it and push nothing for that repository: a push carries commits, it never creates one.

## 2. Ask before the first push

Print the table, name the repositories and the number of commits each one sends, then wait for the answer. A push publishes on the remote and cannot be taken back quietly, so it is the owner's decision on that list, never an inference from an earlier "push the others".

## 3. Push

One repository at a time, from a shell that carries `GITHUB_PERSONAL_ACCESS_TOKEN`, the token the plugin reads and the only credential this skill uses:

```shell
export GIT_TERMINAL_PROMPT=0
git -C "$repo" \
  -c credential.helper= \
  -c credential.helper='!f() { echo username=x-access-token; echo "password=$GITHUB_PERSONAL_ACCESS_TOKEN"; }; f' \
  push origin main
```

- The empty `credential.helper=` clears the global list for this call alone and the second entry answers instead. The order matters: an empty value resets what precedes it.
- The token stays in the environment of the process: it is never printed, never saved anywhere, and never part of the address of a remote, where the repository's own configuration would keep it and the process list would show it.
- `GIT_TERMINAL_PROMPT=0` turns a missing credential into one error line instead of a prompt that hangs the call.
- A token that is unset stops the skill there. The answer is then the variable to export, never a token pasted into the chat.

## 4. A branch with no upstream

`push origin main` without `-u` leaves `@{u}` unset, so step 1 reports `no-upstream` on every later run. Before adding it, prove the remote repository exists with `github__list_commits` on its `owner`, `repo` and `sha: main`: a `404` means the name is wrong or the repository was never created, and no credential repairs that. Then run the same command with `-u`.

## 5. Verify from the remote

- Local: `git -C "$repo" rev-list --count '@{u}..HEAD'` prints `0`.
- Remote: `github__get_commit` on the same `owner`, `repo` and `sha: main` returns the sha the push printed. That read needs no shell credential, so it proves the transfer itself and not the local configuration.

## Report

One row per repository: its name, the range of commits it sent or "nothing to push", then the sha read back from GitHub. Close with the count of repositories pushed, and with every finding the inventory raised: a dirty tree, a missing upstream, a token unset.

## Boundaries

- No git command may reach a remote except the one form of step 3. `git ls-remote`, `git fetch`, `git pull`, `git clone`, `git remote update`, `git remote show`, `git credential fill` and `git submodule update` all consult the helper the same way, and the `git-credential-guard` hook of this plugin denies them: the state a push is verified against is read with `github__get_commit`, never with `git` itself.
- The inventory of step 1 is local on purpose: `rev-list`, `status` and `rev-parse` never dial the remote, so they need no helper. A command that fails for lack of `-c credential.helper=` was reaching the remote, and it belongs to step 3's form or to `github:query`.
- Never edit, create or delete the credential files of the owner, nor the global git configuration. The netrc of the owner is the owner's; this skill routes around it and repairs nothing.
- The owner asks for the push of a named list. The `Never push` rule of another repository's agent instructions stands: this skill never pushes as a side effect of a task about something else.
- Never `--force`, never `--tags`, never a remote the owner did not name.
- A rejected push (non-fast-forward) stops the skill: report the divergence and let the owner choose between a pull, a rebase and a force.
- A pre-push hook that fails or prompts stops the skill. Pass `--no-verify` only when the owner asks for it in that call: skipping a check of the repository is the owner's decision.
