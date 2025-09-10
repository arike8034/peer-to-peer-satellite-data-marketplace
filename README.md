# Peer-to-Peer Satellite Data Marketplace

A decentralized marketplace for buying and selling satellite imagery and telemetry. The system enables providers to list datasets, consumers to purchase access using data credits, and validators to assess data quality transparently on-chain.

## Overview

This project comprises two core smart contracts:

1. Data Credits Smart Contract (`data-credits.clar`)
   - Purpose: Issue, transfer, and spend data credits used to buy satellite data.
   - Features: Minting (admin), balance tracking, allowance-based spending, payment escrow hooks, and event logging.

2. Quality Validator Smart Contract (`quality-validator.clar`)
   - Purpose: Record quality assessments for datasets and maintain provider reputation.
   - Features: Submit reviews with score and notes, compute average quality score per provider/dataset, and track validator contributions.

## Architecture

- No cross-contract calls: Both contracts operate independently to comply with project constraints.
- Marketplace flow (conceptual):
  - Providers mint/earn credits off-chain or via admin.
  - Buyers spend credits to access datasets (spend flow recorded on-chain).
  - Validators post dataset quality scores to inform buyer decisions.

## Development

- Framework: Clarinet
- Contracts: Clarity (.clar)
- Commands:
  - Create contracts: `clarinet contract new <name>`
  - Check syntax: `clarinet check`

## Repository Structure

- contracts/
- tests/
- settings/
- Clarinet.toml
- README.md

## Goals

- Transparent credit-based economy for satellite data.
- Public, auditable quality metrics.
- Simple, modular contracts focused on core functionality.

