# 0006. Address registry in Git, IPAM optional

Date: 2026-12-26. Status: accepted.

## Context

VPC IPAM prevents overlaps, but sharing pools across accounts needs its Advanced tier, which charges for every active address it monitors.

## Decision

- `modules/cidr-registry` keeps the plan in Git and rejects overlaps, ranges outside the plan and reserved ranges, at plan time and without cost.
- The reserved ranges include `100.96.0.0/12`, used by Cloudflare clients, and `172.17.0.0/16`, the default of Docker.
- `modules/network-hub` can create IPAM pools per segment, shared by OU. It checks the pools with the same registry.

## Consequences

- The registry knows only what is written in it. A VPC created by hand is invisible to it; IPAM would see it.
- IPv6 blocks come from Amazon, one /56 per VPC, and cannot overlap.
