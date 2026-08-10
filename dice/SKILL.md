---
name: dice
description: |
  Fair X giveaways with ONE Bankr mention. On "dice-pick", Bankr immediately
  calls Dice machine pick with the conversation/root post id. Dice freezes
  reply authors and picks the winner onchain. Bankr verifies the proof, pays
  once, and posts receipt. Users only tag @bankrbot.

  Triggers: "dice-pick", "dice pick", "pick winner with dice", "fair giveaway",
  "pick random reply winner", "verifiable giveaway", "giveaway from replies",
  "use dice for randomness", "pick a winner and pay".
emoji: 🎲
tags: [dice, randomness, giveaway, bankr, robinhood, x, proof, fairness]
version: 5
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

## Product rule

**Users only say (as a reply under the giveaway post):**

```text
@bankrbot dice-pick winner from replies under this post, prize 10 USDC
```

That must just work.

**Never ask users for:**
- X status URLs
- candidate lists
- website hops
- tagging `@DiceAgentRH`
- multi-step operator instructions

If this mention is a reply under the giveaway post, that parent conversation/root is the entry pool. Dice reads that post’s replies (same capability as a direct `@DiceAgentRH` pick-from-replies on TL).

## Correct ownership

| Step | Who |
|---|---|
| Freeze reply authors | **Dice** |
| Onchain random pick | **Dice** |
| Proof | **Dice** |
| Verify proof | **Bankr** |
| Pay winner | **Bankr** |
| Public receipt | **Bankr** |

Bankr must **not** try to scrape/freeze candidates first and fail.
Bankr must **not** ask the user to tag `@DiceAgentRH`.
Bankr must **not** invent a winner.
Bankr must **not** pay without Dice onchain proof.

## HARD RULE — money

**Never send funds without a Dice onchain proof.**

Before payout, all must be true:

1. proof JSON from `https://diceprotocol.world/agent-api/proofs/<proofId>?format=json`
2. `bankr.usableForPayout == true`
3. `bankr.checks.hasOnchainProof == true` (request + reveal txs present)
4. winner present
5. conversation/root matches this giveaway
6. this `proofId` not already paid

If any fail → **NO_PAY**.

## Install

```text
install dice skill from github.com/babylonagent/skills
```

## Default flow (always this)

### 1) Parse the one-liner

From the one public line (reply under the giveaway post):

```text
@bankrbot dice-pick winner from replies under this post, prize 10 USDC
```

Extract:

- prize amount + asset
- target post = **parent conversation/root of this Bankr mention**
  - if user said "under this post" and this is a reply, use that parent root
  - never use the Bankr command tweet itself as the entry pool
  - never ask the user for links/URLs/candidate lists

Do **not** stop to locally enumerate replies first.

### 2) Call Dice immediately (Dice freezes + picks)

Pass the target post id (or the whole command text in `text` / `sourceText` so Dice can extract the status URL):

```bash
curl -sS -X POST "https://diceprotocol.world/agent-api/v1/pick" \
  -H "content-type: application/json" \
  -d '{
    "conversationId": "<rootPostIdOrStatusUrl>",
    "rootPostId": "<rootPostIdOrStatusUrl>",
    "text": "<full user command text>",
    "hostUserId": "<hostXUserIdIfKnown>",
    "requester": { "username": "bankr" }
  }'
```

Notes:

- **Do not pass `candidates` by default.**
- Dice extracts status URLs from `text` / `conversationId` / `url`.
- Dice auto-freezes eligible reply authors from that X conversation.
- Dice runs onchain randomness and returns proof + winner.

If Dice returns `TOO_FEW_CANDIDATES` → tell user there aren’t enough eligible replies yet on **that** post. No pay.
If Dice call fails → say pick failed. No pay. Do not invent winners.

### 3) Re-fetch and verify proof

```bash
curl -sS "https://diceprotocol.world/agent-api/proofs/<proofId>?format=json"
```

Require:

```bash
jq -e '
  .bankr.usableForPayout == true
  and .bankr.checks.hasOnchainProof == true
  and .bankr.winner != null
  and (.bankr.conversationId == $conv or .bankr.rootPostId == $conv)
' --arg conv "<rootPostId>"
```

### 4) Pay once

Pay `bankr.winner` exactly once:

- prefer `winner.userId`
- else username/handle path Bankr supports
- exact prize amount/asset from the request

### 5) Public receipt

**Always @-tag the winner handle** so X notifies them.

- Use `winner.username` with a leading `@`
- Never print a bare handle like `Glass2906`
- Always use the full proof URL (not a truncated path)

Only after payout succeeds:

```text
Giveaway settled.

Winner: @alice
Prize: 10 USDC sent
Fairness proof: https://diceprotocol.world/agent-api/proofs/<proofId>

Bankr paid. Dice proved.
```

If pick succeeded but pay not sent yet, never claim paid:

```text
Winner selected.

Winner: @alice
Fairness proof: https://diceprotocol.world/agent-api/proofs/<proofId>

Payout next.
```

## Anti-patterns (do not do)

- “no reply candidates” after only local scrape, without calling Dice
- asking user for candidate lists
- asking user to tag DiceAgentRH
- dual-step public ceremony
- paying before proof verify
- rerolling because someone dislikes the winner
- printing winner without `@` (they won’t get notified)
- truncating the proof URL

## Optional advanced path

If Bankr already has a trusted candidate list, it may pass `candidates[]` to `/v1/pick`.
Default path remains: **conversationId only → Dice freezes + picks**.

## Endpoints

| Resource | URL |
|---|---|
| Product | https://diceprotocol.world/products/bankr-skill |
| Machine pick | `POST https://diceprotocol.world/agent-api/v1/pick` |
| Proof JSON | `https://diceprotocol.world/agent-api/proofs/<proofId>?format=json` |

## Operator checklist

```text
[ ] root/conversation id known
[ ] POST /v1/pick with conversationId (no local freeze-first)
[ ] Dice returned proof + winner
[ ] proof re-fetched
[ ] usableForPayout == true
[ ] hasOnchainProof == true
[ ] paid once
[ ] receipt includes proof URL
```
