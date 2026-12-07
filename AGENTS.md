# AGENTS.md — github

> Standalone repository: not a bash library, so it does not inherit the one of the `shell` repository. Read this file first in every session.
> AGENTS.md, this file, is for AI Agents only and is NOT editable by AI Agents without owner's consent.
> README.md, is for any users and is complementary to this file. The information contained in these two files must not be redundant.

## Project Overview

See README.md

## Project Layout

See README.md

## Decisions

Recorded so a later edit does not silently undo them.

| Decision | Why |
|----------|-----|
| The hosted server, not the local `github-mcp-server` binary | `~/git/eca/plugins/archi/rules/archi.md` left the choice open; the hosted endpoint installs nothing, pins nothing and upgrades itself, and the token is its only state. The local binary would add a release to download, a sha to verify and a version to bump |
| `url` and `headers` in `plugins/github/eca.json` | ECA starts a remote server natively, and its `plugins` key is the manifest the loader already reads. `mcp-remote` would add a second dependency to reach the same endpoint |
| `X-MCP-Toolsets: all`, as a header | The owner asked for every toolset, and the header says it in one place. The `/mcp/x/all` path would encode the same choice in the url, where a later reader looks for a hostname and not for a scope |
| A classic PAT, not a fine-grained one | The server hides the tools whose scopes a classic token lacks, so an unusable tool never appears and never fails mid-task. A fine-grained token hides nothing and answers the failure at call time |
| Read tools pre-approved, every write leaving the prompt | `~/git/eca/plugins/archi/rules/archi.md` fixes the rule for every plugin. A comment, a review, a merge or a push is public on the repository and cannot be undone quietly |
| The `verify` block reads the disk and never the network | The token lives in `.emacs`, so the shell that runs the gate does not carry it. A live probe in the play would fail for a reason that is not the manifest's, and `--tags verify` would stop being runnable anywhere |
| The play registers the plugin in the ECA configuration, seeded from the emacs repository | a manifest the play verifies is invisible to a session that never resolved the plugin: registration is the step that makes ECA read `.eca-plugin/marketplace.json` of this repository. `conf/90-ai.el` of the emacs repository passes that repository's copy of `eca/config.json` only while `<XDG_CONFIG_HOME\|~/.config>/eca/config.json` is absent, so the play resolves the global path the same way it does, seeds it from that copy, and writes it: absent means copied, present means written and never reseeded. The source is `github-local` and `install` is appended, never `union`ed — that filter is a set operation and reordered the list on alternate runs, which rewrote the file and broke `changed=0` |
| The live check is `/github:troubleshoot` | It runs the same `--tags verify`, then the endpoint probe from a shell that carries the token. The install and the diagnosis cannot drift apart |
| The play asserts the absence of `command` and of `args` | A leftover stdio entry under the same key starts a second server with the same name, and ECA silently loses the hosted one |
| The play asserts the write tools are absent from the allow list | A rule would have to match a file, and no file of the fleet is in scope of this plugin. The play already runs in the gate, so the invariant costs no new file |
| `github` is a code service: `code/lib_github.sh`, `code/bats/tests.bats` and the `my_warp.sh --lib github` gate | The per-project status is logic of our own: four cells, a bounded fetch, a page-bounded issue count and a SKIP row. It replaced the `commit_status` tool of `mcp`, so it needs the tests that tool had. `~/git/eca/plugins/archi/rules/archi.md` now classifies `github` as a code service |
| No timer: the status runs by hand | The projects change when the owner commits, not on a clock. A timer would fetch sixteen remotes and spend a call per repository for nothing, and the record of a run nobody asked for reads like noise in the dashboard |
| The record goes through the collector, packed | `_send_otel_notification` posts OTLP to the receiver of the fleet, which re-exports to VictoriaLogs: the record is stored like every other one. It carries a title and a body only, so the four cells travel in the body, joined by a vertical bar, and the dashboard splits them |
| The dashboard shapes the frame itself, in four transforms | The logs frame carries the status inside its `labels` object, so the panel runs `extractFields` (source `labels`, format `json`) to get the four cells as columns, `sortBy` on `last_run` descending, `groupBy` on `notification.title` with the `first` calculation of every cell to keep one row per project, then `organize` to rename the `… (first)` columns. The LogsQL `extract` pipe is what turns the packed body into those four fields in the first place |
| `organize` carries `renameByName` and nothing else | Its `indexByName` empties the whole frame on Grafana 13: the panel then reads `No data`, with no error anywhere. Column order is the query order, so it needs no index, and the colors come from the field overrides keyed on the pre-rename names (`commit (first)`) |
| The project list stays in `mcp/conf/mcp.conf` | The `mcp` tools and this library cover the same projects, and two lists would drift. `MCP_COMMIT_FETCH_TIMEOUT` stays there for the same reason |
| `rules/` stays empty, with its `.gitkeep` | A plugin rule applies once loaded and is scoped by its own `paths`. No file of the fleet belongs to this service, and a pattern matching nothing loads a rule for no reader |
| Skill names equal their directory: `query`, `triage`, `review`, `troubleshoot` | The loader namespaces a skill by its directory, as `skillspector` does. The skills are reached as `/github:<name>` |
| `troubleshoot` reads the `commit-status` dashboard for its third step, and answers "no Prometheus series" | The scheme makes the three steps mandatory. The service has a dashboard over the log store, and no Prometheus series of its own, so the step proves the data instead of dropping it |
| `github-reviewer` is read-only, through `disabledTools` | A review reports; the owner writes. Disabling the mutating tools makes the sub-agent read-only by construction, not by instruction |
| `install/github_mcp.yaml` hides the `github` server from the `code` agent | The owner's decision: the schemas of the server cost ~25 K tokens of every first prompt, measured on this fleet (94.3 K down to 69.2 K once hidden), and `disabledTools` removes them from the agent rather than deferring them. The play writes `agent.code.disabledTools`, so the hiding is reproducible and `--tags verify` proves it, instead of an edit a later seed of the config would lose. Each play of the fleet appends to that list and never replaces it, so the hiding of one server survives the play of another |
| A second sub-agent, `github-specialist`, keeps every `github__` tool | `github-reviewer` reports and stops, and the write work a comment, an issue or a merge needs still has to land somewhere. One agent owns the server and reports the change, the other reviews through it: the tools live in two sub-agents and in no primary agent |
| `github_mcp_agents_builtin_disabled` repeats the builtin `preview_file_change` | A config list *replaces* the builtin one, so writing `github` alone silently re-enabled the preview tool the builtin `code` agent disables. The play writes the two together, and `--tags verify` fails when a builtin name goes missing |
| A static rule of the `archi` plugin carries the instruction to delegate | Hiding a tool tells an agent what it cannot do and nothing about where to go: the first run of this play had the `code` agent try `gh`, then `curl` with the token of the environment. `eca/plugins/archi/rules/delegation.md` names `github-specialist` and forbids the way around, and it is a *static* rule because a path-scoped one is only a catalogue entry the agent has to fetch |
| The plugin is the only GitHub path for an agent | The owner's decision: the `mcp-bash` issue tools are temporary. `mcp` is out of scope, so nothing here edits them, and nothing here names them as the way to work |
| `.env` stays empty | The token comes from `.emacs` through the environment of ECA, so no secret enters a tracked file and the manifest stays publishable |
| `.gitignore` ignores `.env*`, `.ansible/` and `*.retry` | The scanner reads a `.env` line as a PE3 credential access, which is a false positive but a high one; the glob still ignores every local env file. `.ansible/` and `*.retry` are what `ansible-lint` writes, and both siblings ignore them |
| The write guard of the play is a deny list | The read tools stay declared in one place, the manifest. The play only refuses a name it knows to mutate, and that list carries the backward-compatible aliases upstream keeps (`create_issue`, `add_sub_issue`, `create_pull_request_review`, the reaction tools) and the remote-only `create_pull_request_with_copilot`, since a guard that knows the current names alone passes the ones a release renames |
| Three read tools stay out of the allow list | `find_duplicate` ships behind the `duplicate_detection` feature flag, and `issue_artifact_read` and `issue_dependency_read` have no snapshot upstream, so none of them registers with `X-MCP-Toolsets: all`. A pre-approval of a name that never appears proves nothing; add one once a live `tools/list` shows it |
| The allow list is compared with a list of names in the play | A rename upstream leaves a name in the allow list that no tool answers, and a read tool the server adds stays un-pre-approved. Neither shows until a human diffs the live `tools/list`. The play declares every read name once, in `github_mcp_read_tools`, and `--tags verify` fails when the two sides differ |
| The reads GitHub answers with a model ask | `~/git/eca/plugins/archi/rules/archi.md` fixes the rule for every plugin: a read that transmits its input to a third-party model asks. The Copilot spaces, the Copilot tasks, the automations they run, `search_issues` and `semantic_issue_similarity_search` sit in `ask`, and the play asserts that `ask` holds those names alone and that none of them entered `allow` |
| Two `preToolCall` hooks, `git-credential-guard-shell` and `git-credential-guard-tool`, deny a git call that reaches a remote without `-c credential.helper=` | The global `credential.helper=netrc` decrypts `~/.authinfo.gpg` with `gpg`, and that passphrase prompt takes over the terminal the editor runs in: the editor breaks and the call fails anyway on `gpg: decryption failed: Bad session key`. A plain `git ls-remote` from an agent did exactly that. A rule cannot carry the constraint — a rule matches a file, and no file of the fleet is in scope — and prose in a skill is not enforcement, so `hooks/git-credential-guard.sh` stops the call before git starts, one hook per tool it guards, `eca__shell_command` and `eca__git`. Any replaced helper in the line passes it, so the form of `github:push` step 3 is allowed as it stands. It is best effort: a remote reached through a script, a Makefile or an alias is invisible to it |

## Invariants

- **Valid JSON everywhere**: `jq empty` passes on every `.json` of the repository. A broken manifest resolves the whole plugin source to nothing.
- **The playbook lint passes**: `ansible-lint .` exits `0` under the `safety` profile of `.ansible-lint`, and `yamllint -c .yamllint .` prints nothing. 
- **`--syntax-check` passes**: `ansible-playbook --syntax-check install/github_mcp.yaml` and `--syntax-check install/github_dashboards.yaml` before every run.
- **`--tags verify` passes and changes nothing**: every task of that block reads. The play outside it writes one file, `<XDG_CONFIG_HOME|~/.config>/eca/config.json`, seeding it from `~/git/emacs/conf/eca/config.json` when it is absent, adding `plugins.github-local.source` and `github` to `plugins.install`, and writing `agent.<id>.disabledTools` for every agent of `github_mcp_agents_hidden_from`; a second run and a `--check` run write nothing.
- **The `github` server is hidden from the `code` agent**: `agent.code.disabledTools` carries both `github` and the builtin `preview_file_change`, the play writes the two together, and `--tags verify` fails when either name is missing.
- **The library gate passes**: `/root/git/shell/code/my_warp.sh --lib github -s` prints nothing, and its suite runs through `-b '<filter>'`, never a raw binary.
- **The dashboard stays valid**: `jq empty install/dashboards/github.json` passes, every panel id is non-zero and unique, and no panel overlaps another on the 24-column grid.
- **The manifest declares the hosted server alone**: `mcpServers.github` carries the url, the two headers and no `command` and no `args`.
- **The allow list holds exactly the read tools the play declares**: `github_mcp_read_tools` in `install/github_mcp.yaml` and the allow list carry the same names, every name is prefixed `github__`, none of the published mutation tools appears, and no read a model answers is in it.
- **The token variable has one spelling**: `GITHUB_PERSONAL_ACCESS_TOKEN`, read as `${env:GITHUB_PERSONAL_ACCESS_TOKEN}` in `eca.json` and named by `github_mcp_token_variable` in the play, which asserts the header of the manifest.
- **No secret in a tracked file**: `.gitignore` ignores every `.env*` file, and a token found in a tracked file is a defect, not a convenience.
- **The hook parses, passes `shellcheck` and answers in ECA's contract**: `bash -n` and `shellcheck` on `plugins/github/hooks/git-credential-guard.sh` are silent, `jq empty` passes on `plugins/github/hooks/hooks.json`, and a payload on stdin is denied or allowed as the `preToolCall` reference of ECA's `hooks` documentation describes, `{"approval":"deny",…}` on a git call that reaches a remote without a replaced helper and silence on a local one.
- **The rules directory stays empty**: the plugin scopes no file of the fleet.

## Prerequisites

See README.md

## Configuration

| Variable | Read by | Purpose |
|----------|---------|---------|
| `GITHUB_PERSONAL_ACCESS_TOKEN` | the ECA process, through `plugins/github/eca.json` | the bearer of the hosted server, and the identity every tool answers with |

- The token is exported by `.emacs` in the account that runs ECA.
- `.env` is sourced from `.bashrc`, git-ignored, and holds no secret.
- The toolsets are configuration, not a variable: they live in the `X-MCP-Toolsets` header of `eca.json`.

## External Access

| Component | Reaches | Through |
|-----------|---------|---------|
| the `github` MCP server | `api.githubcopilot.com` | HTTPS, with the token of `GITHUB_PERSONAL_ACCESS_TOKEN` as a bearer |
| the hosted server | `api.github.com`, on the owner's behalf | the token the bearer carries |
| `install/github_mcp.yaml` | nothing | no network: the verify block reads the disk, and the play writes `<XDG_CONFIG_HOME\|~/.config>/eca/config.json`, seeded from `~/git/emacs/conf/eca/config.json` when absent |
| `install/github_dashboards.yaml` | the `grafana_server` guest | SSH, `ansible.builtin.copy` |
| `code/lib_github.sh` | the remote of each managed project, `api.github.com`, the OTLP receiver of the fleet | `git fetch` with `AI_GITHUB_TOKEN`, `_curl`, `_send_otel_notification` |
| `github__get_job_logs` | the logs of a workflow job, which is the largest body this plugin downloads | the hosted server, with `tail_lines` to bound it |

- The plugin itself reaches no endpoint: only the server dials GitHub.
- A read sends the token and the query. A write sends the content the owner approved.
- The status command reads the projects and sends one record per project: it stages, commits and pushes nothing.

## Documentation

- When editing any md file, NEVER explain how something works but explain HOW TO USE it.
- `README.md` explains the verification and the plugin usage.
- `plugins/github/README.md` lists the components and their requirements.
- The information contained in AGENTS.md and README.md must not be redundant.
- A new plugin component gets a row in the table of `plugins/github/README.md`.
- The playbook carries no comment header: a design decision gets a row in the table above, not a paragraph of YAML comments.
- A skill that acts on GitHub names the tool it calls, as `review` names `github__pull_request_read`.

## Testing

See README.md

## Git Workflow

- Commit only when asked. Never push.
- Stage only the changed files. No `git add .`.
- `.env` is ignored: if it shows up in `git status`, the `.gitignore` regressed.

## Recommendations

1. First run after the registration: `/doctor` reports an `mcpServers` key ECA does not read, and `github__get_me` proves the start, the header and the endpoint at once. Add `"type": "http"` to `eca.json` only if `/doctor` asks for it — nothing in this repository proves that ECA accepts a `url` entry without it.
2. Re-check the tool names after a server release: the hosted endpoint is upgraded by GitHub, and a renamed tool leaves its old name in the allow list as an alias for a while. `github__get_me` plus a `tools/list` from `/github:troubleshoot` settles it.
2. Add a read tool to the allow list only once it answers, and add its name to `github_mcp_read_tools` in the same edit: the play refuses the two lists apart. Never add a write tool to it: a pre-approved merge is one prompt away from an accident.
3. Check the global ECA config before renaming the plugin or the server: the server name prefixes every tool name quoted by a skill and the sub-agent.
4. Keep the token a classic PAT: a fine-grained one hides nothing, so a missing permission turns into a failure in the middle of a task instead of a tool that is not there.
