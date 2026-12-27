"""Runs inside Systems Manager Automation: puts one person in a group, takes everyone out, and tells."""

from datetime import datetime, timedelta, timezone

import boto3


def ask(event, context):
    tell(event, "requested", minutes=event["expires"])


def grant(event, context):
    client = boto3.client("identitystore")
    group = event["groups"][event["target"]]
    start = datetime.now(timezone.utc)
    try:
        client.create_group_membership(IdentityStoreId=event["store"], GroupId=group, MemberId={"UserId": event["user"]})
    except client.exceptions.ConflictException:
        # Another request opened it first. That one closes it, for both.
        start = min((m["CreatedAt"] for m in members(client, event["store"], group) if m.get("CreatedAt")), default=start)
    until = start + timedelta(minutes=int(event["minutes"]), hours=event.get("utc_offset", 0))
    tell(event, "opened", until=f"{until:%H:%M}")


def revoke(event, context):
    """Empties the group of one request. Nobody else belongs there."""
    result = remove(event["store"], [event["groups"][event["target"]]])
    tell(event, "closed")
    return result


def sweep(event, context):
    """Empties every group of the memberships that should have ended. Unknown age counts as expired."""
    limit = datetime.now(timezone.utc) - timedelta(minutes=int(event["minutes"]))
    result = remove(event["store"], event["groups"].values(), lambda m: m.get("CreatedAt") is None or m["CreatedAt"] <= limit)
    if result["removed"]:
        tell(event, "swept", **result)
    return result


def members(client, store, group):
    pages = client.get_paginator("list_group_memberships").paginate(IdentityStoreId=store, GroupId=group)
    return [m for page in pages for m in page["GroupMemberships"]]


def remove(store, groups, expired=lambda membership: True):
    client = boto3.client("identitystore")
    removed = 0
    for group in groups:
        # Read every page before deleting: a deletion can move what comes next.
        for membership in [m for m in members(client, store, group) if expired(m)]:
            try:
                client.delete_group_membership(IdentityStoreId=store, MembershipId=membership["MembershipId"])
                removed += 1
            except client.exceptions.ResourceNotFoundException:
                pass  # The other runbook was faster.
    return {"removed": removed}


def tell(event, name, **values):
    """Sends one message. An error fails the step, on purpose: access must not open in silence."""
    if not event.get("topic"):
        return
    values = {k: event.get(k, "") for k in ("target", "url", "reason")} | values
    text = dict(event["messages"][name])
    for part in text:
        for key, value in values.items():
            text[part] = text[part].replace("{" + key + "}", str(value))
    # SNS refuses a subject of 100 characters or more.
    boto3.client("sns").publish(TopicArn=event["topic"], Subject=text["subject"][:99], Message=text["body"])
