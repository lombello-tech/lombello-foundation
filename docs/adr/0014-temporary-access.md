# 0014. Administrator access only when needed, approved by a second user

Date: 2026-12-27. Status: accepted. What ran on AWS is in [validation status](../validation-status.md).

## Context

A single sign-on session on a computer serves every permission set its user has. Any program that runs there, an AI agent included, can become administrator of every account without the person doing anything new. A second profile does not help, because the same session reaches both.

IAM Identity Center has no temporary access of its own. AWS [points to other solutions](https://docs.aws.amazon.com/singlesignon/latest/userguide/temporary-elevated-access.html). Its sample, [TEAM](https://github.com/aws-samples/iam-identity-center-team), needs an account of its own and does not reach the management account. That is a lot for one or two people.

## Decision

`modules/temporary-access` uses what the account already has: groups of Identity Center, two runbooks of Systems Manager Automation and one EventBridge rule. No server and no monthly price.

1. Each target has a group, empty by default. The group has the permission set in one account.
2. The requester starts the request runbook with a target and a reason. Nothing else is a parameter: the person, the groups, the approvers and the role are fixed in Terraform.
3. The approver, **another user of Identity Center**, answers in the console.
4. The runbook puts the person in the group, waits 15 minutes and empties the group.
5. A second runbook starts whenever someone enters one of these groups, also by hand. It waits 18 minutes and removes what should have ended. It does not depend on the first.
6. The runbook sends its own messages: on request, with the link to answer it, on opening and on closing. EventBridge sends only what the runbook cannot tell: a rejection, an expiry, a cancellation or a failure.
7. A target can open without an approval (`unattended_targets`, empty by default). It is for an account with nothing to lose, and it needs the messages.

Terraform manages the groups, not who is in them, so an open access is not drift.

## Consequences

- **Access lasts longer than the group.** Leaving the group stops new credentials. The ones already issued work until they expire, and one hour is the shortest session.
- **While it is open, any program on the computer can use it.** This reduces the time and the accounts exposed, not what an administrator can do.
- **The approver must be out of reach of the requester's computer**: its own user, with a passkey or security key that is not there, and no e-mail address readable there. AWS does not compare approver and requester. The module cannot check it either.
- **It protects nothing while permanent administrators exist.** Whoever administers the management account can change the runbooks, the groups and the approvers, and enter member accounts through `OrganizationAccountAccessRole`. Remove the permanent access last, after using this in each account, and keep the root user reachable.
- **Nothing opens in silence.** If the first message fails, the request stops. If the opening message fails, the access closes. A failed closing message fails the runbook, after the removal.
- **The link in the message approves nothing.** It opens the console, which still asks for the approver's sign-in. The requester writes the reason, so the text puts it after the link and says whose words they are.
- **The approver can cancel, including the second lock.** AWS does not tell one runbook execution from another in a policy. The most it does is keep open, for longer, an access that was already approved.
- **Two approved requests for one target share the access.** The first to open is the first to end, and it ends for both.
- The price is US$ 0.002 per runbook step: about one cent per approved request.
