# Proof contract notes for Bankr

Use proof JSON:

```bash
curl -sS "https://diceprotocol.world/agent-api/proofs/<proofId>?format=json"
```

## Bankr settlement object (preferred)

Every public proof JSON now includes:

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
    "mappedOutput": "bob",
    "chainId": 4663,
    "networkName": "Robinhood Chain",
    "verificationStatus": "VERIFIED",
    "status": "VERIFIED",
    "requestTransactionHash": "0x...",
    "revealTransactionHash": "0x...",
    "sourcePostId": "...",
    "sourcePostUrl": "https://x.com/.../status/...",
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

### Pay only if

```bash
jq -e '.bankr.usableForPayout == true' proof.json
```

Then also bind locally:

- `.bankr.conversationId` / `.bankr.rootPostId` equals your giveaway conversation
- `.bankr.proofId` has not already been settled
- giveaway still open / not expired / not canceled

### Preferred winner identity

1. `bankr.winner.userId` (immutable X user id) when non-empty
2. fallback `bankr.winner.username` snapshot

## Required pay-only-if checks (manual equivalent)

If not using `bankr.usableForPayout`:

- proof fetches successfully
- `status` / `verificationStatus` is `VERIFIED`
- `canonicalInput.command` is `pick_from_replies`
- `mappedOutput` / winner present
- winner ∈ `canonicalInput.options`
- `canonicalInput.conversationId` / `rootPostId` matches giveaway
- prefer matching via `canonicalInput.optionIds` parallel array
- proofId not already settled
- giveaway still open

## Useful raw fields

- proofId
- canonicalInput.command
- canonicalInput.options
- canonicalInput.optionIds
- canonicalInput.conversationId
- canonicalInput.rootPostId
- mappedOutput
- requestTransactionHash
- revealTransactionHash
- chainId
- sourcePostUrl
- verificationStatus / status
- bankr (derived settlement projection)

## Example verify snippet

```bash
PROOF_URL="https://diceprotocol.world/agent-api/proofs/<proofId>?format=json"
GIVEAWAY_CONVERSATION_ID="<root_post_id>"

curl -fsS "$PROOF_URL" | jq -e \
  --arg c "$GIVEAWAY_CONVERSATION_ID" '
  .bankr.usableForPayout == true
  and (.bankr.conversationId == $c or .bankr.rootPostId == $c)
  and (.bankr.winner.userId != null)
'
```

## Live sample

https://diceprotocol.world/agent-api/proofs/x-2085953092122456078?format=json

Note: coin-flip sample will have `bankr.usableForPayout=false` because it is not a giveaway pick.
