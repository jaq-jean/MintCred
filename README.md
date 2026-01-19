# MintCred

A Clarity smart contract for minting and managing credibility scores for token project issuers on the Stacks blockchain. MintCred aggregates on-chain success metrics to provide investors with transparent, verifiable credibility assessments of token projects.

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage](#usage)
- [Contract Functions](#contract-functions)
- [Deployment](#deployment)
- [Security Notes](#security-notes)
- [License](#license)

## Overview

MintCred addresses the challenge of evaluating token project credibility in the decentralized finance ecosystem. By aggregating multiple on-chain metrics into a weighted credibility score, the protocol enables investors to make more informed decisions based on transparent, immutable data.

### Problem Statement

Token investors often lack reliable methods to assess project credibility. Rug pulls, abandoned projects, and low-quality tokens create significant risk in the ecosystem.

### Solution

MintCred provides:
- Quantified credibility scores (0-1000) based on verifiable on-chain metrics
- Tiered rating system (Platinum, Gold, Silver, Bronze, Unranked)
- Historical score tracking for trend analysis
- Authorized verifier system for score integrity

## Features

### Core Functionality

- **Project Registration**: Token issuers can register their projects with associated token contracts
- **Multi-Metric Scoring**: Five distinct metrics contribute to the overall credibility score:
  - Liquidity Score (25% weight)
  - Holder Score (20% weight)
  - Activity Score (20% weight)
  - Longevity Score (15% weight)
  - Audit Score (20% weight)
- **Credibility Tiers**: Automatic tier assignment based on total score:
  - Platinum: 800-1000
  - Gold: 600-799
  - Silver: 400-599
  - Bronze: 200-399
  - Unranked: 0-199

### Governance Features

- **Verifier System**: Authorized verifiers can update project metrics
- **Project Verification**: Projects can be marked as verified by authorized parties
- **Owner Controls**: Project owners can activate/deactivate their projects
- **Cooldown Mechanism**: 144-block (~24 hour) cooldown between score updates to prevent manipulation

### Data Tracking

- **Score History**: Historical snapshots of scores are preserved on-chain
- **Update Tracking**: Number of score updates is tracked per project
- **Owner Project Mapping**: Track all projects owned by a principal (up to 20)
- **Token-to-Project Mapping**: Look up projects by their token contract address

## Technical Specifications

| Specification | Value |
|---------------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| Score Range | 0-1000 |
| Update Cooldown | 144 blocks (~24 hours) |
| Max Projects per Owner | 20 |
| Max Project Name Length | 64 ASCII characters |

### Error Codes

| Code | Name | Description |
|------|------|-------------|
| u100 | ERR_UNAUTHORIZED | Caller lacks permission for this action |
| u101 | ERR_PROJECT_EXISTS | Token contract already registered |
| u102 | ERR_PROJECT_NOT_FOUND | Project ID does not exist |
| u103 | ERR_INVALID_SCORE | Score exceeds maximum value (1000) |
| u104 | ERR_INVALID_METRIC | Invalid metric value provided |
| u105 | ERR_NOT_PROJECT_OWNER | Caller is not the project owner |
| u106 | ERR_ALREADY_VERIFIED | Project is already verified |
| u107 | ERR_NOT_VERIFIED | Project is not verified |
| u108 | ERR_INVALID_WEIGHT | Invalid weight value |
| u109 | ERR_COOLDOWN_ACTIVE | Update cooldown period has not elapsed |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v1.0.0 or higher)
- [Node.js](https://nodejs.org/) (v16 or higher)
- [Stacks Wallet](https://www.hiro.so/wallet) for deployment

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/MintCred.git
cd MintCred
```

2. Install dependencies:
```bash
cd MintCred_contract
npm install
```

3. Verify Clarinet configuration:
```bash
clarinet check
```

4. Run tests:
```bash
npm test
```

## Usage

### Registering a Project

Project owners can register their token projects to receive credibility scoring:

```clarity
;; Register a new project with name and token contract
(contract-call? .MintCred register-project "MyToken" 'SP2...TOKEN_CONTRACT)
```

### Querying Credibility Scores

Investors can query project credibility:

```clarity
;; Get full credibility score breakdown
(contract-call? .MintCred get-credibility-score u1)

;; Get only the total score
(contract-call? .MintCred get-total-score u1)

;; Get the credibility tier
(contract-call? .MintCred get-credibility-tier u1)
```

### Updating Metrics (Verifiers Only)

Authorized verifiers can update project metrics:

```clarity
;; Update all metrics for a project
(contract-call? .MintCred update-metrics
    u1          ;; project-id
    u750        ;; liquidity-score
    u800        ;; holder-score
    u600        ;; activity-score
    u500        ;; longevity-score
    u900        ;; audit-score
)
```

### Managing Verifiers (Contract Owner Only)

```clarity
;; Add a new verifier
(contract-call? .MintCred add-verifier 'SP2...VERIFIER_ADDRESS)

;; Remove a verifier
(contract-call? .MintCred remove-verifier 'SP2...VERIFIER_ADDRESS)
```

### Project Management

```clarity
;; Deactivate a project (owner only)
(contract-call? .MintCred deactivate-project u1)

;; Reactivate a project (owner only)
(contract-call? .MintCred reactivate-project u1)

;; Verify a project (verifiers only)
(contract-call? .MintCred verify-project u1)
```

## Contract Functions

### Public Functions

#### Project Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `register-project` | `name: string-ascii(64), token-contract: principal` | Register a new project |
| `deactivate-project` | `project-id: uint` | Deactivate a project (owner only) |
| `reactivate-project` | `project-id: uint` | Reactivate a project (owner only) |

#### Score Management

| Function | Parameters | Description |
|----------|------------|-------------|
| `update-metrics` | `project-id, liquidity-score, holder-score, activity-score, longevity-score, audit-score: uint` | Update all metrics for a project |
| `verify-project` | `project-id: uint` | Mark project as verified |
| `unverify-project` | `project-id: uint` | Remove project verification |

#### Admin Functions

| Function | Parameters | Description |
|----------|------------|-------------|
| `add-verifier` | `verifier: principal` | Add an authorized verifier |
| `remove-verifier` | `verifier: principal` | Remove a verifier |

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-project` | `project-id: uint` | `optional project` | Get project details |
| `get-credibility-score` | `project-id: uint` | `optional scores` | Get full score breakdown |
| `get-total-score` | `project-id: uint` | `optional uint` | Get total score only |
| `get-project-by-token` | `token-contract: principal` | `optional project` | Look up project by token |
| `get-owner-projects` | `owner: principal` | `optional list` | Get all projects for an owner |
| `get-total-projects` | - | `uint` | Total registered projects |
| `get-verified-count` | - | `uint` | Total verified projects |
| `check-verifier` | `address: principal` | `bool` | Check if address is verifier |
| `get-verifier-count` | - | `uint` | Total active verifiers |
| `get-score-snapshot` | `project-id, snapshot-id: uint` | `optional snapshot` | Get historical score |
| `get-snapshot-count` | `project-id: uint` | `{count: uint}` | Get number of snapshots |
| `is-project-verified` | `project-id: uint` | `bool` | Check verification status |
| `is-project-active` | `project-id: uint` | `bool` | Check active status |
| `get-credibility-tier` | `project-id: uint` | `optional string` | Get tier (PLATINUM/GOLD/etc) |

## Deployment

### Local Development (Simnet)

```bash
cd MintCred_contract
clarinet console
```

### Testnet Deployment

1. Configure your deployment settings in `settings/Testnet.toml`

2. Generate deployment plan:
```bash
clarinet deployment generate --testnet
```

3. Apply deployment:
```bash
clarinet deployment apply --testnet
```

### Mainnet Deployment

1. Ensure thorough testing on testnet

2. Configure mainnet settings in `settings/Mainnet.toml`

3. Generate and review deployment plan:
```bash
clarinet deployment generate --mainnet
```

4. Apply deployment (requires funded wallet):
```bash
clarinet deployment apply --mainnet
```

### Post-Deployment Setup

After deployment, the contract owner should:

1. Add authorized verifiers:
```clarity
(contract-call? .MintCred add-verifier 'SP2...VERIFIER1)
(contract-call? .MintCred add-verifier 'SP2...VERIFIER2)
```

2. Establish off-chain infrastructure for:
   - Metric data collection
   - Automated verifier calls
   - Frontend integration

## Security Notes

### Access Control

- **Contract Owner**: The deploying address becomes the immutable contract owner with exclusive rights to manage verifiers
- **Verifiers**: Only authorized verifiers can update project scores and verification status
- **Project Owners**: Can only manage (activate/deactivate) their own projects

### Security Considerations

1. **Immutable Owner**: The contract owner is set at deployment and cannot be changed. Ensure the deploying wallet is secure and properly managed.

2. **Verifier Trust**: The credibility of scores depends on the integrity of authorized verifiers. Implement strict operational security for verifier accounts.

3. **Cooldown Protection**: The 144-block cooldown prevents rapid score manipulation but does not prevent malicious verifiers from setting incorrect scores.

4. **No Token Custody**: This contract does not hold or transfer tokens. It only stores metadata and scores.

5. **Input Validation**: All score inputs are validated against the MAX_SCORE (1000) limit.

6. **Principal Validation**: Token contracts are validated to prevent duplicate registrations.

### Recommendations

- Implement multi-sig for the contract owner address
- Establish a verifier selection and oversight process
- Consider time-locked governance for critical parameter changes
- Monitor verifier activity for anomalous behavior
- Regularly audit verifier accounts and permissions

### Limitations

- Maximum of 20 projects per owner address
- Project names limited to 64 ASCII characters
- Score history is append-only and cannot be modified
- Contract upgrades require new deployment and data migration

## License

MIT License - see LICENSE file for details.

---

Built on [Stacks](https://stacks.co) | Powered by [Clarity](https://clarity-lang.org)
