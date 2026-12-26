# 0010. Tests that need no account

Date: 2026-12-26. Status: accepted.

## Context

Contributors should be able to test everything without an AWS account, and CI should hold no credentials.

## Decision

- `terraform test` with a mocked AWS provider in every module, for valid and rejected input.
- Rules live in modules without a provider, so all 180 network combinations run in under a second.
- The network matrix and the cost tables are generated. CI fails if they differ from the code.
- The cost scenarios of the lab are compared with the resources the lab creates.
- CI replaces AWS credentials with values that cannot work.

## Consequences

- Mocks prove that the configuration says what we meant. They do not prove that AWS accepts it or that packets flow. [Validation status](../validation-status.md) keeps the two apart.
