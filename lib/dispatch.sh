#!/usr/bin/env bash
# _trio_lib/dispatch.sh — Bash helper for trio-council and plan-critique skills.
#
# Spawns codex CLI + gemini CLI in parallel against the same prompt file,
# writes their output into the given session dir.
#
# Usage:
#   dispatch.sh <prompt_file> <session_dir> [tag]
#
# Where:
#   prompt_file  — path to a markdown file containing the full prompt
#   session_dir  — directory to write codex.md and gemini.md
#   tag          — optional filename suffix (e.g. "round1"), default empty
#
# Exit codes:
#   0  both succeeded
#   1  bad arguments
#   2  one CLI failed (the other's output is still written)
#   3  both CLIs failed
#
# Notes:
#   - Codex model comes from ~/.codex/config.toml (currently gpt-5.5).
#   - Uses --skip-git-repo-check so it works in any directory (incl. Windows).
#   - Both CLIs read prompt from stdin to avoid Windows path-escape issues.

set -uo pipefail

if [ "$#" -lt 2 ]; then
  echo "usage: dispatch.sh <prompt_file> <session_dir> [tag]" >&2
  exit 1
fi

PROMPT_FILE="$1"
SESSION_DIR="$2"
TAG="${3:-}"
[ -n "$TAG" ] && TAG="_${TAG}"

if [ ! -f "$PROMPT_FILE" ]; then
  echo "dispatch.sh: prompt file not found: $PROMPT_FILE" >&2
  exit 1
fi
mkdir -p "$SESSION_DIR" || { echo "dispatch.sh: cannot create $SESSION_DIR" >&2; exit 1; }

CODEX_OUT="${SESSION_DIR}/codex${TAG}.md"
GEMINI_OUT="${SESSION_DIR}/gemini${TAG}.md"
CODEX_LOG="${SESSION_DIR}/codex${TAG}.log"
GEMINI_LOG="${SESSION_DIR}/gemini${TAG}.log"

# Codex (background)
(
  codex exec --skip-git-repo-check \
    --output-last-message "$CODEX_OUT" - < "$PROMPT_FILE" \
    > "$CODEX_LOG" 2>&1
  echo "$?" > "${SESSION_DIR}/.codex${TAG}.rc"
) &
CODEX_PID=$!

# Gemini (background)
(
  gemini -p "$(< "$PROMPT_FILE")" > "$GEMINI_OUT" 2> "$GEMINI_LOG"
  echo "$?" > "${SESSION_DIR}/.gemini${TAG}.rc"
) &
GEMINI_PID=$!

wait "$CODEX_PID"
wait "$GEMINI_PID"

CODEX_RC=$(cat "${SESSION_DIR}/.codex${TAG}.rc" 2>/dev/null || echo 99)
GEMINI_RC=$(cat "${SESSION_DIR}/.gemini${TAG}.rc" 2>/dev/null || echo 99)

# Validate non-empty output (CLI can exit 0 but write nothing on auth error)
[ -s "$CODEX_OUT"  ] || CODEX_RC=98
[ -s "$GEMINI_OUT" ] || GEMINI_RC=98

echo "codex: rc=$CODEX_RC -> $CODEX_OUT"
echo "gemini: rc=$GEMINI_RC -> $GEMINI_OUT"

if [ "$CODEX_RC" -ne 0 ] && [ "$GEMINI_RC" -ne 0 ]; then
  echo "dispatch.sh: BOTH CLIs failed. See $CODEX_LOG and $GEMINI_LOG" >&2
  exit 3
fi
if [ "$CODEX_RC" -ne 0 ] || [ "$GEMINI_RC" -ne 0 ]; then
  echo "dispatch.sh: one CLI failed (degraded quorum)" >&2
  exit 2
fi
exit 0
