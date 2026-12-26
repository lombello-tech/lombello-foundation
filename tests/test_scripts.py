"""Offline tests for the scripts. No AWS, Terraform or network access."""

import argparse
import contextlib
import hashlib
import importlib.util
import io
import json
import re
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile
from datetime import datetime, timedelta, timezone
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import costs  # noqa: E402
import lab  # noqa: E402

spec = importlib.util.spec_from_file_location("install_tools", ROOT / "scripts" / "install-tools.py")
install_tools = importlib.util.module_from_spec(spec)
spec.loader.exec_module(install_tools)


class Costs(unittest.TestCase):
    def test_unknown_price_makes_the_total_unknown(self):
        total, lines = costs.estimate("spoke-nat44", "sa-west-1", 1)
        self.assertIsNone(total)
        self.assertIsNone(lines["nat_gateway_hour"])
        self.assertIsNotNone(lines["public_ipv4_hour"])
        self.assertEqual(costs.money(total), "unknown")
        self.assertIsNone(costs.break_even_gb("sa-west-1", "mesh-ha", "nat-ha-central", "nat_gateway_gb"))

    def test_time_and_disk(self):
        self.assertAlmostEqual(costs.estimate("lab", "us-east-1", 4)[0], 3 * 0.05 * 4)
        self.assertAlmostEqual(costs.line_cost("us-east-1", "gp3_gb_month", 24, 730), 24 * 0.08)

    def test_regions_have_the_same_items(self):
        items = [set(r["prices"]) for r in costs.PRICES["regions"].values()]
        self.assertTrue(all(i == items[0] for i in items))
        for scenario in costs.SCENARIOS.values():
            self.assertLessEqual(set(scenario["items"]), items[0])

    def test_unknown_names_fail(self):
        with self.assertRaises(KeyError):
            costs.price("eu-west-1", "tgw_gb")
        with self.assertRaises(ValueError):
            costs.line_cost("us-east-1", "tgw_gb", 1, 1)


class LabLimits(unittest.TestCase):
    def test_time_limit(self):
        for hours in (0, -1, 25):
            with self.assertRaises(lab.Refused):
                lab.check_limits("us-east-1", hours, 100)

    def test_cost_limit(self):
        self.assertAlmostEqual(lab.check_limits("us-east-1", 4, 5), 0.6)
        with self.assertRaisesRegex(lab.Refused, "above --max-cost"):
            lab.check_limits("sa-east-1", 24, 5, probes=True)

    def test_unknown_price_is_refused(self):
        with mock.patch.dict(costs.SCENARIOS, {"lab": {"items": {"nat_gateway_hour": 1}}}):
            with self.assertRaisesRegex(lab.Refused, "no known price"):
                lab.check_limits("sa-west-1", 1, 100)

    def test_every_lab_option_has_a_scenario(self):
        for probes in (True, False):
            for ipam in (True, False):
                self.assertIn(lab.scenario_name(probes, ipam), costs.SCENARIOS)

    def test_chile_needs_explicit_zones(self):
        with self.assertRaises(lab.Refused):
            lab.zones_for("sa-west-1", None)
        self.assertEqual(lab.zones_for("sa-west-1", ["a", "b"]), ["a", "b"])

    def test_expiry(self):
        now = datetime(2026, 12, 31, 22, 0, tzinfo=timezone.utc)
        text = lab.expiry(now, 4)
        self.assertEqual(text, "2027-01-01T02:00:00Z")
        self.assertEqual(lab.remaining(text, now), timedelta(hours=4))


def change(actions, before=None, address="aws_vpc.this"):
    return {"address": address, "change": {"actions": actions, "before": before}}


class LabPlans(unittest.TestCase):
    def test_up_only_creates(self):
        self.assertEqual(lab.check_plan({"resource_changes": [change(["create"]), change(["read"])]}, "up"), 1)
        for actions in (["update"], ["delete"], ["delete", "create"]):
            with self.assertRaises(lab.Refused):
                lab.check_plan({"resource_changes": [change(actions)]}, "up")

    def test_down_only_deletes_lab_resources(self):
        ours = {"tags_all": {"lab": "true"}}
        self.assertEqual(lab.check_plan({"resource_changes": [change(["delete"], ours), change(["delete"], {})]}, "down"), 2)
        for before in ({"tags_all": {"lab": "false"}}, {"tags_all": {}}):
            with self.assertRaisesRegex(lab.Refused, "lab=true"):
                lab.check_plan({"resource_changes": [change(["delete"], before)]}, "down")
        with self.assertRaises(lab.Refused):
            lab.check_plan({"resource_changes": [change(["create"])]}, "down")


class LabCommands(unittest.TestCase):
    """Runs the commands with a fake terraform in a temporary folder."""

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.calls = []
        self.plan = {"resource_changes": [change(["create"])]}

        def terraform(*args, profile=None, capture=False):
            self.calls.append(args)
            for a in args:
                if a.startswith("-out="):
                    (self.dir / a.removeprefix("-out=")).write_text("plan")
            return json.dumps(self.plan) if capture else None

        for target, value in (("LAB", self.dir), ("terraform", terraform)):
            patcher = mock.patch.object(lab, target, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def run_lab(self, *argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = lab.main(argv)
        return code, out.getvalue() + err.getvalue()

    def state(self, expires_at):
        (self.dir / "terraform.tfstate").write_text(json.dumps({"resources": [{}]}))
        (self.dir / lab.VARS).write_text(json.dumps({"region": "us-east-1", "expires_at": expires_at, "probes": False, "ipam": False}))

    def test_up_stops_at_the_plan(self):
        code, output = self.run_lab("up", "--account-id", "111111111111")
        self.assertEqual(code, 0)
        self.assertEqual([c[0] for c in self.calls], ["init", "plan", "show"])
        self.assertIn("apply up.tfplan", output)
        self.assertEqual(json.loads((self.dir / lab.VARS).read_text())["account_id"], "111111111111")

    def test_up_over_the_limit_never_calls_terraform(self):
        code, output = self.run_lab("up", "--account-id", "111111111111", "--max-cost", "0.1")
        self.assertEqual((code, self.calls), (2, []))
        self.assertIn("refused", output)

    def test_up_refuses_a_second_lab(self):
        self.state("2030-01-01T00:00:00Z")
        self.assertEqual(self.run_lab("up", "--account-id", "111111111111")[0], 2)

    def test_a_refused_plan_is_deleted(self):
        self.state("2030-01-01T00:00:00Z")
        self.plan = {"resource_changes": [change(["delete"], {"tags_all": {"lab": "false"}})]}
        self.assertEqual(self.run_lab("down")[0], 2)
        self.assertFalse((self.dir / "down.tfplan").exists())

    def test_down_stops_at_the_plan(self):
        self.state("2020-01-01T00:00:00Z")
        self.plan = {"resource_changes": [change(["delete"], {"tags_all": {"lab": "true"}})]}
        code, output = self.run_lab("down")
        self.assertEqual(code, 0)
        self.assertIn("-destroy", self.calls[1])
        self.assertNotIn("destroy", [c[0] for c in self.calls])
        self.assertIn("apply down.tfplan", output)

    def test_down_without_a_lab(self):
        self.assertEqual(self.run_lab("down")[0], 2)

    def test_status(self):
        self.assertEqual(self.run_lab("status")[0], 0)
        self.state("2020-01-01T00:00:00Z")
        code, output = self.run_lab("status")
        self.assertEqual(code, 3)
        self.assertIn("EXPIRED", output)
        self.state("2090-01-01T00:00:00Z")
        self.assertEqual(self.run_lab("status")[0], 0)


class InstallTools(unittest.TestCase):
    def test_checksum(self):
        install_tools.verify("x", b"abc", hashlib.sha256(b"abc").hexdigest())
        with self.assertRaises(ValueError):
            install_tools.verify("x", b"abd", hashlib.sha256(b"abc").hexdigest())

    def test_extracts_only_the_binary(self):
        z = io.BytesIO()
        with zipfile.ZipFile(z, "w") as f:
            f.writestr("LICENSE", "text")
            f.writestr("tool", "binary")
        self.assertEqual(install_tools.extract("tool", z.getvalue()), b"binary")
        t = io.BytesIO()
        with tarfile.open(fileobj=t, mode="w:gz") as f:
            info = tarfile.TarInfo("tool-1.0/tool")
            info.size = 6
            f.addfile(info, io.BytesIO(b"binary"))
        self.assertEqual(install_tools.extract("tool", t.getvalue()), b"binary")
        with self.assertRaises(ValueError):
            install_tools.extract("other", t.getvalue())


class Repository(unittest.TestCase):
    def documents(self):
        return [ROOT / "README.md", *ROOT.glob("docs/**/*.md"), *ROOT.glob("aft/*.md"), *ROOT.glob("lab/*.md"), ROOT / "CONTRIBUTING.md"]

    def test_links_between_documents(self):
        for doc in self.documents():
            for target in re.findall(r"\]\(([^)#\s]+)(?:#[^)]*)?\)", doc.read_text()):
                if not re.match(r"[a-z]+:", target):
                    self.assertTrue((doc.parent / target).exists(), f"{doc.relative_to(ROOT)} links to {target}")

    def test_every_module_is_in_the_readme(self):
        readme = (ROOT / "README.md").read_text()
        for module in (ROOT / "modules").iterdir():
            self.assertIn(f"modules/{module.name}", readme)

    def test_every_vpc_resource_follows_the_region(self):
        # Terraform accepts a resource without it, and creates it in the wrong region.
        text = (ROOT / "modules/network-spoke/main.tf").read_text()
        blocks = re.findall(r'^resource "(\w+)" "(\w+)" \{\n(.*?)^\}', text, re.M | re.S)
        self.assertTrue(blocks)
        for kind, name, body in blocks:
            self.assertRegex(body, r"(?m)^  region +=", f"{kind}.{name} has no region")

    def test_only_example_accounts_and_addresses(self):
        # Files Git ignores may hold real values, such as backend_override.tf.
        listed = subprocess.run(
            ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
            cwd=ROOT, check=True, capture_output=True, text=True,
        ).stdout.split("\0")
        paths = [ROOT / name for name in listed if name and (ROOT / name).is_file()]
        self.assertGreater(len(paths), 50)
        for path in paths:
            if path.suffix not in {".tf", ".hcl", ".md", ".json", ".py", ".tftpl", ".yml"} or path.name.endswith((".lock.hcl", "tfvars.json")):
                continue
            text = path.read_text()
            for account in re.findall(r"(?<![0-9a-f])[0-9]{12}(?![0-9a-f])", text):
                self.assertEqual(len(set(account)), 1, f"{path.relative_to(ROOT)} has account {account}")
            for address in re.findall(r"[\w.+-]+@([\w-]+\.[\w.-]+)", text):
                self.assertTrue(address.endswith(("example.com", "anthropic.com")), f"{path.relative_to(ROOT)} has an address at {address}")


if __name__ == "__main__":
    unittest.main()
