# PlanChain

Neighborhood development governance with participatory voting and escrow-managed infrastructure prioritization.

PlanChain is a smart contract built on the Stacks blockchain that enables residents to propose, vote on, and fund neighborhood infrastructure projects. STX funds are held in escrow and released only when a project passes community voting thresholds. Each proposal moves through a defined lifecycle: open for voting, then approved or rejected, followed by fund release or refund.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Project Structure](#project-structure)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
  - [Public Functions](#public-functions)
  - [Read-Only Functions](#read-only-functions)
- [Proposal Lifecycle](#proposal-lifecycle)
- [Governance Parameters](#governance-parameters)
- [Error Codes](#error-codes)
- [Deployment Guide](#deployment-guide)
- [Testing](#testing)
- [Security Notes](#security-notes)

---

## Features

- **Resident Registration** - Only verified neighborhood residents may create proposals or cast votes. Registration is open to anyone, or the contract owner may register residents on behalf of others during onboarding.
- **Escrow-Backed Proposals** - When a resident submits a proposal, the full project budget is transferred from their wallet into the contract escrow at submission time, ensuring committed, funded proposals.
- **Participatory Voting** - Registered residents vote yes or no on open proposals. Each resident may cast exactly one vote per proposal. Voting is open for the duration window specified at proposal creation.
- **Quorum and Threshold Governance** - Proposals are approved only when a minimum number of unique voters participate (quorum) and when at least 60% of votes are in favor (approval threshold).
- **Automated Finalization** - After the voting window closes, any account can trigger finalization. The contract evaluates quorum and threshold independently and updates the proposal status accordingly.
- **Funds Release on Approval** - When the contract owner executes an approved proposal, escrowed STX are released to the contract owner, representing the municipal or infrastructure body responsible for project delivery.
- **Full Refund on Rejection or Cancellation** - If a proposal is rejected, the original proposer can reclaim their escrowed funds. If a proposal is cancelled before voting ends, the escrow is returned immediately.
- **Transparent On-Chain State** - All proposals, votes, resident profiles, contributions, and platform-wide counters are readable on-chain with no off-chain dependency.
- **Category-Based Classification** - Proposals carry a category field (e.g., "road", "park", "lighting", "drainage") to support filtering and prioritization by infrastructure type.

---

## Technical Specifications

| Property            | Value                                      |
|---------------------|--------------------------------------------|
| Blockchain          | Stacks                                     |
| Language            | Clarity 3                                  |
| Epoch               | Latest                                     |
| Contract Name       | PlanChain                                  |
| Toolchain           | Clarinet                                   |
| Test Framework      | Vitest with clarinet-js-sdk                |
| STX Unit            | micro-STX (1 STX = 1,000,000 micro-STX)    |
| Approval Threshold  | 60% of votes must be yes                   |
| Minimum Quorum      | 3 unique voters                            |
| Minimum Duration    | 144 blocks (~24 hours on Stacks)           |
| Maximum Duration    | 10,080 blocks (~70 days on Stacks)         |

---

## Project Structure

```
PlanChain/
├── README.md
├── .gitignore
└── PlanChain_contract/
    ├── Clarinet.toml                  # Project manifest and analysis config
    ├── package.json                   # Test runner dependencies
    ├── vitest.config.js               # Vitest configuration
    ├── tsconfig.json                  # TypeScript configuration
    ├── contracts/
    │   └── PlanChain.clar             # Main smart contract
    ├── tests/
    │   └── PlanChain.test.ts          # Unit tests
    └── settings/
        ├── Devnet.toml                # Local development network settings
        ├── Testnet.toml               # Stacks Testnet settings
        └── Mainnet.toml               # Stacks Mainnet settings
```

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- [Node.js](https://nodejs.org/) v18 or later
- [npm](https://www.npmjs.com/) or compatible package manager

### Install Clarinet

Using Homebrew (macOS/Linux):

```bash
brew install clarinet
```

Or using the installer script:

```bash
curl -sSfL https://raw.githubusercontent.com/hirosystems/clarinet/main/install.sh | sh
```

Verify the installation:

```bash
clarinet --version
```

### Clone and Set Up the Project

```bash
git clone <repository-url>
cd PlanChain/PlanChain_contract
npm install
```

### Verify the Contract

```bash
clarinet check
```

---

## Usage Examples

All examples use the Clarinet console. Start it from the `PlanChain_contract` directory:

```bash
clarinet console
```

### Register as a Resident

```clarity
(contract-call? .PlanChain register-resident)
```

### Register Another Address (Contract Owner Only)

```clarity
(contract-call? .PlanChain register-resident-for 'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC)
```

### Create an Infrastructure Proposal

The proposer must have sufficient STX to cover the budget. The budget is transferred into escrow at submission.

```clarity
(contract-call? .PlanChain create-proposal
  "Resurface Elm Street"
  "Repave 400m of Elm Street between Oak Ave and Pine Rd due to significant pothole damage."
  "road"
  u5000000000
  u1008)
```

- Title: up to 64 ASCII characters
- Description: up to 256 ASCII characters
- Category: up to 32 ASCII characters
- Budget: in micro-STX (u5000000000 = 5,000 STX)
- Duration: in blocks (u1008 = approximately 7 days)

Returns `(ok proposal-id)` on success.

### Cast a Vote

```clarity
;; Vote in favor
(contract-call? .PlanChain cast-vote u1 true)

;; Vote against
(contract-call? .PlanChain cast-vote u1 false)
```

### Finalize a Proposal

Callable by anyone after the voting window has expired:

```clarity
(contract-call? .PlanChain finalize-proposal u1)
```

Returns `(ok status-code)` where status codes are:
- `u1` = Approved
- `u2` = Rejected

### Execute an Approved Proposal (Contract Owner Only)

```clarity
(contract-call? .PlanChain execute-proposal u1)
```

Releases the escrowed STX to the contract owner.

### Reclaim Funds from a Rejected Proposal

```clarity
(contract-call? .PlanChain reclaim-funds u1)
```

Returns `(ok amount)` in micro-STX on success.

### Cancel an Open Proposal (Proposer Only)

```clarity
(contract-call? .PlanChain cancel-proposal u1)
```

Immediately refunds the full escrow to the proposer.

### Query Proposal Details

```clarity
(contract-call? .PlanChain get-proposal u1)
```

### Check Live Outcome Preview

```clarity
(contract-call? .PlanChain get-proposal-outcome u1)
```

Returns quorum status, threshold status, vote counts, and whether voting is still open.

### Check Platform Statistics

```clarity
(contract-call? .PlanChain get-stats)
```

Returns total proposal count, total STX held in escrow, and total registered residents.

---

## Contract Functions

### Public Functions

#### `register-resident`

Registers the transaction sender as a neighborhood resident.

| Parameter | Type | Description |
|-----------|------|-------------|
| none      |      |             |

Returns: `(ok true)` or `ERR-ALREADY-REGISTERED`

---

#### `register-resident-for`

Registers another principal as a resident. Restricted to the contract owner.

| Parameter | Type      | Description                     |
|-----------|-----------|---------------------------------|
| addr      | principal | Address to register as resident |

Returns: `(ok true)` or `ERR-NOT-AUTHORIZED` / `ERR-ALREADY-REGISTERED`

---

#### `create-proposal`

Creates a new infrastructure proposal and transfers the full budget into escrow.

| Parameter   | Type             | Description                                       |
|-------------|------------------|---------------------------------------------------|
| title       | string-ascii 64  | Short name for the proposal                       |
| description | string-ascii 256 | Detailed description of the infrastructure work   |
| category    | string-ascii 32  | Infrastructure category (e.g. "road", "park")     |
| budget      | uint             | Project cost in micro-STX                         |
| duration    | uint             | Voting window length in blocks (144 to 10,080)    |

Returns: `(ok proposal-id)` on success.

Guards:
- Caller must be a registered resident
- Title must be non-empty
- Budget must be greater than zero
- Duration must be between `MIN-DURATION` (144) and `MAX-DURATION` (10,080)

---

#### `cast-vote`

Casts a vote on an open proposal. Each resident may vote once per proposal.

| Parameter   | Type | Description                               |
|-------------|------|-------------------------------------------|
| proposal-id | uint | The ID of the proposal to vote on         |
| support     | bool | `true` for yes, `false` for no            |

Returns: `(ok true)` on success.

Guards:
- Caller must be a registered resident
- Proposal must have status OPEN
- Current block height must be within the voting window
- Caller must not have already voted on this proposal

---

#### `finalize-proposal`

Evaluates a proposal after its voting window has closed and sets the final status to APPROVED or REJECTED. Callable by any account.

| Parameter   | Type | Description                      |
|-------------|------|----------------------------------|
| proposal-id | uint | The ID of the proposal to close  |

Returns: `(ok status-code)` where `u1` = Approved, `u2` = Rejected.

Guards:
- Proposal must have status OPEN
- Current block height must be past `voting-ends`

Approval requires both:
- `voter-count >= MIN-QUORUM` (3 voters)
- `yes-votes / voter-count >= APPROVAL-THRESHOLD` (60%)

---

#### `execute-proposal`

Releases escrowed funds to the contract owner for an approved proposal. Restricted to the contract owner.

| Parameter   | Type | Description                          |
|-------------|------|--------------------------------------|
| proposal-id | uint | The ID of the approved proposal      |

Returns: `(ok true)` on success.

Guards:
- Caller must be the contract owner
- Proposal status must be APPROVED

---

#### `reclaim-funds`

Returns escrowed funds to the original proposer for a rejected proposal.

| Parameter   | Type | Description                         |
|-------------|------|-------------------------------------|
| proposal-id | uint | The ID of the rejected proposal     |

Returns: `(ok amount)` in micro-STX on success.

Guards:
- Proposal status must be REJECTED
- Caller must have a non-zero escrow contribution recorded

---

#### `cancel-proposal`

Cancels an open proposal before voting ends and immediately refunds the escrow to the proposer.

| Parameter   | Type | Description                       |
|-------------|------|-----------------------------------|
| proposal-id | uint | The ID of the open proposal       |

Returns: `(ok true)` on success.

Guards:
- Caller must be the original proposer
- Proposal status must be OPEN

---

### Read-Only Functions

#### `get-proposal`

Returns the full proposal record for a given ID.

```clarity
(get-proposal proposal-id)
```

Returns an optional tuple containing: `proposer`, `title`, `description`, `category`, `budget`, `yes-votes`, `no-votes`, `voter-count`, `status`, `created-at`, `voting-ends`, `executed-at`.

---

#### `get-vote`

Returns the vote record for a specific voter on a specific proposal.

```clarity
(get-vote proposal-id voter)
```

Returns an optional tuple with field `support` (bool).

---

#### `get-resident`

Returns the resident profile for a given principal.

```clarity
(get-resident addr)
```

Returns an optional tuple containing: `registered-at`, `proposals-created`, `votes-cast`.

---

#### `is-registered`

Checks whether an address is a registered resident.

```clarity
(is-registered addr)
```

Returns `true` or `false`.

---

#### `get-contribution`

Returns the escrow contribution record for a contributor on a specific proposal.

```clarity
(get-contribution proposal-id contributor)
```

Returns an optional tuple with field `amount` (uint, in micro-STX).

---

#### `get-stats`

Returns platform-wide counters.

```clarity
(get-stats)
```

Returns a tuple with: `proposal-count`, `total-escrow` (micro-STX), `resident-count`.

---

#### `get-proposal-outcome`

Returns a live preview of the current outcome for a proposal without triggering finalization.

```clarity
(get-proposal-outcome proposal-id)
```

Returns `(ok { quorum-met, threshold-met, voting-open, yes-votes, no-votes, voter-count, status })` or `ERR-PROPOSAL-NOT-FOUND`.

---

#### `get-governance-params`

Returns the immutable governance parameters of the contract.

```clarity
(get-governance-params)
```

Returns a tuple with: `approval-threshold` (60), `min-quorum` (3), `min-duration` (144), `max-duration` (10080).

---

## Proposal Lifecycle

```
                   +------------------+
                   |   create-proposal |
                   |  (funds escrowed) |
                   +--------+---------+
                            |
                            v
                     [ STATUS-OPEN ]
                     (voting active)
                    /               \
         cancel-proposal         voting ends
         (proposer only)             |
               |                finalize-proposal
               v                    |
        [ STATUS-CANCELLED ]     (anyone)
        (escrow refunded)           |
                             +------+------+
                             |             |
                    quorum + threshold   quorum or threshold
                        both met           not met
                             |             |
                             v             v
                      [ STATUS-APPROVED ] [ STATUS-REJECTED ]
                             |             |
                   execute-proposal    reclaim-funds
                   (owner only)        (proposer only)
                             |             |
                             v             v
                      [ STATUS-EXECUTED ]  (escrow refunded)
                      (funds released)
```

**Status Codes:**

| Code | Constant         | Meaning                                         |
|------|------------------|-------------------------------------------------|
| u0   | STATUS-OPEN      | Proposal is active and accepting votes          |
| u1   | STATUS-APPROVED  | Passed quorum and threshold; awaiting execution |
| u2   | STATUS-REJECTED  | Failed quorum or threshold; refund available    |
| u3   | STATUS-EXECUTED  | Funds released to contract owner                |
| u4   | STATUS-CANCELLED | Cancelled by proposer; escrow refunded          |

---

## Governance Parameters

All governance parameters are defined as constants in the contract and are immutable after deployment.

| Parameter           | Value  | Meaning                                                  |
|---------------------|--------|----------------------------------------------------------|
| APPROVAL-THRESHOLD  | 60     | Minimum percentage of yes votes required for approval    |
| MIN-QUORUM          | 3      | Minimum number of unique voters for a valid vote         |
| MIN-DURATION        | 144    | Minimum voting period in blocks (~24 hours)              |
| MAX-DURATION        | 10,080 | Maximum voting period in blocks (~70 days)               |

Block times on Stacks average approximately 10 minutes, producing roughly 144 blocks per day.

---

## Error Codes

| Error Constant          | Code | Trigger Condition                                              |
|-------------------------|------|----------------------------------------------------------------|
| ERR-NOT-AUTHORIZED      | u100 | Caller is not the contract owner or proposal owner             |
| ERR-PROPOSAL-NOT-FOUND  | u101 | No proposal exists with the given ID                           |
| ERR-PROPOSAL-NOT-OPEN   | u102 | Action requires STATUS-OPEN but proposal is in another state   |
| ERR-ALREADY-VOTED       | u103 | Caller has already voted on this proposal                      |
| ERR-VOTING-CLOSED       | u104 | Voting window has expired                                      |
| ERR-VOTING-STILL-OPEN   | u105 | Finalization attempted before voting window expires            |
| ERR-INSUFFICIENT-FUNDS  | u106 | No escrow contribution found or amount is zero                 |
| ERR-INVALID-AMOUNT      | u107 | Budget is zero or otherwise invalid                            |
| ERR-INVALID-DURATION    | u108 | Duration is below MIN-DURATION or above MAX-DURATION           |
| ERR-ALREADY-FINALIZED   | u109 | Proposal has already been finalized or cancelled               |
| ERR-NOT-REGISTERED      | u110 | Caller is not a registered resident                            |
| ERR-ALREADY-REGISTERED  | u111 | Address is already registered as a resident                    |
| ERR-TRANSFER-FAILED     | u112 | STX transfer failed                                            |
| ERR-INVALID-TITLE       | u113 | Proposal title is empty                                        |

---

## Deployment Guide

### Local Development (Devnet)

Start a local Stacks devnet and deploy the contract:

```bash
cd PlanChain_contract
clarinet integrate
```

Clarinet will spin up a local chain, deploy all contracts from `Clarinet.toml`, and make accounts from `settings/Devnet.toml` available.

### Testnet Deployment

1. Ensure you have a Stacks wallet funded with Testnet STX (available from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet)).

2. Deploy using the Clarinet deployment plan or the Stacks CLI:

```bash
clarinet deployments apply --testnet --secret-key <your-private-key>
```

3. Verify the contract on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Ensure the deploying wallet holds sufficient STX for contract deployment fees.

2. Review all constants carefully before deployment. Parameters such as `APPROVAL-THRESHOLD`, `MIN-QUORUM`, `MIN-DURATION`, and `MAX-DURATION` are immutable after deployment.

3. The account that deploys the contract becomes `CONTRACT-OWNER`. This address retains the authority to:
   - Register residents on behalf of others via `register-resident-for`
   - Execute approved proposals and receive released escrow funds via `execute-proposal`

4. Deploy using the Stacks CLI or Clarinet:

```bash
clarinet deployments apply --mainnet --secret-key <your-private-key>
```

5. After deployment, verify the contract address and confirm state with:

```clarity
(contract-call? .PlanChain get-governance-params)
(contract-call? .PlanChain get-stats)
```

---

## Testing

Tests are located in `PlanChain_contract/tests/PlanChain.test.ts` and run using Vitest with the `clarinet-js-sdk` environment.

### Install Test Dependencies

```bash
cd PlanChain_contract
npm install
```

### Run Tests

```bash
npm test
```

### Run Tests with Coverage and Cost Analysis

```bash
npm run test:report
```

### Watch Mode (re-runs on contract or test file changes)

```bash
npm run test:watch
```

### Writing Additional Tests

Tests use the `simnet` global provided by the `vitest-environment-clarinet` package. Simnet simulates a local Stacks chain in memory, allowing calls to public and read-only functions without a live network.

Example test structure:

```typescript
import { describe, expect, it } from "vitest";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const wallet1  = accounts.get("wallet_1")!;

describe("PlanChain", () => {
  it("allows a new address to register as resident", () => {
    const { result } = simnet.callPublicFn(
      "PlanChain",
      "register-resident",
      [],
      wallet1
    );
    expect(result).toBeOk(Cl.bool(true));
  });
});
```

---

## Security Notes

**Reentrancy Protection**
The `reclaim-funds` and `cancel-proposal` functions zero out the escrow contribution record before executing the STX transfer. This prevents a caller from triggering multiple withdrawals in the same call chain.

**Access Control**
- `register-resident-for` and `execute-proposal` are restricted to `CONTRACT-OWNER`, which is set at deployment time as the deploying transaction sender. This value is immutable.
- `cancel-proposal` is restricted to the original proposer. No other account may cancel.
- Voting and proposal creation require verified resident registration, preventing arbitrary participation.

**Double-Vote Prevention**
The `votes` map uses a composite key of `proposal-id` and `voter`. The `cast-vote` function asserts that no record exists for this key before recording the vote, making double voting impossible.

**Immutable Governance Parameters**
All thresholds and duration limits are defined as on-chain constants and cannot be changed after deployment. There is no administrative upgrade mechanism, which eliminates the risk of parameter manipulation post-deployment.

**Escrow Integrity**
- Funds are transferred into the contract at proposal creation, not incrementally. This guarantees that every open proposal has its full budget available for release or refund.
- The `total-escrow` data variable is decremented on execution, cancellation, and reclaim to maintain an accurate accounting balance.
- The contract does not pool funds across proposals; each proposal's contribution is tracked independently via `escrow-contributions`.

**No Upgrade Mechanism**
The contract does not implement a proxy pattern or any upgrade path. Once deployed, the logic is fixed. Ensure thorough testing on devnet and testnet before mainnet deployment.

**Block Height Dependency**
Voting windows are defined in block heights, not wall-clock time. Block production rates on Stacks are variable. The constants assume approximately 10 minutes per block, but actual block times may differ, affecting the practical duration of voting periods.

**Minimum Quorum Requirement**
A proposal with zero votes is always rejected during finalization. The `meets-threshold` function returns `false` when `total-votes` is zero, guarding against division-by-zero and ensuring proposals with no engagement are not accidentally approved.

---

## License

ISC
