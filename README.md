# Insurance Limit Order

An on-chain limit order solution for the Stacks blockchain, focusing on security, composability, and transparent accounting. Enables users to create, manage, and execute limit orders with comprehensive state tracking and access control.

## Overview

Insurance Limit Order provides a decentralized limit order system that brings traditional order book functionality to the blockchain. The platform ensures secure order management, transparent execution, and comprehensive accounting through smart contract automation.

## Features

- **Decentralized Order Management**: Create and manage limit orders on-chain
- **Secure Execution**: Cryptographic validation and access control
- **Transparent Accounting**: All transactions recorded immutably
- **Order Book Functionality**: Traditional limit order features on blockchain
- **Composability**: Designed for integration with other DeFi protocols
- **State Management**: Complete order lifecycle tracking
- **Access Control**: Owner-based permissions for order operations
- **Order Cancellation**: Cancel unfilled or partially filled orders
- **Price Discovery**: Market-driven order matching

## Architecture

The system consists of a primary smart contract:

### Limit Order Manager

The core contract responsible for:
- Creating and managing limit orders
- Executing order matching and fills
- Tracking order state and history
- Managing user balances and escrows
- Enforcing order conditions and validations
- Processing order cancellations
- Maintaining order book integrity

## Smart Contract

### limit-order-manager.clar

Core functionality includes:
- Limit order creation with price and quantity
- Order matching and execution logic
- Order state management (Open, Filled, Cancelled, Expired)
- User balance tracking and escrow management
- Order validation and authorization
- Partial fill support
- Fee collection and distribution

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Stacks wallet for testnet/mainnet deployment
- Basic understanding of Clarity smart contracts

### Installation

```bash
# Clone the repository
git clone <repository-url>

# Navigate to project directory
cd insurance-limit-order

# Check contract syntax
clarinet check

# Run tests
clarinet test
```

### Development

```bash
# Create a new contract
clarinet contract new <contract-name>

# Check all contracts
clarinet check

# Run the console
clarinet console
```

## Contract Deployment

### Testnet

```bash
clarinet deploy --testnet
```

### Mainnet

```bash
clarinet deploy --mainnet
```

## Usage Example

```clarity
;; Create a limit order
(contract-call? .limit-order-manager create-order u1000000 u100 true)

;; Fill an order
(contract-call? .limit-order-manager fill-order u1 u50)

;; Cancel an order
(contract-call? .limit-order-manager cancel-order u1)

;; Get order details
(contract-call? .limit-order-manager get-order-info u1)
```

## Security Considerations

- All orders require owner authorization for cancellation
- Funds are held in escrow until order completion
- Order validation prevents invalid state transitions
- Access control enforced on all critical operations
- Transparent on-chain accounting for all transactions

## Testing

Run the test suite:

```bash
clarinet test
```

## Order Lifecycle

1. **Creation**: User creates order with specified price and quantity
2. **Pending**: Order enters the order book awaiting execution
3. **Matching**: Orders matched based on price priority
4. **Execution**: Matched orders execute with asset transfers
5. **Completion**: Fully filled orders marked as complete
6. **Cancellation**: Unfilled orders can be cancelled by owner

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

MIT License

## Contact

For questions or support, please open an issue in the repository.

## Acknowledgments

Built on the Stacks blockchain, bringing traditional finance order book mechanics to decentralized systems with enhanced security and transparency.
