# Agent configuration

This repository holds shared rules, skills and hooks for Claude Code and Codex. Rules guide both agents in every project, while skills give them instructions for particular tasks. Hooks respond to Claude Code events.

## Requirements

You'll need macOS, this repository checked out locally, and Claude Code or Codex installed. Claude Code hooks also use `jq`, which you can install with `brew install jq`.

## Install

From the repository root, run:

```bash
scripts/setup.sh
```

With no options, setup finds whichever of Claude Code and Codex is installed and sets up those agents. To choose yourself, pass `--claude`, `--codex` or `--both`.

Setup links this repository's configuration and skills into the agents' home folders, along with Claude Code hooks. It backs up files it replaces with timestamped names. Claude Code skill and hook backups go under `~/.claude/backups/`, Codex skill backups go under `~/.agents/backups/`, and other backups sit beside the original file. See the [setup guide](docs/setup.md) for manual setup steps, and for [what setup can't restore](docs/setup.md#what-setup-cant-restore) when you move to a new machine.

The helper tools for agent mistake logging (`friction`), team messages (`team-send`) and checking document paths (`doc-paths`) are optional. If `uv` or `~/Dev/Repositories/Packages/agent-tools` is missing, setup skips those tools and continues. Setup does not install `cli-style`; maintainers who run the build and validation scripts can install it separately as described in the [setup guide](docs/setup.md).

## Check the install

Run the doctor to see what is installed and what still needs attention:

```bash
scripts/doctor.sh
```

## Choose skills

Setup links every skill by default. Use `scripts/setup.sh --select` to choose skills from an interactive list if you have `fzf`, or use `--exclude writing,apple-stack` to leave out a skill and a group. Use `--include writing,apple-stack` to bring them back, or `--include-all` to clear your saved exclusions. Your choices are saved in `~/.agents/skill-exclusions` and apply to each agent the next time setup runs for it; see the [setup guide](docs/setup.md#install-the-agent-configuration) for details.

For a closer look at what this repository provides, see the [skills guide](docs/skills.md) and [hooks guide](docs/hooks.md). This repository is shared under the [licence](LICENSE).
