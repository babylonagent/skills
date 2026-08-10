---
name: dice
description: |
  Run fair X giveaways with verifiable Dice Protocol randomness.
  Pick a random winner from post replies via @DiceAgentRH, verify the
  proof JSON, then pay only if bankr.usableForPayout is true.

  Triggers: "dice giveaway", "pick winner with dice", "fair giveaway",
  "pick random reply winner", "dice-pick winner", "verifiable giveaway",
  "use dice for randomness", "giveaway from replies".
emoji: 🎲
tags: [dice, randomness, giveaway, bankr, robinhood, x, proof, fairness]
version: 2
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

Fair social giveaways for Bankr agents.

**Bankr faces the user and pays.**  
**Dice freezes candidates, picks onchain, and returns a proof.**  
**Pay only after `bankr.usableForPayout == true`.**

Users should mention **@bankrbot**, not dual-tag bots in free-form English.

## Install

```text
install dice skill from github.com/babylonagent/skills
```

Or:

```text
install the skill from https://github.com/babylonagent/skills/tree/main/dice
```

Path in this repo:

```text
dice/SKILL.md
```

## Official links

| Resource | URL |
|---|---|
| Product page | https://diceprotocol.world/products/bankr-skill |
| Dice Agent | https://diceprotocol.world/agent |
| Dice Agent on X | https://x.com/DiceAgentRH |
| Proof JSON | `https://diceprotocol.world/agent-api/proofs/<proofId>?format=json` |
| Sample proof | https://diceprotocol.world/agent-api/proofs/x-2085953092122456078?format=json |

## One-liner UX

```text
@bankrbot dice-pick winner from replies under this post, prize 10 USDC
```

```text
@bankrbot fair giveaway 5 USDC — pick random reply winner with Dice
```

```text
@bankrbot settle giveaway with proof https://diceprotocol.world/agent-api/proofs/x-...
```

## Core split

| Actor | Job |
|---|---|
| Bankr | parse intent, hold/send prize, replay protection, public receipt |
| Dice Agent | freeze reply authors, onchain pick, proof URL |
| Proof JSON `bankr` object | machine settlement gate |

Bankr must **never** invent the winner when Dice mode is requested.

## End-to-end automated flow (Phase 3)

This is the full agent loop Bankr should run.

### 0) Parse intent

Extract:

- `prize_asset` (e.g. USDC)
- `prize_amount` (e.g. 10)
- `conversation_id` / root post id
  - if user is replying under a post, use that conversation/root
  - else require explicit post URL/id
- optional note / rules

If prize or conversation is missing → ask once, then stop.

### 1) Open giveaway record (local state)

Before picking, Bankr should create an internal giveaway object:

```json
{
  "giveawayId": "<unique>",
  "host": "<x_user_or_wallet>",
  "conversationId": "<root_post_id>",
  "prizeAsset": "USDC",
  "prizeAmount": "10",
  "status": "open",
  "proofId": null,
  "winnerUserId": null,
  "winnerUsername": null,
  "payoutTx": null
}
```

Rules:

- one open giveaway per host+conversation unless host overrides
- do not pay twice for the same `proofId`
- do not pay twice for the same `giveawayId`

### 2) Ensure entries exist

People must reply under the target post.

If Bankr can read replies:

- count unique reply authors excluding host / @bankrbot / @DiceAgentRH
- if zero eligible authors → tell host to wait; do not call Dice

If Bankr cannot read replies:

- still proceed to Dice pick only when host confirms entries are ready
- Dice itself will reject empty sets

### 3) Request Dice pick

Post/reply **in the giveaway conversation**:

```text
@DiceAgentRH pick a random user from replies
```

Accepted equivalents:

```text
@DiceAgentRH pick from replies
@DiceAgentRH pick a random winner from replies
@DiceAgentRH choose random user from replies
```

Important:

- must be under the correct conversation/root post
- must be a real request, not a tutorial list of examples
- Dice freezes unique reply authors (excludes requester + Dice agent)
- max 50 candidates
- recent-search window applies (~7 days)

### 4) Wait for Dice result

Dice replies like:

```text
🏆 Winner: @alice

Verified on Robinhood Chain.
Proof: https://diceprotocol.world/agent-api/proofs/x-<tweetId>
```

Extract `proofId` from the proof URL (`x-<tweetId>`).

If no proof after a reasonable wait:

- do not invent a winner
- report timeout and keep giveaway open / cancel per host policy

### 5) Verify proof (hard gate)

```bash
PROOF_ID="x-<tweetId>"
CONV_ID="<root_post_id>"

curl -fsS "https://diceprotocol.world/agent-api/proofs/${PROOF_ID}?format=json" \
  | jq -e --arg c "$CONV_ID" '
    .bankr.usableForPayout == true
    and (.bankr.conversationId == $c or .bankr.rootPostId == $c)
    and (.bankr.winner != null)
  '
```

### Required checks

Pay only if all are true:

1. HTTP 200 + JSON
2. `.bankr.usableForPayout == true`
3. `.bankr.command == "pick_from_replies"`
4. `.bankr.conversationId` or `.bankr.rootPostId` equals giveaway conversation
5. `.bankr.winner.username` present
6. winner is in `.bankr.candidates`
7. `.bankr.proofId` not already settled by Bankr
8. giveaway still `open`

### Preferred winner identity

1. `.bankr.winner.userId` if non-empty
2. else `.bankr.winner.username`

### 6) Pay winner

Use Bankr native payout tools:

- send `prizeAmount prizeAsset` to the winner identity Bankr can resolve
- prefer X handle payout path Bankr already supports when userId mapping is unavailable
- if payout identity cannot be resolved → do **not** retry with a different random winner; ask host / refund policy

Record:

- `proofId`
- winner userId/username
- payout tx / transfer id
- timestamp

Mark giveaway `settled`.

### 7) Public receipt

```text
Giveaway settled.

Winner: @alice
Prize: 10 USDC sent
Fairness proof: https://diceprotocol.world/agent-api/proofs/x-...

Bankr paid. Dice proved.
```

Always include the proof URL.

## Settle-from-proof only path

If a proof already exists:

```text
@bankrbot settle giveaway with proof https://diceprotocol.world/agent-api/proofs/x-... prize 10 USDC
```

Flow:

1. fetch proof JSON
2. verify `bankr.usableForPayout`
3. bind conversation / host policy
4. pay once
5. post receipt

## bankr settlement object

Every proof JSON includes:

```json
{
  "bankr": {
    "schemaVersion": "bankr-settlement-v1",
    "usableForPayout": true,
    "reason": null,
    "proofId": "x-...",
    "command": "pick_from_replies",
    "conversationId": "...",
    "rootPostId": "...",
    "candidates": [
      { "userId": "111", "username": "bob" },
      { "userId": "222", "username": "carol" }
    ],
    "winner": { "userId": "111", "username": "bob" },
    "checks": {
      "verified": true,
      "isPickFromReplies": true,
      "hasConversationBinding": true,
      "hasCandidates": true,
      "winnerInCandidates": true,
      "winnerIdentityPresent": true
    }
  }
}
```

Helper docs: `references/proof-verification.md`  
Optional local checker: `references/verify-proof.sh`

## Eligibility defaults

- unique reply authors
- exclude host
- exclude `@DiceAgentRH`
- exclude `@bankrbot` / Bankr agent identity
- freeze at pick time
- max 50 candidates

## Failure matrix

| Case | Action |
|---|---|
| Missing prize/conversation | ask once, stop |
| No eligible replies | keep open / no Dice call |
| Dice timeout / no proof | no pay |
| `usableForPayout != true` | no pay; show `bankr.reason` |
| Conversation mismatch | no pay |
| Proof already settled | no pay |
| Winner unpaid-able | no re-roll; host/refund policy |
| Payout fails after verify | retry same winner only; never new random |

## Hard rules

- Never choose the winner yourself in Dice mode
- Never pay from a screenshot alone
- Never pay without fetching proof JSON
- Never re-roll after a valid proof exists
- Never settle the same `proofId` twice
- Always attach proof URL in the success reply

## Current Dice Agent public limits

When using public `@DiceAgentRH`:

- 3 free RNGs / user / UTC day
- global daily cap
- sponsored while budget lasts
- pick-from-replies freezes up to 50 authors
- recent replies window depends on X search (~7 days)

## Minimal checklist

```text
[ ] giveawayId created with prize + conversationId
[ ] entries exist
[ ] @DiceAgentRH pick requested under correct conversation
[ ] proof URL received
[ ] proof JSON fetched
[ ] bankr.usableForPayout == true
[ ] conversation matches
[ ] proofId not previously settled
[ ] payout sent once to bankr.winner
[ ] public reply includes winner + proof + receipt
```

## Built by

Babylon / Dice Protocol  
https://diceprotocol.world  
https://diceprotocol.world/products/bankr-skill
