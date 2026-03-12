
## Overview

This smart contract allows multiple participants to form cooperative lending pools where members collectively secure loans through shared collateral. The system automatically manages risk distribution, collateral contributions, and default prevention mechanisms through peer accountability.

## Core Features

### Pool Formation & Membership
- Create cooperative lending pools with configurable parameters
- Members join by contributing collateral proportional to their borrowing capacity
- Dynamic membership management with entry and exit mechanisms
- Minimum collateral requirements enforced per member

### Loan Management
- Members request loans backed by the collective pool
- Loan approval requires minimum collateralization ratio
- Automated tracking of individual loan balances and repayment schedules
- Interest accrual on outstanding loans

### Risk Sharing & Default Prevention
- Collateral contributions from all members back individual loans
- When a member faces default, the pool's collective collateral covers the shortfall
- Members share proportional responsibility for defaults
- Penalties and incentive structures to discourage defaults

### Collateral Management
- Members deposit STX as collateral
- Automatic calculation of available borrowing capacity
- Collateral release upon loan repayment
- Redistribution mechanisms when defaults occur

### Repayment System
- Flexible repayment allowing partial or full payments
- Grace periods before default declaration
- Early repayment without penalties
- Automatic interest calculation

## Contract Functions

### Administrative
- `create-pool`: Initialize a new lending pool
- `update-pool-parameters`: Modify pool settings (owner only)

### Member Operations
- `join-pool`: Become a pool member with collateral deposit
- `leave-pool`: Exit pool and withdraw collateral (if eligible)
- `add-collateral`: Increase collateral contribution
- `withdraw-collateral`: Reduce collateral (within limits)

### Loan Operations
- `request-loan`: Apply for a loan from the pool
- `repay-loan`: Make loan repayments
- `declare-default`: Mark a loan as defaulted (after grace period)
- `cover-default`: Execute shared default coverage

### View Functions
- `get-pool-info`: Retrieve pool configuration and status
- `get-member-info`: Check member collateral and loan details
- `get-loan-details`: View specific loan information
- `calculate-max-borrowable`: Determine available borrowing capacity

## Technical Specifications

- **Collateral Ratio**: 150% minimum (configurable per pool)
- **Interest Rate**: Variable per pool (expressed in basis points)
- **Grace Period**: Configurable default protection window
- **Risk Distribution**: Proportional to collateral contribution

## Security Features

- Pool ownership validation
- Member eligibility checks
- Collateral sufficiency verification
- Prevent double-borrowing
- Default coverage enforcement

## Use Cases

1. **Microfinance Groups**: Community members pool resources for mutual benefit
2. **Business Cooperatives**: Small business owners share lending access
3. **Credit Building**: Members establish creditworthiness through peer support
4. **Emergency Funds**: Quick access to capital with group backing

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Basic understanding of Clarity smart contracts

### Installation
```bash
clarinet check
clarinet test
```

### Deployment
Deploy to Stacks blockchain testnet or mainnet using Clarinet deployment plans.

## License

MIT
