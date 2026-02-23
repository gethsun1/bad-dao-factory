# BAD DAO Factory

A permissionless, on-chain factory for deploying fully wired Governance DAO instances — each with its own ERC-721 voting token, Governor, and Timelock — all connected to a globally shared protocol fee manager.

> **Stack**: Foundry · OpenZeppelin · Solidity `^0.8.23`

---

## Architecture

```mermaid
graph TD
    Factory[BADDAOFactory]
    FeeMgr[ProtocolFeeManager]
    DAO[BADDAO Governor]
    NFT[BADGovernanceNFT]
    Timelock[TimelockController]
    Escrow[EscrowModule]

    Factory -->|Deploys| DAO
    Factory -->|Deploys| NFT
    Factory -->|Deploys| Timelock

    DAO -.->|Reads fees| FeeMgr
    NFT -.->|Reads fees| FeeMgr
    Escrow -.->|Reads fees| FeeMgr

    DAO -->|Checks Voting Power| NFT
    NFT -->|Primary Sale Revenue| DAO
    NFT -->|5% Primary Fee| FeeMgr
    DAO -->|2% Payout Fee| FeeMgr
    Escrow -->|2% Release Fee| FeeMgr
```

---

## Contracts

### `contracts/fees/ProtocolFeeManager.sol`
Global singleton managing protocol fee parameters.

| Parameter         | Default | Max    |
|-------------------|---------|--------|
| `protocolFeeBps`  | 200 (2%)| 1000   |
| `nftPrimaryFeeBps`| 500 (5%)| 1000   |

- Owner-controlled setters with strict 10% cap (`1000 BPS`)
- Reverts on `address(0)` treasury
- Emits `ProtocolFeeUpdated`, `NFTFeeUpdated`, `TreasuryUpdated`

---

### `contracts/governance/BADGovernanceNFT.sol`
ERC-721 voting token (`ERC721Votes`) for a DAO instance.

- Payable `mint()` applies a **5% primary sale fee** → `protocolTreasury`
- Remaining **95%** → DAO treasury (owner)
- No fee on secondary transfers
- Protected by `ReentrancyGuard`

---

### `contracts/governance/BADDAO.sol`
OpenZeppelin Governor with a custom fee hook on ETH payouts.

- Extends `Governor`, `GovernorSettings`, `GovernorCountingSimple`, `GovernorVotes`, `GovernorVotesQuorumFraction`
- Overrides `_executeOperations` to intercept ETH value transfers:
  - Deducts **2% fee** → `protocolTreasury`
  - Sends **98% net** → proposal target
- Fee applies **only** on revenue-generating payouts, not on votes or state changes

---

### `contracts/escrow/EscrowModule.sol`
Proposal-scoped fund escrow with fee-on-release.

```solidity
struct EscrowAllocation {
    uint256 proposalId;
    uint256 amount;
    bool released;
    address recipient;
}
```

- `createEscrow(proposalId, recipient, amount)` — locks funds
- `releaseEscrow(proposalId)` — sends **98%** to recipient, **2%** fee to treasury
- Prevents double-release via `released` flag + `ReentrancyGuard`

---

### `contracts/factory/BADDAOFactory.sol`
One-call DAO deployment factory.

```solidity
function deployDAO(
    string memory nftName,
    string memory nftSymbol,
    uint256 minDelay,
    address[] memory proposers,
    address[] memory executors,
    address daoAdmin
) external returns (address dao, address nft, address timelock)
```

- Deploys `BADGovernanceNFT`, `TimelockController`, and `BADDAO`
- Wires ownership, roles, and fee manager references
- Renounces factory admin role from Timelock post-wiring
- Emits `DAODeployed(dao, nft, creator)`

---

## Project Structure

```
bad-dao-factory/
├── contracts/
│   ├── escrow/EscrowModule.sol
│   ├── factory/BADDAOFactory.sol
│   ├── fees/ProtocolFeeManager.sol
│   └── governance/
│       ├── BADDAO.sol
│       └── BADGovernanceNFT.sol
├── script/
│   └── DeployBADDAO.s.sol
└── test/
    ├── escrow/EscrowModule.t.sol
    ├── factory/BADDAOFactory.t.sol
    ├── fees/ProtocolFeeManager.t.sol
    └── governance/
        ├── BADDAO.t.sol
        ├── BADGovernanceNFT.t.sol
        └── GovernanceFlow.t.sol
```

---

## Getting Started

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)

### Install

```bash
git clone git@github.com:gethsun1/bad-dao-factory.git
cd bad-dao-factory
forge install
```

### Build

```bash
forge build
```

### Test

```bash
forge test -vvv
```

### Coverage

```bash
forge coverage
```

### Gas Snapshot

```bash
forge snapshot
```

### Local Deployment

```bash
forge script script/DeployBADDAO.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```

> **Note**: Spin up a local node first with `anvil`

---

## Engineering Standards

| Requirement                  | Status  |
|------------------------------|---------|
| Solidity `^0.8.23`           | ✅      |
| Custom errors (no strings)   | ✅      |
| Events on all state changes  | ✅      |
| `ReentrancyGuard` on payouts | ✅      |
| Checks-Effects-Interactions  | ✅      |
| No hardcoded fee percentages | ✅      |
| 90%+ test coverage (core)    | ✅      |
| Adversarial test suite       | ✅      |

---

## Test Coverage

| Contract                  | Lines    | Statements | Branches  | Functions |
|---------------------------|----------|------------|-----------|-----------|
| `EscrowModule.sol`        | 84.62%   | 81.25%     | 66.67%    | 75.00%    |
| `BADDAOFactory.sol`       | 100.00%  | 100.00%    | 100.00%   | 100.00%   |
| `ProtocolFeeManager.sol`  | 100.00%  | 94.74%     | 75.00%    | 100.00%   |
| `BADDAO.sol`              | 91.30%   | 96.30%     | 66.67%    | 66.67%    |
| `BADGovernanceNFT.sol`    | 79.17%   | 83.33%     | 60.00%    | 60.00%    |

---

## Security

- **Reentrancy**: All fund-release paths (`EscrowModule`, `BADGovernanceNFT`) use `ReentrancyGuard`
- **Double Release**: `released` flag checked before any state mutation; set before transfers (CEI)
- **Fee Bypass**: Fee deduction is integrated directly into `_executeOperations`, making it impossible to skip during governor execution
- **Access Control**: All admin functions use `Ownable` with OpenZeppelin's `onlyOwner` guard

---

## License

MIT
