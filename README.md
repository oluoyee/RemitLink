# RemitLink

A low-fee escrow solution for cross-border tokenized remittances on the Stacks blockchain. RemitLink provides secure, traceable funds transfer between wallets with built-in escrow protection and dispute resolution mechanisms.

## Overview

RemitLink is a Clarity smart contract designed to facilitate secure cross-border remittances using STX tokens. The contract implements an escrow system that holds funds until the sender confirms release, protecting both parties in a transaction. With a default fee of just 0.5%, RemitLink offers a cost-effective alternative to traditional remittance services.

## Features

- **Escrow Protection**: Funds are held securely in escrow until the sender explicitly releases them
- **Low Transaction Fees**: Default fee rate of 0.5% (50 basis points) with a maximum cap of 10%
- **Dispute Resolution**: Built-in dispute mechanism with admin arbitration
- **Flexible Refund System**: Either party can initiate refunds for pending escrows
- **Transaction Traceability**: All escrows are tracked with unique IDs and timestamps
- **User History**: Complete transaction history tracking for both senders and recipients
- **Memo Support**: Attach up to 256-character ASCII memos to transactions
- **Admin Controls**: Contract owner can manage fee rates and withdraw collected fees

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Clarity Version**: 3
- **Epoch**: Latest
- **Token**: STX (native Stacks token)

### Contract Architecture

The contract consists of:
- **Data Maps**: Store escrow records, user-escrow mappings, and transaction counts
- **Public Functions**: 8 core functions for creating and managing escrows
- **Read-Only Functions**: 6 query functions for retrieving contract state
- **Private Functions**: Internal helpers for fee calculation and tracking

### Escrow Lifecycle

1. **Pending** (status: 1) - Initial state after escrow creation
2. **Completed** (status: 2) - Funds released to recipient
3. **Refunded** (status: 3) - Funds returned to sender
4. **Disputed** (status: 4) - Awaiting admin resolution

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- [Node.js](https://nodejs.org/) (v14 or higher)
- [Stacks Wallet](https://www.hiro.so/wallet) - For deployment and interaction

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd RemitLink
```

2. Navigate to the contract directory:
```bash
cd RemitLink_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify contract integrity:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Creating an Escrow

Create a new escrow to send funds to a recipient:

```clarity
(contract-call? .RemitLink create-escrow
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM  ;; recipient address
  u1000000                                    ;; amount in microSTX (1 STX)
  "Monthly remittance - January 2024"        ;; memo
)
```

**Returns**: `(ok u1)` - The escrow ID

**Cost**: Amount + 0.5% fee (e.g., 1.005 STX for 1 STX transfer)

### Releasing Funds

Once the sender confirms the recipient should receive the funds:

```clarity
(contract-call? .RemitLink release-escrow u1)
```

**Authorization**: Only the sender can release funds

**Effect**: Transfers the escrowed amount to the recipient, fee is retained by contract

### Refunding an Escrow

Cancel a transaction and return funds to sender:

```clarity
(contract-call? .RemitLink refund-escrow u1)
```

**Authorization**: Both sender and recipient can initiate refunds

**Effect**: Returns amount + fee to the original sender

### Disputing an Escrow

Mark an escrow as disputed when there's a problem:

```clarity
(contract-call? .RemitLink dispute-escrow u1)
```

**Authorization**: Either party can raise a dispute

**Effect**: Locks the escrow until admin resolves the dispute

### Querying Escrow Details

Retrieve complete information about an escrow:

```clarity
(contract-call? .RemitLink get-escrow u1)
```

**Returns**:
```clarity
{
  sender: principal,
  recipient: principal,
  amount: uint,
  fee: uint,
  status: uint,
  created-at: uint,
  completed-at: (optional uint),
  memo: (string-ascii 256)
}
```

### Checking Fee Rates

Calculate the fee for a specific amount:

```clarity
(contract-call? .RemitLink calculate-escrow-fee u1000000)
```

**Returns**: `(ok u5000)` - Fee in microSTX (0.005 STX for 1 STX)

### Getting User Transaction History

Retrieve the number of escrows for a user:

```clarity
(contract-call? .RemitLink get-user-escrow-count
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
)
```

Get a specific escrow by user index:

```clarity
(contract-call? .RemitLink get-user-escrow-by-index
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  u0  ;; first escrow
)
```

## Contract Functions Documentation

### Public Functions

#### `create-escrow`
```clarity
(define-public (create-escrow
  (recipient principal)
  (amount uint)
  (memo (string-ascii 256))
) (response uint uint))
```
Creates a new escrow transaction, transferring amount + fee to the contract.

**Parameters**:
- `recipient`: The address that will receive the funds
- `amount`: The amount to send in microSTX
- `memo`: Optional description of the transaction (max 256 characters)

**Returns**: Escrow ID on success

**Errors**:
- `u105`: Invalid amount (amount must be > 0)
- `u106`: Transfer failed (insufficient balance)

---

#### `release-escrow`
```clarity
(define-public (release-escrow (escrow-id uint))
  (response bool uint))
```
Releases funds from escrow to the recipient.

**Parameters**:
- `escrow-id`: The ID of the escrow to release

**Authorization**: Only the sender

**Errors**:
- `u101`: Escrow not found
- `u102`: Unauthorized (not the sender)
- `u109`: Invalid status (not pending)

---

#### `refund-escrow`
```clarity
(define-public (refund-escrow (escrow-id uint))
  (response bool uint))
```
Refunds the escrowed amount plus fee back to the sender.

**Parameters**:
- `escrow-id`: The ID of the escrow to refund

**Authorization**: Sender or recipient

**Errors**:
- `u101`: Escrow not found
- `u102`: Unauthorized
- `u109`: Invalid status (not pending)

---

#### `dispute-escrow`
```clarity
(define-public (dispute-escrow (escrow-id uint))
  (response bool uint))
```
Marks an escrow as disputed, preventing release or refund until resolved.

**Parameters**:
- `escrow-id`: The ID of the escrow to dispute

**Authorization**: Sender or recipient

**Errors**:
- `u101`: Escrow not found
- `u102`: Unauthorized
- `u109`: Invalid status (not pending)

---

#### `resolve-dispute`
```clarity
(define-public (resolve-dispute
  (escrow-id uint)
  (release-to-recipient bool)
) (response bool uint))
```
Resolves a disputed escrow by either releasing to recipient or refunding to sender.

**Parameters**:
- `escrow-id`: The ID of the disputed escrow
- `release-to-recipient`: true to release funds to recipient, false to refund sender

**Authorization**: Contract owner only

**Errors**:
- `u100`: Owner only
- `u101`: Escrow not found
- `u109`: Invalid status (not disputed)

---

#### `set-fee-rate`
```clarity
(define-public (set-fee-rate (new-fee-rate uint))
  (response bool uint))
```
Updates the fee rate for new escrows.

**Parameters**:
- `new-fee-rate`: New fee rate in basis points (e.g., 50 = 0.5%, 100 = 1%)

**Authorization**: Contract owner only

**Constraints**: Maximum fee rate is 1000 (10%)

**Errors**:
- `u100`: Owner only
- `u105`: Invalid amount (exceeds 10%)

---

#### `withdraw-fees`
```clarity
(define-public (withdraw-fees
  (amount uint)
  (recipient principal)
) (response bool uint))
```
Withdraws collected fees from the contract.

**Parameters**:
- `amount`: Amount to withdraw in microSTX
- `recipient`: Address to receive the fees

**Authorization**: Contract owner only

**Errors**:
- `u100`: Owner only
- `u108`: Insufficient balance (exceeds collected fees)

---

### Read-Only Functions

#### `get-escrow`
```clarity
(define-read-only (get-escrow (escrow-id uint))
  (optional {...}))
```
Retrieves complete escrow details.

---

#### `get-fee-rate`
```clarity
(define-read-only (get-fee-rate) (response uint uint))
```
Returns the current fee rate in basis points.

---

#### `get-total-fees-collected`
```clarity
(define-read-only (get-total-fees-collected)
  (response uint uint))
```
Returns the total fees collected by the contract.

---

#### `get-user-escrow-count`
```clarity
(define-read-only (get-user-escrow-count (user principal))
  (response uint uint))
```
Returns the number of escrows associated with a user.

---

#### `get-user-escrow-by-index`
```clarity
(define-read-only (get-user-escrow-by-index
  (user principal)
  (index uint)
) (response uint uint))
```
Returns the escrow ID at a specific index for a user.

---

#### `calculate-escrow-fee`
```clarity
(define-read-only (calculate-escrow-fee (amount uint))
  (response uint uint))
```
Calculates the fee for a given amount based on current fee rate.

---

## Deployment Guide

### Testnet Deployment

1. Configure your testnet settings in `RemitLink_contract/settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deploy --testnet
```

3. Note the deployed contract address for interaction

### Mainnet Deployment

1. Review and update `RemitLink_contract/settings/Mainnet.toml`

2. Ensure you have sufficient STX in your deployment wallet

3. Deploy to mainnet:
```bash
clarinet deploy --mainnet
```

4. Verify contract deployment on a Stacks explorer

### Post-Deployment Configuration

After deployment, the contract owner can:

1. Adjust fee rate if needed:
```clarity
(contract-call? .RemitLink set-fee-rate u30)  ;; Set to 0.3%
```

2. Monitor contract through read-only functions

3. Set up monitoring for dispute events

## Security Notes

### Security Features

- **Escrow Protection**: Funds are locked in the contract until explicitly released
- **Authorization Controls**: Strict access control on all state-changing functions
- **Status Validation**: Prevents invalid state transitions
- **Overflow Protection**: Uses Clarity's built-in safe math operations
- **Owner Restrictions**: Admin functions require contract owner authentication

### Best Practices

1. **Verify Recipients**: Always double-check recipient addresses before creating escrows
2. **Use Descriptive Memos**: Include clear transaction descriptions for record-keeping
3. **Monitor Transactions**: Track escrow IDs and verify completion
4. **Dispute Resolution**: Contact contract admin promptly if disputes arise
5. **Fee Awareness**: Calculate total costs (amount + fee) before initiating transactions

### Known Limitations

- **No Automatic Release**: Sender must manually release funds; no time-based auto-release
- **Single Currency**: Only supports STX; does not support SIP-010 tokens
- **No Multi-Signature**: Single-party release control; no multi-sig requirements
- **Admin Dependency**: Dispute resolution requires contract owner intervention
- **No Partial Releases**: Escrow amounts must be released or refunded in full

### Error Codes Reference

| Code | Constant | Description |
|------|----------|-------------|
| u100 | err-owner-only | Action requires contract owner privileges |
| u101 | err-not-found | Escrow ID does not exist |
| u102 | err-unauthorized | Caller is not authorized for this action |
| u103 | err-already-released | Escrow has already been released |
| u104 | err-already-refunded | Escrow has already been refunded |
| u105 | err-invalid-amount | Amount is invalid or exceeds limits |
| u106 | err-transfer-failed | STX transfer operation failed |
| u107 | err-already-exists | Resource already exists |
| u108 | err-insufficient-balance | Insufficient balance for operation |
| u109 | err-invalid-status | Escrow status does not permit this action |

## Auditing and Testing

### Recommended Testing

Before deploying to mainnet, thoroughly test:

1. **Happy Path**: Create, release, and verify successful escrows
2. **Refund Scenarios**: Test both sender and recipient-initiated refunds
3. **Dispute Workflow**: Verify dispute creation and admin resolution
4. **Edge Cases**: Test with minimum/maximum amounts, invalid addresses
5. **Authorization**: Confirm unauthorized actions are rejected
6. **Fee Calculations**: Verify fee accuracy at various amounts and rates

### Security Audit Checklist

- [ ] Review all public function access controls
- [ ] Test escrow state transitions
- [ ] Verify fee calculation logic
- [ ] Test withdrawal limits and validations
- [ ] Review arithmetic operations for overflows
- [ ] Test contract with multiple concurrent escrows
- [ ] Verify user escrow tracking accuracy
- [ ] Test admin functions with non-owner accounts

## Contributing

Contributions are welcome. Please ensure:

1. All code follows Clarity best practices
2. New features include comprehensive tests
3. Documentation is updated to reflect changes
4. Security implications are considered and documented

## License

Please refer to the LICENSE file in the repository for licensing information.

## Support and Contact

For issues, questions, or support:

- Open an issue in the repository
- Review existing documentation and code comments
- Check Stacks community resources for Clarity development help

## Disclaimer

This smart contract handles financial transactions. Users should:

- Understand the risks of blockchain transactions
- Verify all transaction details before confirming
- Test thoroughly on testnet before mainnet use
- Conduct independent security audits for production deployments
- Be aware that transactions on the blockchain are irreversible

Use at your own risk. The developers assume no liability for losses incurred through the use of this contract.
