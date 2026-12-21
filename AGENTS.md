# AGENTS.md — github

This file governs this repository. A deeper `AGENTS.md` governs its own subtree, and the closest one wins.

## Project Overview

- The GitHub service of this fleet: the plugin an agent drives GitHub through, plus the per-project status command and the dashboard over its records.
- A `code` service of the architecture rule in `${HOME}/git/eca/plugins/archi/rules/archi.md` of the `eca` repository, `order` 20, `kind: api`: the hosted MCP server needs no install, and the logic of our own is `code/lib_github.sh`.
- Two plays: `install/github_mcp.yaml` registers the plugin on the controller, `install/github_dashboards.yaml` copies the dashboard onto the Grafana guest.

## Project Layout

| Path | Edit it to... |
|------|---------------|
| `code/lib_github.sh` | change the `commit_status` command: four cells, a bounded fetch, a page-bounded issue count |
| `code/bats/tests.bats` | change the tests of that library |
| `install/github_mcp.yaml` | change the hosted server declaration, the read allow list, or the `verify` block |
| `install/github_dashboards.yaml` | change how the dashboard reaches the Grafana guest |
| `install/dashboards/github.json` | change the `commit-status` dashboard |
| `plugins/github/eca.json` | change the server url, its headers, or the approval lists |
| `plugins/github/skills/` | change a procedure: `query`, `triage`, `review`, `issue`, `push`, `troubleshoot` |
| `plugins/github/agents/` | change `github-specialist` or the read-only `github-reviewer` |
| `plugins/github/hooks/` | change the git credential guard, or the matcher that fires it |

Generated, never edited by hand: `code/functions.md`.

## Prerequisites

- `GITHUB_PERSONAL_ACCESS_TOKEN`, a classic personal token with repository scopes, exported into the environment of ECA.
- `ansible-core` 2.19 or later to run the plays, and `jq`, `shellcheck` and the `shell` wrapper for the gate.
- Nothing to install for the server itself: it is the hosted endpoint, and the token is its only state.

## Commands

```shell
ansible-playbook --syntax-check install/github_mcp.yaml install/github_dashboards.yaml
ansible-playbook --tags verify install/github_mcp.yaml
jq empty $(git ls-files '*.json')
bash -n plugins/github/hooks/git-credential-guard.sh && shellcheck plugins/github/hooks/git-credential-guard.sh
bash ~/git/shell/code/my_warp.sh --lib github -s
bash ~/git/shell/code/my_warp.sh --lib github -b '_github_commit_cell'
```

- `--tags verify` reads the disk and never the network: the token lives outside the shell that runs the gate.
- A pass is `changed=0` from the verify run, silence from `jq`, from `bash -n` and from `shellcheck`, and `no error found with shellcheck` at exit `0` from `-s`.
- `-b` takes a regex on the test names, so run the tests you touched. The full suite and the coverage belong to the `workers-code-reviewer` sub-agent.
- The library gate is the wrapper of the `shell` repository, never a raw `bats`, `shellcheck` or `kcov` binary.

## Configuration

| Variable | Read by | Purpose |
|----------|---------|---------|
| `GITHUB_PERSONAL_ACCESS_TOKEN` | the ECA process, through `plugins/github/eca.json` | the bearer of the hosted server, and the identity every tool answers with |
| `MCP_COMMIT_PROJECTS` | `code/lib_github.sh` | the projects the status command reads; it lives in the `mcp` checkout so the two lists cannot drift |
| `MCP_COMMIT_FETCH_TIMEOUT` | `code/lib_github.sh` | the bound of one `git fetch`, in seconds |

- The token is exported by the `emacs` configuration, and `.env` is git-ignored and holds no secret.
- The toolset scope is configuration, not a variable: it is the header of `plugins/github/eca.json`.

## External Access

| Component | Reaches | Through |
|-----------|---------|---------|
| the hosted MCP server | the documented GitHub endpoint for MCP | HTTPS, with the bearer of the token |
| `install/github_mcp.yaml` | nothing | no network: the verify block reads the disk and writes the ECA configuration |
| `install/github_dashboards.yaml` | the `grafana_server` guest | SSH, `ansible.builtin.copy` |
| `code/lib_github.sh` | the remote of each managed project, the GitHub REST API, the OTLP receiver of the fleet | `git fetch`, `_curl`, `_send_otel_notification` |
| the plugin itself | nothing | only the server dials GitHub |

- A read sends the token and the query. A write sends the content the owner approved.
- The status command reads the projects and sends one record per project: it stages, commits and pushes nothing.
- Two `preToolCall` hooks deny a git call that reaches a remote without a replaced credential helper, because the netrc helper of the fleet prompts for a passphrase and takes over the terminal.

## Testing

- The full gate, its order and what each row proves: see [README.md](./README.md#testing).
- `--tags verify` is the behavioural half: it proves the manifest, the approval surface and the plugin registration.
- `~/git/github` is not entered by the gate: every command above runs from the root of this repository.
- The library gate runs the tests you touched, and the `workers-code-reviewer` sub-agent runs all of them with the coverage.
- Run `commit_status` by hand once after a change: it is the only end-to-end proof that the table and the records agree.

## Code Style

- A play carries no comment header: a decision is recorded in `README.md`, never as a paragraph of YAML.
- The read tools stay declared in the manifest. The play refuses a name it knows to mutate, and that list carries the backward-compatible aliases upstream keeps.
- A skill names the tool it calls, so the manifest can be checked against it.
- Build and parse JSON with `jq`, never with `grep`.

## Git Workflow

- Commit only when asked. Never push.
- Stage only the changed files. No `git add .`.
- `.env`, `.ansible/` and `*.retry` are git-ignored; if one shows up in `git status`, the `.gitignore` regressed.
- A write through the plugin is a public act on a repository: it leaves the approval prompt, and no agent answers it on the owner's behalf.

## Open Issues

- `plugins/github/rules/` stays empty, with its `.gitkeep`: no file of the fleet is in scope of this service, and a rule whose `paths` match nothing loads for no reader.
- The registration, seeded from the `emacs` checkout, appends to `plugins.install` and never unions it: the union is a set operation and reordered the list on alternate runs.
- After a server release, a renamed tool leaves its old name in the allow list as an alias for a while: a live tool listing settles it.
- Keep the token a classic token. A fine-grained one hides nothing, so a missing permission becomes a failure mid-task instead of an absent tool.
