# github

The ECA plugin that brings GitHub into the editor, and the commit-status table of the managed projects.

## Description

GitHub hosts every repository of the fleet and tracks its issues, so the editor needs one road to it and the projects need one table over them.

- **The plugin** reaches GitHub through the hosted GitHub MCP server, with 5 skills and a read-only review sub-agent. Nothing is installed locally, nothing is pinned, and the token is its only state.
- **The status command** prints one row per managed project: the commit, push, behind and open-issue status, and sends one record per project to the log database, which the `Commit status` dashboard reads.
- **For whom**: the owner of these repositories, at a shell and inside ECA.

A tool the token cannot use disappears instead of failing. A classic PAT is what produces that behavior, a fine-grained one hides nothing and fails mid-task.

## Layout

| Path | Holds |
|---|---|
| `code/lib_github.sh` | The `commit_status` command and the four cells it prints |
| `code/bats/tests.bats` | The suite of the library |
| `code/functions.md` | Generated from the library, never edited |
| `install/github_mcp.yaml` | The verify block, the write-tool deny list and `github_mcp_read_tools` |
| `install/github_dashboards.yaml` | The dashboard copy, with its own verify block |
| `install/dashboards/github.json` | The `Commit status` dashboard, uid `commit-status` |
| `plugins/github/eca.json` | The hosted server, its headers, the `allow` and `ask` lists |
| `plugins/github/skills/`, `plugins/github/agents/` | The 5 skills and the `github-reviewer` sub-agent |
| `plugins/github/README.md` | The components table and the usage rule of each |
| `.eca-plugin/marketplace.json` | The declaration that this repository is a plugin source |

## Prerequisites

- `ansible-core` 2.19 or later, with `ansible-lint` and `yamllint` for the gate.
- A GitHub classic PAT with the scopes `repo`, `read:org`, `read:packages`, `workflow`, `project`, `gist` and `notifications`.
- That token exported as `GITHUB_PERSONAL_ACCESS_TOKEN` in the environment of the ECA process.
- HTTPS access to `api.githubcopilot.com`.
- For the status command: `git`, `curl` and `jq` on the machine that holds the projects, and `AI_GITHUB_TOKEN` in its environment.

Two limits of that token, stated once:

- A classic PAT carries those scopes over every repository the account reaches, `workflow` included, which can edit the CI files. Keep it out of every tracked file, and revoke it when the plugin goes.
- Every call sends the token and its query to the hosted server, so repository names, issues, pull requests and file contents leave this machine.

## Install

1. Export the token where ECA starts, so the manifest finds it:
   ```shell
   export GITHUB_PERSONAL_ACCESS_TOKEN='<token>'
   ```
2. Run the play. It registers the plugin: it seeds `~/.config/eca/config.json` from `~/git/emacs/conf/eca/config.json` when that file is absent, then adds `github-local` with the absolute path of this checkout and `github` to `plugins.install`. A file that already exists is written, never reseeded, and its other keys stay as they are:
   ```shell
   ansible-playbook install/github_mcp.yaml
   ```
3. Restart ECA, from a shell that exports the token: a session loads plugins when its server starts, not when a chat opens. Then `/plugins` shows `github`, and `/github:` lists its 5 skills.
4. Verify the manifest and the registration. The play reads the disk, so it needs no token and no network:
   ```shell
   ansible-playbook install/github_mcp.yaml --tags verify
   ```

Expected result: step 4 reports the manifest present and parseable, its url, its two headers, an allow list that matches `github_mcp_read_tools` name for name, and the ECA configuration that loads `github` from this checkout.

## Usage

- Skills are namespaced: `/github:query`, `/github:triage`, `/github:issue`, `/github:review`, `/github:troubleshoot`.
- The two that take arguments expand them into the body: `/github:review <owner>/<repo> <number>` and `/github:issue <owner>/<repo> <number>`.
- Ask in plain words: "review PR 12 of `<owner>/<repo>`", "which issues are open on `<owner>/<repo>`".
- Read tools run without a prompt. A comment, a review, a merge, an issue write or a file push asks first.
- The reads GitHub answers with a model ask too, and they sit in `ask`, not in `allow`.

### The commit status table

```shell
/root/git/shell/my_warp.sh --lib github commit_status
```

- One row per project, with `clean` or `N changed path(s)`, `up to date` or `N commit(s) to push`, `N commit(s) behind`, and the open issues of its GitHub repository.
- The project list comes from `MCP_COMMIT_PROJECTS` in `mcp/conf/mcp.conf`, so the table and the `mcp` tools cover the same projects.
- It stages, commits and pushes nothing. Nothing schedules it either: run it by hand.
- A refused record makes the command exit non-zero, after the table has been printed.

The dashboard is called `Commit status`, lives in the `Services` folder, and reads the newest record of each project inside its own time range, one hour back by default.

```shell
ansible-playbook -i /root/git/ansible_old/inventory/tofu/ansible_hosts install/github_dashboards.yaml
```

- Run `/root/git/grafana/install/grafana.yaml` first: it creates the directory and the provider the dashboard is read from.
- The dashboard is served at `http://<grafana guest>:3000/d/commit-status`, within a minute of the copy.
- A table with no row means no run fell inside the time range: run the command, then refresh.

## Testing

```shell
cd /root/git/github
ansible-playbook --syntax-check install/github_mcp.yaml
ansible-playbook --syntax-check install/github_dashboards.yaml
ansible-lint .
yamllint -c .yamllint .
jq empty .eca-plugin/marketplace.json plugins/github/eca.json plugins/github/.eca-plugin/plugin.json plugins/github/hooks/hooks.json install/dashboards/github.json
ansible-playbook install/github_mcp.yaml --tags verify
/root/git/shell/my_warp.sh --lib github -s
/root/git/shell/my_warp.sh --lib github -b '_github_commit_cell'
skillspector scan . --no-llm
```

A pass looks like: `ansible-lint` and `yamllint` at exit `0`, `-s` printing nothing, `--tags verify` reporting `changed=0`, and the scan reporting nothing beyond the `E1 External Transmission` on the endpoint this plugin documents.

- The library gate is the wrapper of the `shell` project, never a raw `bats`, `shellcheck` or `kcov` binary.
- `-b` takes a regex on the test names, so run the tests you touched. The full suite and the coverage belong to the review.
- Run `commit_status` by hand once after a change: it is the only end-to-end proof that the table and the records agree.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| A `github__` tool is missing, or answers `401` or `403` | the ECA process does not carry the token, or the classic PAT lacks a scope: export it where ECA starts, then run `/github:troubleshoot` |
| `--tags verify` fails on the allow list | a tool was renamed upstream: update `github_mcp_read_tools` and the `allow` list in the same edit, since the play refuses the two lists apart |
| A status row reads `fetch failed` | `AI_GITHUB_TOKEN` is unset, or it has no `Contents: Read-only` on a private repository |

## Deeper documents

- `AGENTS.md`: the decisions table behind every choice here, and the invariants the gate enforces.
- `plugins/github/README.md`: the components, the `allow` and `ask` lists, and the usage rule of each skill.
- `install/github_mcp.yaml`: the write-tool deny list and the read tool names the allow list is checked against.
