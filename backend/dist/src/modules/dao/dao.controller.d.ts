import { DaoService } from './dao.service';
export declare class DaoController {
    private readonly daoService;
    constructor(daoService: DaoService);
    findAll(): import("@prisma/client").Prisma.PrismaPromise<{
        id: string;
        daoAddress: string;
        nftAddress: string;
        timelockAddress: string;
        creator: string;
        createdAt: Date;
        txHash: string;
    }[]>;
    findOne(address: string): Promise<{
        id: string;
        daoAddress: string;
        nftAddress: string;
        timelockAddress: string;
        creator: string;
        createdAt: Date;
        txHash: string;
    }>;
    getProposals(address: string): Promise<{
        id: string;
        createdAt: Date;
        txHash: string;
        daoId: string;
        proposalId: string;
        status: import("@prisma/client").$Enums.ProposalStatus;
        description: string;
        targets: import("@prisma/client/runtime/client").JsonValue;
        values: import("@prisma/client/runtime/client").JsonValue;
        calldatas: import("@prisma/client/runtime/client").JsonValue;
        executedAt: Date | null;
    }[]>;
    getMints(address: string): Promise<{
        timestamp: Date;
        id: string;
        txHash: string;
        daoId: string;
        minter: string;
        tokenId: string;
        amountPaid: string;
        protocolFee: string;
    }[]>;
    getEscrows(address: string): Promise<{
        id: string;
        createdAt: Date;
        txHash: string;
        daoId: string;
        proposalId: string;
        recipient: string;
        amount: string;
        released: boolean;
        releasedAt: Date | null;
    }[]>;
}
