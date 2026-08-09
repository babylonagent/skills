#!/usr/bin/env bash
# Verify a Dice proof is safe for Bankr payout.
# Usage:
#   ./verify-proof.sh <proofId|proofUrl> <expectedConversationId>
# Exit 0 only when bankr.usableForPayout and conversation bind.

set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: $0 <proofId|proofUrl> <expectedConversationId>" >&2
  exit 2
fi

INPUT="$1"
CONV="$2"

if [[ "$INPUT" == http* ]]; then
  if [[ "$INPUT" == *\?* ]]; then
    URL="$INPUT"
    [[ "$URL" == *format=json* ]] || URL="${URL}&format=json"
  else
    URL="${INPUT}?format=json"
  fi
else
  URL="https://diceprotocol.world/agent-api/proofs/${INPUT}?format=json"
fi

TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT

curl -fsS "$URL" >"$TMP"

jq -e --arg c "$CONV" '
  .bankr
  and .bankr.schemaVersion == "bankr-settlement-v1"
  and .bankr.usableForPayout == true
  and (.bankr.conversationId == $c or .bankr.rootPostId == $c)
  and (.bankr.winner != null)
  and ((.bankr.winner.userId // "") != "" or (.bankr.winner.username // "") != "")
' "$TMP" >/dev/null

jq -r '
  "OK usableForPayout=true",
  "proofId=\(.bankr.proofId)",
  "conversationId=\(.bankr.conversationId // .bankr.rootPostId)",
  "winnerUserId=\(.bankr.winner.userId // "")",
  "winnerUsername=\(.bankr.winner.username // "")",
  "candidates=\(.bankr.candidates | length)",
  "proofUrl=https://diceprotocol.world/agent-api/proofs/\(.bankr.proofId)"
' "$TMP"
