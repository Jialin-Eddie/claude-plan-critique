---
name: plan-critique
description: |
  Three-agent draft-and-discuss. Claude drafts a plan; Codex CLI and Gemini CLI
  critique it independently; then all three exchange critiques and the chairman
  (Claude) synthesizes a final consolidated plan. Two-round protocol with quorum
  gate — if both reviewers reject, plan is forced into revision. Use when about
  to commit to a non-trivial design or implementation plan and want a real
  second + third opinion before burning effort.
  Trigger on: "/critique", "/plan-critique", "三人审", "审一下方案", "second opinion",
  "review my plan", "critique this plan", "before I implement".
allowed-tools:
  - Bash
  - Read
  - Write
  - Glob
---

# Plan Critique — Three-Agent Discussion

You (Claude) draft. Codex and Gemini critique. Then all three discuss. You
synthesize the final plan.

This is NOT a one-shot review — it's a two-round structured discussion with a
quorum gate. The point is to *catch what Claude missed*, not to rubber-stamp.

## Inputs

The user has either:
1. Asked you (Claude) to plan something — you'll draft the plan in Round 1.
2. Provided an existing plan they want critiqued — skip Round 1, jump to Round 2.

If unclear, ask once: "Do you want me to draft the plan, or are you bringing one
to be critiqued?"

## Step 0 — Set up session

Before running the bash block, generate `TASK_SLUG`: a 3-5 word kebab-case
summary of the user's question. Examples:
- "review my caching strategy" → `caching-strategy`
- "should I use Redux or Zustand" → `redux-vs-zustand`
- generic / no clear topic → `general`

Then run (replace `<TASK_SLUG>` with what you generated):

```bash
PROJECT_NAME=$(basename "$(git rev-parse --show-toplevel 2>/dev/null || pwd)" | tr ' /\\' '-')
TASK_SLUG="<TASK_SLUG>"
TS=$(date +%Y%m%d-%H%M%S)
SESSION_DIR="$HOME/.claude/skills/plan-critique/sessions/${PROJECT_NAME}_${TASK_SLUG}_${TS}"
mkdir -p "$SESSION_DIR"
echo "SESSION_DIR=$SESSION_DIR"
```

Resolve the dispatch helper once and reuse `$DISPATCH` in later steps:

```bash
DISPATCH=""
for cand in \
  "$HOME/.claude/skills/_trio_lib/dispatch.sh" \
  "$HOME/.claude/skills/plan-critique/lib/dispatch.sh" \
  ; do
  [ -f "$cand" ] && DISPATCH="$cand" && break
done
[ -z "$DISPATCH" ] && { echo "dispatch.sh not found — install plan-critique correctly" >&2; exit 1; }
echo "DISPATCH=$DISPATCH"
```

## Step 1 — Round 1: Claude drafts the plan

Write the plan to `$SESSION_DIR/plan_v1.md` using this structure:

```markdown
# Plan: <title>

## Goal
<one sentence>

## Approach
<2-5 numbered steps>

## Key decisions
- <each decision with the chosen path AND the rejected alternative>

## Risks / unknowns
- ...

## Success criteria
- <what does "done" look like?>
```

If the user brought their own plan, copy or paraphrase it into this structure
and save as `plan_v1.md`. Do not silently rewrite.

## Step 2 — Round 1 critiques (parallel)

Compose `$SESSION_DIR/round1_prompt.md`:

```
You are a senior reviewer. Below is a plan. Your job is to find what's WRONG
with it — not to validate it. Look for:

- Hidden assumptions that won't hold
- Risks the author hasn't named
- Simpler alternatives the author dismissed too fast
- Steps that will break in edge cases
- Scope that's bigger than necessary

Be specific. Cite step numbers. If you fundamentally agree with the plan, say so
in one line and move on — do not invent objections to fill space.

## Output format (strict)
- Verdict: APPROVE / REVISE / REJECT
- Top 3 issues (most important first), each: "Step N: <issue> — <why>"
- One concrete suggestion for the highest-priority issue
- Confidence: HIGH / MEDIUM / LOW

## The plan to critique:

<paste contents of plan_v1.md here>
```

Then dispatch:

```bash
bash "$DISPATCH" \
  "$SESSION_DIR/round1_prompt.md" "$SESSION_DIR" round1
```

This writes `codex_round1.md` and `gemini_round1.md`.

## Step 3 — Quorum gate

Read both critique files and count verdicts:

| Codex | Gemini | Action |
|---|---|---|
| APPROVE + APPROVE | — | Skip Round 2. Go to Step 6 (Claude synthesizes lightly). |
| APPROVE + REVISE | mixed | Run Round 2 — discuss the divergence. |
| REVISE + REVISE | — | Run Round 2. Plan needs revision. |
| REJECT (any) | — | Run Round 2. Plan in trouble. |

If one CLI failed (dispatch returned 2), proceed with the surviving critique
and a 1-vs-1 discussion in Round 2.

## Step 4 — Round 2: cross-critique discussion

Compose `$SESSION_DIR/round2_prompt.md`:

```
The original plan and two independent critiques are below. You've already given
your Round 1 critique. Now you've seen the OTHER reviewer's critique.

Your job in Round 2:
- Do you agree with the other reviewer's points? Which ones?
- Is there an issue you missed that they caught?
- Is there an issue you raised that they reasonably dismissed?
- What's the SINGLE most important thing the plan author must change?

Stay sharp. If you've changed your mind on a point, say so — that's the most
useful thing you can do here.

## Output format (strict)
- Updated verdict: APPROVE / REVISE / REJECT
- Points where you now AGREE with the other reviewer
- Points where you still DISAGREE (and why your view is stronger)
- The single most important required change
- Updated confidence: HIGH / MEDIUM / LOW

## Original plan:
<paste plan_v1.md>

## Round 1 — Codex's critique:
<paste codex_round1.md>

## Round 1 — Gemini's critique:
<paste gemini_round1.md>
```

Dispatch Round 2:

```bash
bash "$DISPATCH" \
  "$SESSION_DIR/round2_prompt.md" "$SESSION_DIR" round2
```

## Step 5 — Claude weighs in (Round 2)

You (Claude) ALSO write a Round 2 response to `$SESSION_DIR/claude_round2.md`
using the same format. As the plan author, you should:
- Concede points where the reviewers are right.
- Push back where you think they're wrong, with specific reasoning.
- Identify the change that would most reduce risk.

Write this BEFORE reading `codex_round2.md` and `gemini_round2.md` if possible
— but in practice you've already read Round 1 critiques to dispatch Round 2.
That's fine. Independence matters most for the FIRST opinions, not for the
discussion.

## Step 6 — Synthesize the final plan

Read all five files:
- `plan_v1.md`
- `codex_round1.md`, `gemini_round1.md`
- `codex_round2.md`, `gemini_round2.md`
- `claude_round2.md`

Produce the consolidated review in chat AND save to
`$SESSION_DIR/final_synthesis.md`:

```markdown
# Plan Critique — Final Verdict

## TL;DR
<one sentence: ship as-is / ship with changes / scrap and redo>

## Consensus issues (all three agree)
- ...

## Divergent issues (where reviewers disagreed)
- **Issue X**: Codex says A. Gemini says B. <Claude's judgment + why>

## Required changes (in priority order)
1. ...
2. ...
3. ...

## Plan v2 (if changes are required)
<the revised plan, structured like plan_v1.md but with required changes applied>

## Confidence
- HIGH: all three agree the plan (v2) is solid
- MEDIUM: agreement on direction, disagreement on details
- LOW: fundamental disagreement — surface to user as a decision point
```

If verdict is unanimous APPROVE in Round 1, this synthesis can be brief — just
say "all three reviewers approved, no changes needed."

## Step 7 — Tell the user

Report:
- Path to `$SESSION_DIR`
- The final synthesis (already shown)
- If revision is required: "Want me to apply Plan v2 now, or do you want to edit
  it first?"

## Failure modes

- **Both Round 1 critiques say APPROVE but you (Claude) suspect a problem**:
  trust your suspicion. Add it explicitly in the synthesis as "minority report".
  Reviewers can be too generous; the chairman has veto.
- **Reviewers agree the plan is wrong but disagree on the fix**: this is a LOW
  confidence outcome. Do NOT pick a fix — surface both options to the user.
- **One CLI fails**: continue with degraded quorum. Note it in the final report.

## Anti-patterns

- Don't summarize the critiques back into vague platitudes ("good points
  raised"). Cite specific issues by step number.
- Don't go to Round 2 if Round 1 is unanimous APPROVE — that's wasting tokens
  to manufacture disagreement.
- Don't let Round 2 turn into agreement theater. If a reviewer caves on every
  point, that's a signal something is off; flag it.
- Don't auto-apply Plan v2 without user confirmation. The skill produces a
  plan, the user ships it.
