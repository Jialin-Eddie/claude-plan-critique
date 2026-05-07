# plan-critique

A Claude Code skill that runs a **three-agent draft-and-discuss** loop on any
non-trivial plan or design.

Claude drafts. Codex CLI and Gemini CLI critique it independently. Then all
three exchange critiques and the chairman (Claude) synthesizes a final
consolidated plan with a quorum gate — if both reviewers reject the draft, the
plan is forced into revision.

The point is to **catch what Claude missed**, not to rubber-stamp.

## Why this skill

Single-model planning has predictable blind spots: every model has assumptions
it doesn't flag because they feel obvious. A different model family reading the
same plan from scratch catches a startling amount of what the author missed.
Three independent passes + a structured discussion phase is empirically much
sharper than one.

## Requirements

- [Claude Code](https://claude.com/claude-code)
- [`codex` CLI](https://github.com/openai/codex) — logged in
- [`gemini` CLI](https://github.com/google-gemini/gemini-cli) — logged in
- Bash (Windows: Git Bash / WSL works)

## Install

Clone into your user-level Claude skills directory:

```bash
git clone https://github.com/<you>/claude-plan-critique.git \
  "$HOME/.claude/skills/plan-critique"
```

That's it. Restart Claude Code. The skill will auto-register and trigger on
phrases like "/critique", "review my plan", "second opinion", "三人审".

## Usage

Just describe a plan or design and ask Claude to critique it:

> "Review my caching strategy: I want to add a 5-minute TTL Redis layer in
> front of the user-profile endpoint."

Or invoke explicitly:

> /plan-critique

The skill will:

1. **Round 1** — Claude drafts the plan (or accepts yours), then dispatches it
   to Codex and Gemini in parallel for independent critique.
2. **Quorum gate** — if both reviewers approve, skip the discussion phase.
3. **Round 2** — Each reviewer sees the other's critique. They update their
   verdict, agree where right, push back where wrong.
4. **Synthesis** — Claude consolidates everything into a final verdict and
   (if needed) a Plan v2.

All transcripts land in `~/.claude/skills/plan-critique/sessions/<project>_<task>_<timestamp>/`
for replay.

## Output schema

Every critique uses a strict format so the synthesis can compare them:

```
- Verdict: APPROVE / REVISE / REJECT
- Top 3 issues (each: "Step N: <issue> — <why>")
- One concrete suggestion for the highest-priority issue
- Confidence: HIGH / MEDIUM / LOW
```

The final synthesis produces:

```
- TL;DR (ship as-is / ship with changes / scrap and redo)
- Consensus issues (all three agree)
- Divergent issues (with chairman's judgment)
- Required changes in priority order
- Plan v2 if changes are needed
- Confidence: HIGH / MEDIUM / LOW
```

## Inspiration

This skill borrows ideas from several projects worth acknowledging:

- [yogirk/agent-council](https://github.com/yogirk/agent-council) — the
  "chairman + members" panel pattern.
- [99xAgency/GodModeSkill](https://github.com/99xAgency/GodModeSkill) — the
  quorum/verdict schema and force-revise gate.
- [openai/codex-plugin-cc](https://github.com/openai/codex-plugin-cc) — the
  `/codex:adversarial-review` command shape.
- [garrytan/gstack](https://github.com/garrytan/gstack) — high-quality
  second-opinion prompt style.

The novel piece here: a **two-round discussion** where reviewers see each
other's critiques and update their verdicts before the chairman synthesizes —
this catches the "both reviewers raised different valid points but neither saw
the other's" failure mode.

## Failure modes worth knowing

- **Both reviewers approve a flawed plan**: trust your gut as chairman, add a
  minority report. Reviewers can be too generous; the chairman has veto.
- **One CLI fails** (auth, rate limit, network): the dispatch helper degrades
  to 1-vs-1; the synthesis flags reduced confidence.
- **Codex auth errors** (`model not supported`): the dispatch helper uses the
  model from `~/.codex/config.toml`. Run `codex login` and verify your account
  has access to the configured model.

## License

MIT
