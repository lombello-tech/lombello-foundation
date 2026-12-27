"""Runs inside Systems Manager Automation: puts one person in a group and takes everyone out."""

from datetime import datetime, timedelta, timezone

import boto3


def grant(event, context):
    client = boto3.client("identitystore")
    try:
        client.create_group_membership(
            IdentityStoreId=event["store"],
            GroupId=event["groups"][event["target"]],
            MemberId={"UserId": event["user"]},
        )
    except client.exceptions.ConflictException:
        pass  # Another request opened it first. That one closes it, for both.


def revoke(event, context):
    """Empties the group of one request. Nobody else belongs there."""
    return remove(event["store"], [event["groups"][event["target"]]])


def sweep(event, context):
    """Empties every group of the memberships that should have ended. Unknown age counts as expired."""
    limit = datetime.now(timezone.utc) - timedelta(minutes=int(event["minutes"]))
    return remove(event["store"], event["groups"].values(), lambda m: m.get("CreatedAt") is None or m["CreatedAt"] <= limit)


def remove(store, groups, expired=lambda membership: True):
    client = boto3.client("identitystore")
    removed = 0
    for group in groups:
        pages = client.get_paginator("list_group_memberships").paginate(IdentityStoreId=store, GroupId=group)
        # Read every page before deleting: a deletion can move what comes next.
        for membership in [m for page in pages for m in page["GroupMemberships"] if expired(m)]:
            try:
                client.delete_group_membership(IdentityStoreId=store, MembershipId=membership["MembershipId"])
                removed += 1
            except client.exceptions.ResourceNotFoundException:
                pass  # The other runbook was faster.
    return {"removed": removed}
