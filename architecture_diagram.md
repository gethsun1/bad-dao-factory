# BAD DAO Factory Architecture

```mermaid
graph TD
    %% Core Entities
    Factory[BADDAOFactory]
    FeeMgr[ProtocolFeeManager]
    DAO[BADDAO Governor]
    NFT[BADGovernanceNFT]
    Timelock[TimelockController]
    Escrow[EscrowModule]
    
    %% Deployments
    Factory -->|Deploys (new)| DAO
    Factory -->|Deploys (new)| NFT
    Factory -->|Deploys (new)| Timelock
    
    %% Fee Configurations
    DAO -.->|Reads fee settings| FeeMgr
    NFT -.->|Reads fee settings| FeeMgr
    Escrow -.->|Reads fee settings| FeeMgr
    
    %% Governance Mechanics
    DAO -->|Checks Voting Power| NFT
    DAO -->|Sends execution instructions| Timelock
    
    %% Value Flow
    NFT -->|Sends Primary Sale Revenue| DAO
    NFT -->|Sends Primary Sale Fee| FeeMgr
    
    %% Execution Value Flow
    DAO -->|Sends Protocol Fee via Execute| FeeMgr
    Escrow -->|Sends Protocol Fee via Release| FeeMgr
```

### Explanation
- **BADDAOFactory**: Deploys the full suite of logic contracts using the standard `new` keyword (Clones cannot be securely used without `initialize` upgrades for OZ 5.x, preserving initialization safety).
- **ProtocolFeeManager**: A globally deployed singleton that manages the active fee parameters (2% protocol fee, 5% NFT fee).
- **BADDAO Governor**: Core governance instance holding the treasury and managing proposal lifecycles. Deducts 2% protocol fee accurately on ETH transfers during payouts.
- **BADGovernanceNFT**: An ERC721 governance token. Mints distribute ETH payments directly to the DAO treasury while honoring a 5% primary fee.
- **TimelockController**: Standard OZ Timelock acting as an additional execution layer, fully wired and bound to the DAO's proposal mechanics.
- **EscrowModule**: A locking mechanism for delayed recipient payouts (grants) which triggers Protocol Fee distribution on release.
