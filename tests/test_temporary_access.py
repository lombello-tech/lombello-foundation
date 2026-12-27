"""Offline tests for the script that the temporary access runbooks run. boto3 is a fake."""

import importlib.util
import sys
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

SCRIPT = Path(__file__).resolve().parent.parent / "modules" / "temporary-access" / "membership.py"


class NotFound(Exception):
    pass


class Conflict(Exception):
    pass


def minutes_ago(minutes):
    return datetime.now(timezone.utc) - timedelta(minutes=minutes)


class Store:
    """Two memberships per page, to exercise the pagination."""

    def __init__(self, members, gone=()):
        self.members, self.gone = members, gone
        self.exceptions = mock.Mock(ResourceNotFoundException=NotFound, ConflictException=Conflict)
        self.created = []

    def get_paginator(self, _):
        return self

    def paginate(self, IdentityStoreId, GroupId):  # noqa: N803
        rows = list(self.members[GroupId])
        for i in range(0, max(len(rows), 1), 2):
            yield {"GroupMemberships": rows[i : i + 2]}

    def create_group_membership(self, **request):
        if self.members.get(request["GroupId"]):
            raise Conflict
        self.created.append(request)

    def delete_group_membership(self, IdentityStoreId, MembershipId):  # noqa: N803
        if MembershipId in self.gone:
            raise NotFound
        for rows in self.members.values():
            rows[:] = [m for m in rows if m["MembershipId"] != MembershipId]


class Membership(unittest.TestCase):
    event = {"store": "d-1", "user": "u", "groups": {"dev": "g-dev", "sandbox": "g-sandbox"}, "target": "dev", "minutes": 15}

    def run_with(self, handler, store):
        with mock.patch.dict(sys.modules, {"boto3": mock.Mock(client=lambda _: store)}):
            spec = importlib.util.spec_from_file_location("membership", SCRIPT)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            return getattr(module, handler)(self.event, None)

    def test_grant_adds_the_fixed_person_to_the_target_group(self):
        store = Store({})
        self.run_with("grant", store)
        self.assertEqual(store.created, [{"IdentityStoreId": "d-1", "GroupId": "g-dev", "MemberId": {"UserId": "u"}}])

    def test_a_second_approval_does_not_fail_and_close_the_first(self):
        # A failed grant goes to the revoke step, which empties the group for both requests.
        store = Store({"g-dev": [{"MembershipId": "first"}]})
        self.run_with("grant", store)
        self.assertEqual((store.created, store.members), ([], {"g-dev": [{"MembershipId": "first"}]}))

    def test_revoke_empties_only_the_target_group(self):
        store = Store({"g-dev": [{"MembershipId": str(i)} for i in range(5)], "g-sandbox": [{"MembershipId": "s"}]})
        self.assertEqual(self.run_with("revoke", store), {"removed": 5})
        self.assertEqual(store.members, {"g-dev": [], "g-sandbox": [{"MembershipId": "s"}]})

    def test_revoke_of_an_empty_group_succeeds(self):
        self.assertEqual(self.run_with("revoke", Store({"g-dev": []})), {"removed": 0})

    def test_sweep_keeps_what_is_still_open(self):
        recent = {"MembershipId": "recent", "CreatedAt": minutes_ago(2)}
        store = Store({
            "g-dev": [{"MembershipId": "old", "CreatedAt": minutes_ago(18)}, recent],
            "g-sandbox": [{"MembershipId": "unknown-age"}],
        })
        self.assertEqual(self.run_with("sweep", store), {"removed": 2})
        self.assertEqual(store.members, {"g-dev": [recent], "g-sandbox": []})

    def test_a_membership_removed_by_the_other_runbook_is_not_an_error(self):
        self.assertEqual(self.run_with("revoke", Store({"g-dev": [{"MembershipId": "x"}]}, gone=("x",))), {"removed": 0})


if __name__ == "__main__":
    unittest.main()
