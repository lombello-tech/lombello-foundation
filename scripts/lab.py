#!/usr/bin/env python3
"""Plan the disposable lab up or down, with limits on time and cost.

    lab.py estimate --region sa-east-1 --hours 4 --probes
    lab.py up       --account-id 111111111111 --profile sandbox --hours 4
    lab.py status
    lab.py down     --profile sandbox

up and down stop at a saved plan and print the command that applies it. They
never apply or destroy anything. estimate and status work without AWS access.

Nothing removes the lab when its time is over. status says so and exits with 3,
which a scheduled reminder can use.
"""

import argparse
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import costs  # noqa: E402

LAB = costs.ROOT / "lab"
VARS = "lab.auto.tfvars.json"  # Terraform loads it by itself. Ignored by Git.
MAX_HOURS = 24
DEFAULT_MAX_COST = 5.0

# Zones are explicit because an account may not see all of them. Chile is absent:
# its zone names were not confirmed, so --zones is required there.
ZONES = {"us-east-1": ["us-east-1a", "us-east-1b"], "sa-east-1": ["sa-east-1a", "sa-east-1c"]}


class Refused(Exception):
    """A limit was exceeded or a plan does more than it should."""


def scenario_name(probes, ipam):
    return "lab" + ("-probes" if probes else "") + ("-ipam" if ipam else "")


def check_limits(region, hours, max_cost, probes=False, ipam=False):
    """Return the estimate, or raise Refused."""
    if not 0 < hours <= MAX_HOURS:
        raise Refused(f"--hours must be from 1 to {MAX_HOURS}")
    total, lines = costs.estimate(scenario_name(probes, ipam), region, hours)
    if total is None:
        missing = ", ".join(i for i, c in lines.items() if c is None)
        raise Refused(f"no known price in {region} for: {missing}")
    if total > max_cost:
        raise Refused(f"estimate of US$ {total:.2f} is above --max-cost {max_cost:.2f}")
    return total


def zones_for(region, zones):
    chosen = zones or ZONES.get(region)
    if not chosen:
        raise Refused(f"zone names of {region} are not confirmed here: pass --zones ZONE ZONE")
    return chosen


def check_plan(plan, action):
    """Refuse a plan that does anything but create (up) or delete lab resources (down)."""
    allowed = {"up": {"create", "no-op", "read"}, "down": {"delete", "no-op", "read"}}[action]
    changes = 0
    for change in plan.get("resource_changes", []):
        actions = set(change["change"]["actions"])
        if not actions <= allowed:
            raise Refused(f"{change['address']} would be {'+'.join(sorted(actions))}, which lab {action} does not allow")
        if actions & {"create", "delete"}:
            changes += 1
        if action == "down" and "delete" in actions:
            tags = (change["change"].get("before") or {}).get("tags_all")
            # Resources without tags (routes, associations) belong to tagged ones.
            if tags is not None and tags.get("lab") != "true":
                raise Refused(f"{change['address']} does not have the tag lab=true")
    return changes


def expiry(now, hours):
    return (now + timedelta(hours=hours)).strftime("%Y-%m-%dT%H:%M:%SZ")


def remaining(expires_at, now):
    return datetime.strptime(expires_at, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc) - now


def terraform(*args, profile=None, capture=False):
    env = {**os.environ, "CHECKPOINT_DISABLE": "1"}
    if profile:
        env["AWS_PROFILE"] = profile
    done = subprocess.run(["terraform", f"-chdir={LAB}", *args], env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE if capture else None, text=True)
    if done.returncode:
        raise Refused(f"terraform {args[0]} failed")
    return done.stdout


def save_plan(action, profile):
    file = f"{action}.tfplan"
    (LAB / file).unlink(missing_ok=True)
    terraform("init", "-input=false", "-lockfile=readonly", profile=profile)
    terraform("plan", "-input=false", f"-out={file}", *(["-destroy"] if action == "down" else []), profile=profile)
    try:
        changes = check_plan(json.loads(terraform("show", "-json", file, profile=profile, capture=True)), action)
    except Refused:
        (LAB / file).unlink(missing_ok=True)
        raise
    if not changes:
        print("Nothing to do.")
        return
    prefix = f"AWS_PROFILE={profile} " if profile else ""
    print(f"\n{changes} resources. Read the plan above. To go ahead, run:\n\n  {prefix}terraform -chdir={LAB} apply {file}\n")


def read_vars():
    file = LAB / VARS
    return json.loads(file.read_text()) if file.exists() else None


def has_state():
    file = LAB / "terraform.tfstate"
    return file.exists() and bool(json.loads(file.read_text()).get("resources"))


def cmd_estimate(args):
    total = check_limits(args.region, args.hours, args.max_cost, args.probes, args.ipam)
    print(f"US$ {total:.2f} for {args.hours:g} h in {args.region}, without traffic. If forgotten for a month: US$ {total / args.hours * costs.HOURS_PER_MONTH:.2f}.")


def cmd_up(args):
    if has_state():
        raise Refused("this lab already has resources: run status, then down")
    zones = zones_for(args.region, args.zones)
    cmd_estimate(args)
    values = {
        "account_id": args.account_id,
        "region": args.region,
        "availability_zones": zones,
        "expires_at": expiry(datetime.now(timezone.utc), args.hours),
        "connected": not args.quarantine,
        "probes": args.probes,
        "ipam": args.ipam,
    }
    (LAB / VARS).write_text(json.dumps(values, indent=2) + "\n")
    save_plan("up", args.profile)


def cmd_down(args):
    if read_vars() is None or not has_state():
        raise Refused(f"no lab in {LAB}: nothing to plan. Look for the tag lab=true in the account if you expected one")
    save_plan("down", args.profile)


def cmd_status(_args):
    values = read_vars()
    if not has_state():
        print("No lab resources in the local state.")
        return 0
    left = remaining(values["expires_at"], datetime.now(timezone.utc))
    hourly, _ = costs.estimate(scenario_name(values["probes"], values["ipam"]), values["region"], 1)
    print(f"Lab in {values['region']}, about US$ {costs.money(hourly)} per hour, expires at {values['expires_at']}.")
    if left <= timedelta(0):
        print("EXPIRED: run lab.py down and apply the plan.")
        return 3
    print(f"{left.total_seconds() / 3600:.1f} h left.")
    return 0


def build_parser():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)

    size = argparse.ArgumentParser(add_help=False)
    size.add_argument("--region", choices=costs.PRICES["regions"], default="us-east-1")
    size.add_argument("--hours", type=float, default=4, help=f"time to live, up to {MAX_HOURS} (default 4)")
    size.add_argument("--max-cost", type=float, default=DEFAULT_MAX_COST, help="refuse above this many US$ (default 5)")
    size.add_argument("--probes", action="store_true", help="one test instance per VPC")
    size.add_argument("--ipam", action="store_true", help="IPAM Advanced for the addresses")

    sub.add_parser("estimate", parents=[size]).set_defaults(run=cmd_estimate)
    up = sub.add_parser("up", parents=[size])
    up.add_argument("--account-id", required=True)
    up.add_argument("--profile")
    up.add_argument("--zones", nargs=2, metavar="ZONE")
    up.add_argument("--quarantine", action="store_true", help="leave the attachments disconnected")
    up.set_defaults(run=cmd_up)
    down = sub.add_parser("down")
    down.add_argument("--profile")
    down.set_defaults(run=cmd_down)
    sub.add_parser("status").set_defaults(run=cmd_status)
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    try:
        return args.run(args) or 0
    except Refused as reason:
        print(f"refused: {reason}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
