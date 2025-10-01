# STX Collateral Lending Protocol

## Overview

A decentralized peer-to-peer lending platform built on the Stacks blockchain that enables users to borrow USD-pegged stablecoins against STX collateral. The protocol maintains solvency through over-collateralization requirements, real-time price feeds, and automated liquidation mechanisms.

## Key Features

- Collateralized lending with STX tokens
- Over-collateralization requirements to protect lenders
- Automated liquidation system for undercollateralized positions
- Real-time price oracle integration
- Governance controls for protocol parameters
- Fee management system
- Comprehensive position monitoring

## Protocol Parameters

- Minimum Collateral Ratio: 150%
- Liquidation Threshold: 130%
- Maximum Fee Percentage: 10%
- Default Fee Percentage: 1%

## Core Functions

### Account Management

#### open-account
Initializes a new lending account for the transaction sender.

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-BORROWER-ACCOUNT-ALREADY-EXISTS` if account already exists

### Collateral Operations

#### add-collateral
Deposits STX tokens as collateral into the sender's account.

**Parameters:**
- `amount` (uint): Amount of STX to deposit

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-BORROWER-ACCOUNT-NOT-FOUND` if account doesn't exist
- `ERR-ZERO-AMOUNT-NOT-ALLOWED` if amount is zero
- `ERR-INVALID-TRANSACTION-AMOUNT` if amount causes overflow

#### remove-collateral
Withdraws collateral while maintaining minimum collateralization requirements.

**Parameters:**
- `amount` (uint): Amount of STX to withdraw

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-BORROWER-ACCOUNT-NOT-FOUND` if account doesn't exist
- `ERR-ZERO-AMOUNT-NOT-ALLOWED` if amount is zero
- `ERR-INSUFFICIENT-COLLATERAL-BALANCE` if insufficient collateral
- `ERR-INADEQUATE-COLLATERAL-RATIO` if withdrawal would violate minimum ratio

### Borrowing Operations

#### borrow
Issues a new loan to the borrower backed by their collateral.

**Parameters:**
- `loan-amount` (uint): Amount to borrow

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-BORROWER-ACCOUNT-NOT-FOUND` if account doesn't exist
- `ERR-ZERO-AMOUNT-NOT-ALLOWED` if amount is zero
- `ERR-INADEQUATE-COLLATERAL-RATIO` if loan would exceed max borrowing capacity
- `ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY` if protocol lacks funds

#### repay
Repays outstanding loan debt with protocol fees deducted.

**Parameters:**
- `payment-amount` (uint): Amount to repay

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-BORROWER-ACCOUNT-NOT-FOUND` if account doesn't exist
- `ERR-ZERO-AMOUNT-NOT-ALLOWED` if amount is zero

### Liquidation

#### liquidate
Liquidates an undercollateralized position by repaying debt and seizing collateral.

**Parameters:**
- `target-account` (principal): Account to liquidate

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-LIQUIDATION-CONDITIONS-NOT-MET` if position is not liquidatable
- `ERR-BORROWER-ACCOUNT-NOT-FOUND` if account doesn't exist
- `ERR-INVALID-TRANSACTION-AMOUNT` if collateral or debt is zero

### Administrative Functions

#### update-price
Updates the price feed for a specific asset ticker. Admin only.

**Parameters:**
- `ticker` (string-ascii 32): Asset ticker symbol
- `new-price` (uint): New price in USD cents

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-UNAUTHORIZED-ACCESS` if caller is not admin
- `ERR-ZERO-AMOUNT-NOT-ALLOWED` if price is zero
- `ERR-INVALID-TRANSACTION-AMOUNT` if ticker is empty

#### set-fee-rate
Modifies the protocol fee rate charged on repayments. Admin only.

**Parameters:**
- `new-rate` (uint): New fee rate percentage

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-UNAUTHORIZED-ACCESS` if caller is not admin
- `ERR-PROTOCOL-FEE-EXCEEDS-MAXIMUM` if rate exceeds 10%

#### transfer-admin
Transfers administrative control to a new principal. Admin only.

**Parameters:**
- `new-admin` (principal): New administrator address

**Returns:** `(ok true)` on success

**Errors:**
- `ERR-UNAUTHORIZED-ACCESS` if caller is not admin or new admin is burn address

## Read-Only Functions

### get-loan-position
Retrieves loan position details for a specific borrower.

**Parameters:**
- `account-owner` (principal): Account to query

**Returns:** Position data or none

### get-stx-price
Fetches the current market price of STX in USD cents.

**Returns:** Price in USD cents (default: 100)

### calculate-collateral-ratio
Calculates the collateralization percentage for a borrower's position.

**Parameters:**
- `account-owner` (principal): Account to query

**Returns:** Collateral ratio percentage

### calculate-max-borrow-amount
Determines the maximum amount a borrower can borrow based on their collateral.

**Parameters:**
- `account-owner` (principal): Account to query

**Returns:** Maximum borrowable amount

### is-position-liquidatable
Determines if a position has fallen below the liquidation threshold.

**Parameters:**
- `account-owner` (principal): Account to query

**Returns:** Boolean indicating if position is liquidatable

### calculate-health-factor
Calculates position health as a percentage above liquidation threshold.

**Parameters:**
- `account-owner` (principal): Account to query

**Returns:** Health factor percentage

### get-protocol-stats
Returns comprehensive protocol metrics and statistics.

**Returns:** Object containing:
- total-collateral
- total-debt
- active-borrowers
- fee-rate
- admin
- utilization-rate
- stx-price

### get-position-details
Provides a detailed overview of a borrower's position and risk metrics.

**Parameters:**
- `account-owner` (principal): Account to query

**Returns:** Detailed position information

### calculate-utilization
Calculates what percentage of collateral value is currently borrowed.

**Returns:** Utilization rate percentage

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u1 | ERR-UNAUTHORIZED-ACCESS | Caller lacks required permissions |
| u2 | ERR-INSUFFICIENT-COLLATERAL-BALANCE | Not enough collateral to withdraw |
| u3 | ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY | Protocol lacks funds for loan |
| u4 | ERR-INADEQUATE-COLLATERAL-RATIO | Operation would violate collateral requirements |
| u5 | ERR-BORROWER-ACCOUNT-NOT-FOUND | Account doesn't exist |
| u6 | ERR-BORROWER-ACCOUNT-ALREADY-EXISTS | Account already initialized |
| u7 | ERR-INVALID-TRANSACTION-AMOUNT | Invalid amount specified |
| u8 | ERR-LIQUIDATION-CONDITIONS-NOT-MET | Position not eligible for liquidation |
| u9 | ERR-PROTOCOL-FEE-EXCEEDS-MAXIMUM | Fee rate too high |
| u10 | ERR-ZERO-AMOUNT-NOT-ALLOWED | Amount must be greater than zero |

## Usage Example

```clarity
// 1. Open an account
(contract-call? .lending-protocol open-account)

// 2. Add collateral (1000 STX)
(contract-call? .lending-protocol add-collateral u1000000000)

// 3. Borrow against collateral
(contract-call? .lending-protocol borrow u500000000)

// 4. Check position health
(contract-call? .lending-protocol get-position-details tx-sender)

// 5. Repay loan
(contract-call? .lending-protocol repay u500000000)

// 6. Withdraw collateral
(contract-call? .lending-protocol remove-collateral u1000000000)
```

## Security Considerations

- Always maintain collateral ratio above the minimum threshold of 150%
- Monitor position health to avoid liquidation below 130% ratio
- Price oracle updates are restricted to protocol administrator
- Protocol fees are automatically deducted from repayments
- Liquidators can profit from liquidating unhealthy positions