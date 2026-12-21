# github (ECA plugin)

Personal ECA plugin for GitHub: the hosted GitHub MCP server, six skills and three sub-agents.
It is for anyone who reads, reviews and writes GitHub issues and pull requests from inside ECA, with no local server to install.

## Components

| Path | Role |
|------|------|
| `.eca-plugin/plugin.json` | the plugin name alone, `github`, which the loader prefixes every tool and every skill with |
| `eca.json` | MCP server `github`, hosted at `https://api.githubcopilot.com/mcp/` with the token header and `X-MCP-Toolsets: all`, plus the allow list that pre-approves the read tools and the `ask` list of the reads a model answers |
| `skills/query/` | search and read repositories, code, commits, files and releases |
| `skills/triage/` | read, list and act on issues |
| `skills/issue/` | read one issue, its comments, its labels and its hierarchy |
| `skills/review/` | review a pull request, its reviews, its threads and its checks |
| `skills/push/` | push local commits with the token of the environment, and list what is unpushed |
| `skills/troubleshoot/` | diagnose the plugin: the verify block, the endpoint probe, the journal, the `commit-status` dashboard over 90 days |
| `agents/github-implementer.md` | the write side: the issue, comment, label, branch, file or pull request one task names, never a write of its own decision |
| `agents/github-reviewer.md` | read-only pull request and issue reviewer |
| `agents/github-specialist.md` | the GitHub operator: every `github__` tool, with the edit tools of the checkout disabled |
| `hooks/` | `git-credential-guard-shell` and `git-credential-guard-tool`: two `preToolCall` hooks, on `eca__shell_command` and `eca__git`, that deny a git call reaching a remote through the helper that decrypts the owner's `~/.authinfo.gpg` |

## Usage

- The six skills are reached under the plugin name, one per directory of `skills/`: `/github:query`, `/github:triage`, `/github:issue`, `/github:review`, `/github:push`, `/github:troubleshoot`.
- `/github:review github/github-mcp-server 12` reviews a pull request: diff, changed files, review threads, CI.
- `/github:issue github/github-mcp-server 12` reads one issue: comments, labels, hierarchy, URL.
- `/github:push` lists what each repository holds unpushed, asks, then pushes it with the token of the environment and reads the sha back with `github__get_commit`.
- A git call that would reach a remote through the netrc helper is blocked before it starts, by the `git-credential-guard` hook: that helper decrypts `~/.authinfo.gpg`, and its passphrase prompt takes over the terminal the editor runs in. The denial names the two ways forward, the helper replaced as `github:push` step 3 does it, or a read through the `github__` tools.
- Sub-agents: `github-implementer`, `github-reviewer` and `github-specialist` in the agent picker. `github-implementer` makes the write a task names and leaves it to the reviewer; `github-reviewer` reads and reports; `github-specialist` runs every `github__` tool of the server, so a read, a comment, a review, an issue, a branch, a file or a pull request goes through it.
- `install/github_mcp.yaml` hides the `github` server from the `code` agent, so the tools live in the three sub-agents alone: from the main chat you delegate the GitHub work instead of calling a `github__` tool. The `ask` list still stands, so every write an agent attempts waits for the owner.
- Tools: one name per tool of the server, prefixed `github__`, e.g. `github__pull_request_read`, `github__issue_read`, `github__search_code`.
- The read tools run without a prompt. Every write asks: a comment, a review, a merge, an issue write, a file push.
- Every read tool the server publishes is pre-approved, the ones a model answers aside, and `install/github_mcp.yaml` declares the same names: `--tags verify` fails when the allow list and `github_mcp_read_tools` disagree, so a tool GitHub renames or retires cannot sit in the allow list unanswered.
- The reads GitHub answers with a model ask the owner first: the Copilot spaces, the Copilot tasks, the automations they run, `search_issues` and `semantic_issue_similarity_search` are listed in `ask`, not in `allow`.
- Three read tools stay out of the allow list, and so out of the prompt: `find_duplicate` needs the `duplicate_detection` feature flag, and `issue_artifact_read` and `issue_dependency_read` have no snapshot upstream. A live `tools/list` adds one of them once the server offers it.

## Requirements

- `GITHUB_PERSONAL_ACCESS_TOKEN` in the environment of the ECA process, read through `${env:GITHUB_PERSONAL_ACCESS_TOKEN}`. A classic PAT is expected: the server hides the tools whose scopes it lacks.
- `api.githubcopilot.com` reachable over HTTPS.

## Install

- Run the play from the root of this repository. The server is hosted, so the play registers the plugin in the ECA configuration and verifies the manifest instead of installing a package.
- Restart ECA after the play, or the session keeps its first plugin list.

```shell
ansible-playbook install/github_mcp.yaml
```

- Then check the result: `/plugins` lists `github`, and `/github:` offers its six skills.

## Egress

Every call carries the token to `api.githubcopilot.com`, and the server calls `api.github.com` on your behalf. A read is a read; a write is public on the repository, which is why the allow list pre-approves none of them.

- A Copilot read is not a read of the repository alone: the question leaves for a model of GitHub, which is why those tools ask although they change nothing.

## Testing

See [README.md](../../README.md#testing).

- `--tags verify` scans the plugin root `plugins/github` with `skillspector`, not the whole repository, and fails on the score band, the accepted findings and the partially inspected files that `install/github_mcp.yaml` declares as its `github_mcp_scan_*` variables.
- The only findings it accepts are the four `E1 External Transmission` that name `api.githubcopilot.com`: one in `README.md`, one in `eca.json` and two in the `troubleshoot` skill. The comparison is exact, finding by finding: a fifth finding, a changed value, or one of the four gone, fails the play, whatever it scores.
- The only files it accepts as partially inspected are `hooks/git-credential-guard.sh` and `hooks/hooks.json`, for the `static_parse_limit` and the `opaque_content` of the bounded static scanner, and at most two such files. A file the scan leaves uninspected fails the play.
- The repository readme runs `skillspector scan . --no-llm` instead, which reads the whole repository, `code/lib_github.sh` included: the target of the play is the plugin root alone.

## Sources

- https://github.com/github/github-mcp-server
- https://docs.github.com/en/copilot/how-tos/provide-context/use-mcp/set-up-the-github-mcp-server
- https://eca.dev/config/tools/
