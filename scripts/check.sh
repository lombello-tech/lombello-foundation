#!/usr/bin/env bash
# Runs every offline check. Needs network access for providers and the AFT source,
# but no AWS account: credentials are replaced by values that cannot work.
#
#   scripts/check.sh              everything
#   scripts/check.sh terraform    one group: static, python, terraform or security
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

export PATH="$PWD/.tools/bin:$PATH"
export CHECKPOINT_DISABLE=1 TF_IN_AUTOMATION=1 TF_INPUT=0
export TF_PLUGIN_CACHE_DIR="$PWD/.tools/plugin-cache"
export TFLINT_PLUGIN_DIR="$PWD/.tools/tflint-plugins"
export AWS_ACCESS_KEY_ID=offline AWS_SECRET_ACCESS_KEY=offline AWS_EC2_METADATA_DISABLED=true
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null
unset AWS_PROFILE AWS_SESSION_TOKEN
mkdir -p "$TF_PLUGIN_CACHE_DIR" "$TFLINT_PLUGIN_DIR"

for tool in terraform tflint trivy gitleaks actionlint shellcheck; do
  command -v "$tool" >/dev/null || { echo "$tool not found: run scripts/install-tools.py" >&2; exit 1; }
done

check_static() {
  terraform fmt -check -recursive -diff .
  shellcheck scripts/*.sh
  actionlint
  tflint --init >/dev/null
  tflint --recursive --config "$PWD/.tflint.hcl" --minimum-failure-severity=warning
}

check_python() {
  python3 -m unittest discover -s tests
  python3 scripts/costs.py --check
  python3 scripts/network_matrix.py --check
}

check_security() {
  trivy config --quiet --exit-code 1 --severity HIGH,CRITICAL --skip-dirs '**/.terraform' --skip-dirs .tools --skip-dirs .plans --skip-files '**/*.tfplan' .
  gitleaks dir --no-banner --redact --log-level warn .
}

# Validate one directory and run its tests. The output appears only on failure.
check_directory() {
  local dir=$1 log
  log=$(mktemp)
  if (
    cd "$dir"
    # Modules and AFT templates share one lock file. Roots have their own.
    if ! git ls-files --error-unmatch .terraform.lock.hcl >/dev/null 2>&1 &&
      git check-ignore -q .terraform.lock.hcl && grep -q hashicorp/aws versions.tf; then
      cp "$OLDPWD/config/aws.lock.hcl" .terraform.lock.hcl
    fi
    readonly_lock=()
    [[ -f .terraform.lock.hcl ]] && readonly_lock=(-lockfile=readonly)
    terraform init -backend=false -no-color "${readonly_lock[@]}"
    terraform validate -no-color
    if [[ -d tests ]]; then terraform test -no-color; fi
  ) >"$log" 2>&1; then
    echo "ok    $dir $(grep -o '[0-9]* passed' "$log" || true)"
    rm -f "$log"
  else
    echo "FAIL  $dir"
    cat "$log"
    rm -f "$log"
    return 1
  fi
}
export -f check_directory

check_terraform() {
  # Fill the plugin cache once: parallel downloads into it are not safe.
  (cd lab && terraform init -backend=false -lockfile=readonly >/dev/null)
  (cd examples/aft-bootstrap && terraform init -backend=false -lockfile=readonly >/dev/null)
  # shellcheck disable=SC2016 # $1 belongs to the inner shell.
  git ls-files --cached --others --exclude-standard '*/versions.tf' | xargs -n1 dirname | sort |
    xargs -P "${JOBS:-4}" -I{} bash -euo pipefail -c 'check_directory "$1"' _ {}
}

groups=("$@")
[[ ${#groups[@]} -gt 0 ]] || groups=(static python security terraform)
for group in "${groups[@]}"; do
  [[ $group =~ ^(static|python|security|terraform)$ ]] || { echo "unknown group: $group" >&2; exit 2; }
  echo "== $group"
  "check_$group"
done
echo "All checks passed: ${groups[*]}"
