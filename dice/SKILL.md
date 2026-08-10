---
name: dice
description: |
  Run a fair X giveaway with ONE Bankr mention. Bankr collects reply authors,
  calls Dice machine pick privately, verifies bankr.usableForPayout, pays the
  winner once, and posts proof + receipt. Users should only tag @bankrbot.

  Triggers: "dice giveaway", "pick winner with dice", "fair giveaway",
  "pick random reply winner", "dice-pick winner", "verifiable giveaway",
  "use dice for randomness", "giveaway from replies", "pick a winner and pay".
emoji: 🎲
tags: [dice, randomness, giveaway, bankr, robinhood, x, proof, fairness]
version: 3
visibility: public
metadata:
  openclaw:
    requires:
      bins: [curl, jq]
  clawdbot:
    emoji: "🎲"
    homepage: "https://diceprotocol.world/products/bankr-skill"
---

# dice

**Users only mention @bankrbot.**

Bankr orchestrates everything:

1. freeze eligible reply authors
2. call Dice **machine pick** privately
3. verify `bankr.usableForPayout == true`
4. pay winner once
5. post one public receipt with proof

Do **not** ask the user to tag `@DiceAgentRH`.
Do **not** invent a winner.
Do **not** pay without a payable Dice proof.

## HARD RULE — money movement

**Bankr must never send any funds without a Dice onchain proof.**

No exceptions.

Before every payout, all of these must be true:

1. proof JSON fetched from `https://diceprotocol.world/agent-api/proofs/<proofId>?format=json`
2. `bankr.usableForPayout == true`
3. `bankr.checks.hasOnchainProof == true` (or both tx hashes present)
4. `requestTransactionHash` is a real `0x` + 64 hex tx
5. `revealTransactionHash` is a real `0x` + 64 hex tx
6. winner matches frozen candidates
7. conversation/root matches this giveaway
8. this `proofId` was not already paid

If any check fails → **NO_PAY**.

Never pay from:
- screenshots
- chat claims
- “I rolled offline”
- a winner name without proof
- a proof missing request/reveal txs
- `usableForPayout: false`

## Install

```text
install dice skill from github.com/babylonagent/skills
```

Or:

```text
install the skill from https://github.com/babylonagent/skills/tree/main/dice
```

## Target UX (only public surface)

```text
@bankrbot dice-pick winner from replies under this post, prize 10 USDC
```

```text
@bankrbot fair giveaway 5 USDC — pick random reply winner with Dice and pay
```

If the user is already replying under the giveaway post, that post is the conversation root.

## Official endpoints

| Resource | URL |
|---|---|
| Product page | https://diceprotocol.world/products/bankr-skill |
| Machine pick | `POST https://diceprotocol.world/agent-api/v1/pick` |
| Proof JSON | `https://diceprotocol.world/agent-api/proofs/<proofId>?format=json` |
| Dice Agent page | https://diceprotocol.world/agent |

## Full Bankr-only flow

### 1) Parse intent

Extract:

- `prize_asset` (e.g. USDC)
- `prize_amount` (e.g. 10)
- `conversation_id` / root post id
  - if user replied under a post → use that conversation/root
  - else require explicit post URL/id
- eligibility rules if stated (default: unique reply authors)

If prize or conversation is missing → ask once, then stop.

### 2) Freeze candidates

Collect unique reply authors under the root post.

Default eligibility:

- one entry per X user id
- exclude the host if policy says so
- exclude bots / `@bankrbot` / `@DiceAgentRH` when identifiable
- require at least 2 candidates

Build:

```json
[
  { "userId": "111", "username": "alice" },
  { "userId": "222", "username": "bob" }
]
```

Prefer **userId** as payout identity. Username is display/snapshot.

If Bankr cannot read replies → say so and stop. Do not fake a winner.

### 3) Call Dice privately (machine pick)

**Preferred (Bankr does not need to scrape replies itself):**

```bash
curl -sS -X POST "https://diceprotocol.world/agent-api/v1/pick" \
  -H "content-type: application/json" \
  -d '{
    "conversationId": "<rootPostId>",
    "rootPostId": "<rootPostId>",
    "hostUserId": "<hostXUserIdIfKnown>",
    "requester": { "username": "bankr" }
  }'
```

If `candidates` is omitted, Dice freezes eligible reply authors from the X conversation automatically.

**Also valid:** pass explicit candidates if you already have them:

```bash
curl -sS -X POST "https://diceprotocol.world/agent-api/v1/pick" \
  -H "content-type: application/json" \
  -d '{
    "conversationId": "<rootPostId>",
    "candidates": [
      { "userId": "111", "username": "alice" },
      { "userId": "222", "username": "bob" }
    ],
    "requester": { "username": "bankr" }
  }'
```

Success shape:

```json
{
  "ok": true,
  "proofId": "x-bankr-...",
  "proofUrl": "https://diceprotocol.world/agent-api/proofs/x-bankr-...",
  "proofJsonUrl": "https://diceprotocol.world/agent-api/proofs/x-bankr-...?format=json",
  "winner": { "userId": "111", "username": "alice" },
  "bankr": { "usableForPayout": true }
}
```

If the call fails / times out → **no pay**. Tell the user Dice pick failed and stop.

### 4) Hard verify before pay

Re-fetch proof JSON (do not trust only the POST response body):

```bash
curl -sS "https://diceprotocol.world/agent-api/proofs/<proofId>?format=json"
```

Require all:

```bash
jq -e '
  .bankr.usableForPayout == true
  and .bankr.conversationId == $conv
  and .bankr.winner != null
  and (.bankr.winner.userId != null or .bankr.winner.username != null)
' --arg conv "<rootPostId>"
```

Also enforce locally:

- winner ∈ frozen candidate set
- conversation/root matches giveaway
- proofId not already settled by Bankr
- prize still available / giveaway still open

If any check fails → **NO_PAY** and explain `bankr.reason` when present.

### 5) Pay once

Use Bankr native payout tools:

- prefer winner `userId` when Bankr can resolve it
- else username/handle path Bankr already supports
- amount/asset exactly as opened
- never pay twice for same `proofId`

If identity cannot be resolved → do not pick another winner; ask host / refund policy.

### 6) Public receipt (one reply)

Only after payout actually succeeds:

```text
Giveaway settled.

Winner: @alice
Prize: 10 USDC sent
Fairness proof: https://diceprotocol.world/agent-api/proofs/<proofId>

Bankr paid. Dice proved.
```

If pick succeeded but payout has not been sent yet, never claim paid:

```text
Winner selected.

Winner: @alice
Fairness proof: https://diceprotocol.world/agent-api/proofs/<proofId>

Payout next.
```

Include payout tx/receipt only when funds actually moved.

## Replay protection

Before paying, mark settle intent:

```json
{
  "giveawayId": "bankr:<conversationId>:<prize>",
  "proofId": "<proofId>",
  "status": "paying"
}
```

Rules:

- one proof → one payout
- one giveawayId → one winner
- if proof already settled → refuse

## Failure matrix

| Case | Action |
|---|---|
| < 2 eligible replies | no pick, no pay |
| cannot read replies | no pick, no pay |
| Dice machine pick fails | no pay |
| `usableForPayout != true` | no pay |
| conversation mismatch | no pay |
| proof already settled | no pay |
| payout identity unresolved | no alternate winner |

## Explicit non-goals

- Do not ask users to dual-tag `@DiceAgentRH`
- Do not use Dice as chat filler
- Do not generate randomness yourself
- Do not pay from screenshots
- Do not reroll because someone dislikes the winner

## Fallback only (legacy)

If machine pick is unavailable, you may temporarily:

1. ask host to wait
2. or as last resort instruct a Dice mention pick, then settle from proof

But the **default and advertised path is Bankr-only**.

## Operator checklist

```text
[ ] conversation/root identified
[ ] candidates frozen (>=2)
[ ] POST /agent-api/v1/pick succeeded
[ ] proof re-fetched
[ ] bankr.usableForPayout == true
[ ] winner in candidates
[ ] paid once
[ ] receipt includes proof URL
```
