# sui-token-vesting

[![CI](https://github.com/bynextex/sui-token-vesting/actions/workflows/ci.yml/badge.svg)](https://github.com/bynextex/sui-token-vesting/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat-square)](LICENSE)

Move smart contract for linear token vesting on the Sui blockchain.

Supports customizable vesting periods, cliff durations, and optional cancellation logic for token distributions.

## Overview

- Compatible with any Sui coin type `Coin<T>`
- Linear continuous token release based on on-chain timestamp
- Optional cliff period where tokens remain fully locked
- Early revocation option: creator can reclaim unvested funds while beneficiary receives vested portion
- On-chain events emitted for indexing: `VestingCreated`, `TokensClaimed`, `VestingCancelled`

## Contract Interface

### Entrypoints

- `create_vesting<T>(coins, beneficiary, start_time_ms, cliff_time_ms, end_time_ms, cancelable, ctx)`
- `claim<T>(schedule, clock, ctx)`
- `cancel<T>(schedule, clock, ctx)`

### Getters

- `calculate_releasable<T>(schedule, current_time_ms)`
- `calculate_vested_amount<T>(schedule, current_time_ms)`
- `remaining_balance<T>(schedule)`
- `total_amount<T>(schedule)`

## Build and Test

```bash
sui move build
sui move test
```

## Structure

```text
sui-token-vesting/
├── sources/
│   └── vesting.move
├── tests/
│   └── vesting_tests.move
├── Move.toml
├── LICENSE
└── README.md
```

## License

MIT License. See [LICENSE](LICENSE) for details.

Author: [bynextex](https://github.com/bynextex) - [X: @kuntekul](https://x.com/kuntekul)
