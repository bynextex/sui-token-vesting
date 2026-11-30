# sui-token-vesting

[![CI](https://github.com/bynextex/sui-token-vesting/actions/workflows/ci.yml/badge.svg)](https://github.com/bynextex/sui-token-vesting/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green?style=flat-square)](LICENSE)

Move smart contract for linear token vesting on the Sui blockchain. Supports customizable vesting periods, cliff durations, and optional cancellation logic for token distributions.

Sui blockchain üzerinde lineer token vesting akıllı kontratı. Özelleştirilebilir hak ediş süreleri, cliff (bekleme) süresi ve iptal edilebilirlik desteği sunar.

## English Overview

- Compatible with any Sui coin type `Coin<T>`
- Linear continuous token release based on on-chain timestamp
- Optional cliff period where tokens remain fully locked
- Early revocation option: creator can reclaim unvested funds while beneficiary receives vested portion
- On-chain events emitted for indexing: `VestingCreated`, `TokensClaimed`, `VestingCancelled`

## Türkçe Özet

- Herhangi bir Sui coin türüyle (`Coin<T>`) uyumlu çalışır
- Blokzincir zaman damgasına dayalı milisaniye hassasiyetinde sürekli çözümleme
- Belirlenen tarihe kadar kilit açılmasını önleyen opsiyonel cliff süresi
- Erken iptal desteği: oluşturucu hak edilmemiş kısmı geri alabilir, hak edilen miktar faydalanıcıya aktarılır
- İndeksleyiciler ve dApp arayüzleri için zincir içi eventler: `VestingCreated`, `TokensClaimed`, `VestingCancelled`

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
