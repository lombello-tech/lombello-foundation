# 0009. The lab has limits, and people apply

Date: 2026-12-26. Status: accepted.

## Context

A Transit Gateway with three attachments costs cents per hour and more than US$ 100 per month if forgotten.

## Decision

- `scripts/lab.py` refuses a lab above 24 hours or above a maximum cost (US$ 5 by default), and any lab with an unknown price.
- `up` and `down` stop at a saved plan and print the command that applies it.
- The plan of `up` may only create. The plan of `down` may only delete, and only what has the tag `lab=true`.
- The lab writes `expires_at` in a tag. `status` returns 3 after that time.
- The lab uses `allowed_account_ids`, so it cannot run in another account by mistake.
- Nothing destroys the lab automatically. That needs a separate decision, because it would keep credentials that can delete.

## Consequences

- If you forget the lab, it keeps charging. Set a budget in the sandbox account.
- The state is local. If you lose it, use the tag to find what is left.
