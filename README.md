# BAD DAO Factory

A permissionless, on-chain factory for deploying fully wired Governance DAO instances — each with its own ERC-721 voting token, Governor, and Timelock — all connected to a globally shared protocol fee manager. Includes a secure off-chain backend for event indexing, fiat-to-mint flows, and protocol revenue tracking.

> **Stack (Contracts):** Foundry · OpenZeppelin · Solidity `^0.8.23`
> **Stack (Backend):** NestJS · PostgreSQL (Prisma) · Redis · BullMQ · Viem · Zod · Pino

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
    Backend[NestJS Backend]
    DB[(PostgreSQL)]
    Queue[(Redis / BullMQ)]
    Relayer[Relayer Service]

    Factory -->|Deploys| DAO
    Factory -->|Deploys| NFT
    Factory -->|Deploys| Timelock

    DAO -.->|Reads fees| FeeMgr
    NFT -.->|Reads fees| FeeMgr
    Escrow -.->|Reads fees| FeeMgr

    DAO -->|Checks Voting Power| NFT
    NFT -->|5% Primary Fee| FeeMgr
    DAO -->|2% Payout Fee| FeeMgr
    Escrow -->|2% Release Fee| FeeMgr

    Backend -->|WS Subscribes| DAO
    Backend -->|WS Subscribes| NFT
    Backend -->|WS Subscribes| Escrow
    Backend -->|Persists events| DB
    Backend -->|Queues jobs| Queue
    Queue -->|Triggers| Relayer
    Relayer -->|On-chain mint| NFT
```

---

## Smart Contracts

### `contracts/fees/ProtocolFeeManager.sol`
Global singleton managing protocol fee parameters.

| Parameter          | Default  | Max   |
|--------------------|----------|-------|
| `protocolFeeBps`   | 200 (2%) | 1000  |
| `nftPrimaryFeeBps` | 500 (5%) | 1000  |

- Owner-controlled setters with strict 10% cap (`1000 BPS`)
- Emits `ProtocolFeeUpdated`, `NFTFeeUpdated`, `TreasuryUpdated`

---

### `contracts/governance/BADGovernanceNFT.sol`
ERC-721 voting token for a DAO instance.

- Payable `mint()` → **5% fee** to `protocolTreasury`, **95%** to DAO treasury
- No fee on secondary transfers
- Protected by `ReentrancyGuard`

---

### `contracts/governance/BADDAO.sol`
Governor with a fee hook on every ETH payout.

- Extends `Governor`, `GovernorSettings`, `GovernorCountingSimple`, `GovernorVotes`, `GovernorVotesQuorumFraction`
- `_executeOperations` intercepts each `values[i] > 0`:
  1. Transfers **2% fee → treasury** (physical transfer in same context)
  2. Transfers **98% net → target**
- Emits `FeeDeducted` per operation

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
- `releaseEscrow(proposalId)` — **98%** to recipient, **2%** fee to treasury
- CEI pattern: `released = true` before any transfer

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

- Deploys `BADGovernanceNFT`, `TimelockController`, `BADDAO`
- Restricts Timelock `PROPOSER`/`EXECUTOR` roles to Governor only — blocks bypass
- Emits `DAODeployed`

---

## Backend (Phase 3)

The backend is a NestJS monolith inside `backend/` responsible for indexing on-chain events, serving DAO metadata APIs, orchestrating the fiat-to-mint flow, and tracking protocol revenue.

### Project Structure

```
backend/
├── src/
│   ├── config/env.ts              # Zod env validation (fail-fast)
│   ├── common/
│   │   ├── logger.ts              # Pino structured logger
│   │   └── exception.filter.ts    # Global error filter
│   ├── prisma/prisma.service.ts   # Prisma ORM client
│   ├── indexer/
│   │   └── chainListener.service.ts  # Viem WS event indexer
│   ├── services/
│   │   └── relayer.service.ts     # Secure tx relay (AES key, Redis mutex)
│   ├── jobs/
│   │   └── mint.processor.ts      # BullMQ: mint & indexRetry processors
│   ├── webhooks/
│   │   └── payment.webhook.ts     # HMAC-verified payment webhook
│   ├── modules/
│   │   ├── dao/                   # GET /api/daos, /api/daos/:addr
│   │   ├── mint/                  # POST /api/mint (fiat initiation)
│   │   └── revenue/               # GET /api/protocol/revenue
│   ├── health.controller.ts       # GET /api/health
│   └── app.module.ts              # Root module wiring
├── prisma/schema.prisma           # DB schema (7 models)
├── Dockerfile                     # Multi-stage production image
└── docker-compose.yml             # Postgres 16 + Redis 7 + app
```

### Database Schema

| Model             | Purpose                                     |
|-------------------|---------------------------------------------|
| `DAO`             | Deployed DAO instances                      |
| `Proposal`        | On-chain proposals (indexed from events)    |
| `NFTMint`         | Primary sale mint records                   |
| `Escrow`          | Escrow allocations & release state          |
| `ProtocolRevenue` | Fee revenue by source and DAO               |
| `FiatOrder`       | Fiat-to-mint order lifecycle                |
| `IndexerState`    | Last indexed block per chain (for resync)   |

### REST API

| Method | Endpoint                         | Description                     |
|--------|----------------------------------|---------------------------------|
| GET    | `/api/health`                    | Liveness check                  |
| GET    | `/api/daos`                      | List all DAOs                   |
| GET    | `/api/daos/:address`             | DAO metadata                    |
| GET    | `/api/daos/:address/proposals`   | DAO proposals                   |
| GET    | `/api/daos/:address/mints`       | NFT mint history                |
| GET    | `/api/daos/:address/escrows`     | Escrow positions                |
| GET    | `/api/protocol/revenue`          | Revenue totals, by DAO, by type |
| POST   | `/api/mint`                      | Initiate fiat-to-NFT mint order |
| POST   | `/api/webhook/payment`           | Payment provider callback       |

### Fiat → NFT Mint Flow

```
1. User pays via provider
2. POST /api/mint → creates PENDING FiatOrder (idempotent on paymentProviderRef)
3. Provider hits POST /api/webhook/payment (HMAC-SHA256 verified)
4. Backend confirms order → queues BullMQ mint job
5. MintProcessor → RelayerService → on-chain mint()
6. FiatOrder status → MINTED + txHash recorded
```

### Security

| Concern              | Implementation                                                    |
|----------------------|-------------------------------------------------------------------|
| Private key          | AES-256 encrypted at rest; decrypted at relay time only           |
| Nonce collisions     | Redis mutex (`relayer:nonce:lock:*`) with 30s TTL                 |
| Webhook integrity    | HMAC-SHA256 `timingSafeEqual` on raw body                         |
| Rate limiting        | `ThrottlerGuard` — 60 req/min global IP-based                     |
| Error exposure       | Stack traces hidden in production; standard `{code, message}` JSON|
| Key logging          | Never logged — Pino strips sensitive fields at log creation       |

---

## Getting Started

### Prerequisites

- [Foundry](https://book.getfoundry.sh/getting-started/installation)
- Node.js 20 LTS
- Docker + Docker Compose

### Smart Contracts

```bash
git clone git@github.com:gethsun1/bad-dao-factory.git
cd bad-dao-factory
forge install
forge build
forge test -vvv
forge coverage
forge snapshot
```

### Backend (Docker)

```bash
cd backend
cp .env.example .env        # Fill in RPC URLs, secrets, etc.
docker-compose up           # Starts Postgres, Redis, and the app
```

#### Backend (Local Dev)

```bash
cd backend
cp .env.example .env
npm install
DATABASE_URL="postgresql://..." npx prisma generate
npx prisma migrate dev
npm run start:dev
```

---

## Contract Test Coverage

| Contract                 | Lines    | Statements | Functions |
|--------------------------|----------|------------|-----------|
| `EscrowModule.sol`       | 100.00%  | 94.44%     | 100.00%   |
| `BADDAOFactory.sol`      | 100.00%  | 100.00%    | 100.00%   |
| `ProtocolFeeManager.sol` | 100.00%  | 94.74%     | 100.00%   |
| `BADDAO.sol`             | 92.86%   | 97.06%     | 71.43%    |
| `BADGovernanceNFT.sol`   | 91.67%   | 90.00%     | 80.00%    |

**49 Foundry tests pass** across 8 test suites including adversarial multi-target, reentrancy, fee integrity, and Timelock bypass tests.

---

## Engineering Standards

| Requirement                   | Status |
|-------------------------------|--------|
| Solidity `^0.8.23`            | ✅     |
| Custom errors                 | ✅     |
| Events on all state changes   | ✅     |
| `ReentrancyGuard` on payouts  | ✅     |
| Checks-Effects-Interactions   | ✅     |
| No hardcoded fee percentages  | ✅     |
| Fee at actual ETH movement    | ✅     |
| Timelock bypass blocked       | ✅     |
| Multi-target proposal safe    | ✅     |
| AES-encrypted relayer key     | ✅     |
| Redis nonce mutex             | ✅     |
| HMAC webhook verification     | ✅     |
| Idempotent fiat mint flow     | ✅     |
| Pino structured logging       | ✅     |
| Docker + health check         | ✅     |

---

## License

MIT
