# ConsultPay

An escrow protocol for consultancy services built on Stacks blockchain, ensuring hourly or retainer fees are secured in tokenized form and released upon verifiable completion milestones.

## Overview

ConsultPay is a decentralized escrow smart contract designed to facilitate trustless transactions between clients and consultants. The protocol enables milestone-based payments, ensuring consultants receive payment for completed work while clients maintain control over fund release until work is verified.

## Features

- **Milestone-Based Payments**: Support for up to 10 milestones per escrow agreement
- **Automatic Fee Calculation**: Built-in platform fee system (default 2.5%) with configurable rates
- **Dispute Resolution**: Built-in dispute mechanism with contract owner arbitration
- **Escrow Status Tracking**: Six distinct states (Created, Funded, In-Progress, Disputed, Completed, Cancelled)
- **Refund Protection**: Clients can request refunds before any milestones are completed
- **Secure Fund Custody**: STX tokens held securely in contract until milestone completion

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Contract Version**: 1.0.0
- **Maximum Milestones**: 10 per escrow
- **Platform Fee**: 2.5% (configurable, max 10%)
- **Token**: STX (native Stacks token)

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller not authorized for this action |
| u101 | ERR-ESCROW-NOT-FOUND | Escrow ID does not exist |
| u102 | ERR-MILESTONE-NOT-FOUND | Milestone ID does not exist |
| u103 | ERR-INVALID-AMOUNT | Invalid amount specified |
| u104 | ERR-ESCROW-NOT-FUNDED | Escrow has not been funded |
| u105 | ERR-MILESTONE-ALREADY-COMPLETED | Milestone already completed |
| u106 | ERR-ESCROW-ALREADY-FUNDED | Escrow already funded |
| u107 | ERR-INSUFFICIENT-FUNDS | Insufficient funds for operation |
| u108 | ERR-ESCROW-IN-DISPUTE | Escrow is currently disputed |
| u109 | ERR-ESCROW-NOT-IN-DISPUTE | Escrow is not in dispute |
| u110 | ERR-INVALID-MILESTONE-COUNT | Invalid milestone count |
| u111 | ERR-ALL-MILESTONES-COMPLETED | All milestones already completed |
| u112 | ERR-ESCROW-CANCELLED | Escrow has been cancelled |

### Escrow Status Values

| Status | Value | Description |
|--------|-------|-------------|
| STATUS-CREATED | u0 | Escrow created, awaiting funding |
| STATUS-FUNDED | u1 | Escrow funded, work can begin |
| STATUS-IN-PROGRESS | u2 | At least one milestone completed |
| STATUS-DISPUTED | u3 | Dispute raised, awaiting resolution |
| STATUS-COMPLETED | u4 | All milestones completed or dispute resolved |
| STATUS-CANCELLED | u5 | Escrow cancelled |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Stacks CLI](https://docs.stacks.co/docs/stacks-cli) (optional, for deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-username/ConsultPay.git
cd ConsultPay
```

2. Install dependencies and check the contract:
```bash
cd ConsultPay_contract
clarinet check
```

3. Run tests:
```bash
clarinet test
```

4. Launch local development console:
```bash
clarinet console
```

## Usage Examples

### Creating an Escrow

```clarity
;; Client creates an escrow with 3 milestones
(contract-call? .ConsultPay create-escrow
  'ST2CONSULTANT123...  ;; consultant address
  u"Website Development Project"  ;; description
  (list u1000000 u2000000 u1500000)  ;; milestone amounts in microSTX
  (list u"Design mockups" u"Frontend development" u"Backend integration")  ;; descriptions
)
;; Returns: (ok u0) - escrow ID
```

### Funding an Escrow

```clarity
;; Client funds the escrow (must send total amount)
(contract-call? .ConsultPay fund-escrow u0)
;; Returns: (ok true)
```

### Completing a Milestone

```clarity
;; Client approves milestone completion, releasing payment to consultant
(contract-call? .ConsultPay complete-milestone u0 u0)  ;; escrow-id, milestone-id
;; Returns: (ok true)
;; Consultant receives: milestone amount - 2.5% platform fee
```

### Raising a Dispute

```clarity
;; Either party can raise a dispute
(contract-call? .ConsultPay raise-dispute u0 u"Work not delivered as specified")
;; Returns: (ok true)
```

### Resolving a Dispute (Contract Owner Only)

```clarity
;; Contract owner resolves dispute by splitting remaining funds
(contract-call? .ConsultPay resolve-dispute
  u0          ;; escrow-id
  u500000     ;; refund to client
  u1000000    ;; payment to consultant
)
;; Returns: (ok true)
```

### Requesting a Refund

```clarity
;; Client requests refund (only if no milestones completed)
(contract-call? .ConsultPay request-refund u0)
;; Returns: (ok true)
```

### Cancelling an Escrow

```clarity
;; Client cancels escrow (only before funding)
(contract-call? .ConsultPay cancel-escrow u0)
;; Returns: (ok true)
```

## Contract Functions Documentation

### Public Functions

#### `create-escrow`
Creates a new escrow agreement between client and consultant.

**Parameters:**
- `consultant`: principal - Address of the consultant
- `description`: string-utf8 256 - Description of the consultancy work
- `milestone-amounts`: list 10 uint - List of milestone payment amounts
- `milestone-descriptions`: list 10 string-utf8 256 - Description for each milestone

**Returns:** `(response uint uint)` - Escrow ID on success

---

#### `fund-escrow`
Funds an existing escrow with STX tokens.

**Parameters:**
- `escrow-id`: uint - ID of the escrow to fund

**Authorization:** Client only

**Returns:** `(response bool uint)`

---

#### `complete-milestone`
Approves a milestone and releases payment to the consultant.

**Parameters:**
- `escrow-id`: uint - ID of the escrow
- `milestone-id`: uint - ID of the milestone to complete

**Authorization:** Client only

**Returns:** `(response bool uint)`

---

#### `raise-dispute`
Raises a dispute on an escrow, freezing further releases.

**Parameters:**
- `escrow-id`: uint - ID of the escrow
- `reason`: string-utf8 256 - Reason for the dispute

**Authorization:** Client or Consultant

**Returns:** `(response bool uint)`

---

#### `resolve-dispute`
Resolves a dispute by distributing remaining funds.

**Parameters:**
- `escrow-id`: uint - ID of the escrow
- `client-refund`: uint - Amount to refund to client
- `consultant-payment`: uint - Amount to pay to consultant

**Authorization:** Contract Owner only

**Returns:** `(response bool uint)`

---

#### `cancel-escrow`
Cancels an unfunded escrow.

**Parameters:**
- `escrow-id`: uint - ID of the escrow

**Authorization:** Client only (before funding)

**Returns:** `(response bool uint)`

---

#### `request-refund`
Requests a full refund for a funded escrow with no completed milestones.

**Parameters:**
- `escrow-id`: uint - ID of the escrow

**Authorization:** Client only

**Returns:** `(response bool uint)`

---

#### `set-platform-fee`
Updates the platform fee rate.

**Parameters:**
- `new-fee`: uint - New fee rate in basis points divided by 10 (max 100 = 10%)

**Authorization:** Contract Owner only

**Returns:** `(response bool uint)`

### Read-Only Functions

#### `get-escrow`
Returns escrow details by ID.

```clarity
(contract-call? .ConsultPay get-escrow u0)
```

---

#### `get-milestone`
Returns milestone details.

```clarity
(contract-call? .ConsultPay get-milestone u0 u0)  ;; escrow-id, milestone-id
```

---

#### `get-dispute`
Returns dispute details for an escrow.

```clarity
(contract-call? .ConsultPay get-dispute u0)
```

---

#### `get-escrow-count`
Returns total number of escrows created.

```clarity
(contract-call? .ConsultPay get-escrow-count)
```

---

#### `get-platform-fee-rate`
Returns current platform fee rate.

```clarity
(contract-call? .ConsultPay get-platform-fee-rate)
```

---

#### `calculate-payout`
Calculates fee and payout for a given amount.

```clarity
(contract-call? .ConsultPay calculate-payout u1000000)
;; Returns: { fee: u2500, payout: u997500 }
```

---

#### `get-status-name`
Returns human-readable status string.

```clarity
(contract-call? .ConsultPay get-status-name u1)
;; Returns: "funded"
```

## Deployment Guide

### Testnet Deployment

1. Configure your Stacks wallet in Clarinet.toml

2. Deploy to testnet:
```bash
clarinet deploy --testnet
```

3. Note the deployed contract address for integration

### Mainnet Deployment

1. Ensure thorough testing on testnet

2. Review and audit the contract code

3. Deploy to mainnet:
```bash
clarinet deploy --mainnet
```

### Post-Deployment Configuration

After deployment, the contract owner may want to:

1. Adjust platform fee if needed:
```clarity
(contract-call? .ConsultPay set-platform-fee u30)  ;; Set to 3%
```

## Security Notes

### Access Control

- **Client Actions**: create-escrow, fund-escrow, complete-milestone, cancel-escrow, request-refund, raise-dispute
- **Consultant Actions**: raise-dispute
- **Owner Actions**: resolve-dispute, set-platform-fee

### Important Considerations

1. **Fund Security**: All STX funds are held in the contract until released via milestone completion or dispute resolution.

2. **Dispute Resolution**: The contract owner has final authority in dispute resolution. Users should verify the owner address is trusted.

3. **Fee Transparency**: Platform fees are deducted from each milestone payment, not from the total escrow amount.

4. **Refund Limitations**: Refunds are only available before any milestones are completed.

5. **Cancellation Window**: Escrows can only be cancelled before funding.

6. **Milestone Order**: Milestones can be completed in any order (not necessarily sequential).

### Best Practices

- Verify the consultant address before creating an escrow
- Use clear, detailed milestone descriptions
- Fund escrow only when ready to begin work
- Complete milestones promptly upon work verification
- Raise disputes early if issues arise
- Keep documentation of all agreements outside the blockchain

### Audit Status

This contract should be professionally audited before mainnet deployment with significant funds.

## Data Structures

### Escrow Data

```clarity
{
  client: principal,
  consultant: principal,
  total-amount: uint,
  funded-amount: uint,
  released-amount: uint,
  milestone-count: uint,
  completed-milestones: uint,
  status: uint,
  created-at: uint,
  description: (string-utf8 256)
}
```

### Milestone Data

```clarity
{
  amount: uint,
  description: (string-utf8 256),
  completed: bool,
  released: bool
}
```

### Dispute Data

```clarity
{
  raised-by: principal,
  reason: (string-utf8 256),
  raised-at: uint,
  resolved: bool
}
```

## License

MIT License

## Contributing

Contributions are welcome! Please submit pull requests with tests and documentation updates.

## Support

For questions and support, please open an issue in the GitHub repository.
