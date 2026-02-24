import { Injectable, OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { InjectQueue } from '@nestjs/bullmq';
import { Queue } from 'bullmq';
import {
    createPublicClient,
    webSocket,
    parseAbiItem,
    type Log,
} from 'viem';
import { PrismaService } from '../prisma/prisma.service';
import { getConfig } from '../config/env';
import { createLogger } from '../common/logger';

const logger = createLogger('ChainListener');

@Injectable()
export class ChainListenerService implements OnModuleInit, OnModuleDestroy {
    private client: ReturnType<typeof createPublicClient>;
    private unwatch: (() => void)[] = [];

    constructor(
        private readonly prisma: PrismaService,
        @InjectQueue('mint') private readonly mintQueue: Queue,
        @InjectQueue('indexRetry') private readonly retryQueue: Queue,
    ) { }

    async onModuleInit(): Promise<void> {
        const cfg = getConfig();
        this.client = createPublicClient({
            transport: webSocket(cfg.WS_RPC_URL),
        });
        await this.resume();
        this.watchEvents();
        logger.info({ module: 'ChainListener' }, 'Indexer started');
    }

    async onModuleDestroy(): Promise<void> {
        this.unwatch.forEach((fn) => fn());
        logger.info({ module: 'ChainListener' }, 'Indexer stopped');
    }

    /** Resume from last indexed block stored in DB */
    private async resume(): Promise<void> {
        const state = await this.prisma.indexerState.upsert({
            where: { chain: 'evm' },
            update: {},
            create: { chain: 'evm', lastIndexedBlock: 0n },
        });
        logger.info({ module: 'ChainListener', lastIndexedBlock: state.lastIndexedBlock.toString() }, 'Resuming from block');
    }

    private async saveBlock(block: bigint): Promise<void> {
        await this.prisma.indexerState.update({
            where: { chain: 'evm' },
            data: { lastIndexedBlock: block },
        });
    }

    private watchEvents(): void {
        const cfg = getConfig();

        // ── DAODeployed ────────────────────────────────────────────────────────
        const unwatchDao = this.client.watchContractEvent({
            address: cfg.BAD_DAO_FACTORY_ADDRESS as `0x${string}`,
            abi: [parseAbiItem('event DAODeployed(address dao, address nft, address creator)')],
            eventName: 'DAODeployed',
            onLogs: async (logs) => {
                for (const log of logs) {
                    await this.handleDAODeployed(log);
                    await this.saveBlock(log.blockNumber ?? 0n);
                }
            },
        });

        // ── MintFeePaid ────────────────────────────────────────────────────────
        const unwatchMint = this.client.watchContractEvent({
            abi: [parseAbiItem('event MintFeePaid(address indexed minter, uint256 protocolFee, uint256 daoRevenue)')],
            eventName: 'MintFeePaid',
            onLogs: async (logs) => {
                for (const log of logs) {
                    await this.handleMintFeePaid(log);
                    await this.saveBlock(log.blockNumber ?? 0n);
                }
            },
        });

        // ── EscrowCreated ──────────────────────────────────────────────────────
        const unwatchEscrowCreated = this.client.watchContractEvent({
            abi: [parseAbiItem('event EscrowCreated(uint256 indexed proposalId, address recipient, uint256 amount)')],
            eventName: 'EscrowCreated',
            onLogs: async (logs) => {
                for (const log of logs) {
                    await this.handleEscrowCreated(log);
                    await this.saveBlock(log.blockNumber ?? 0n);
                }
            },
        });

        // ── EscrowReleased ─────────────────────────────────────────────────────
        const unwatchEscrowReleased = this.client.watchContractEvent({
            abi: [parseAbiItem('event EscrowReleased(uint256 indexed proposalId, address recipient, uint256 fee, uint256 remainder)')],
            eventName: 'EscrowReleased',
            onLogs: async (logs) => {
                for (const log of logs) {
                    await this.handleEscrowReleased(log);
                    await this.saveBlock(log.blockNumber ?? 0n);
                }
            },
        });

        this.unwatch.push(unwatchDao, unwatchMint, unwatchEscrowCreated, unwatchEscrowReleased);
    }

    private async handleDAODeployed(log: Log): Promise<void> {
        const { args, transactionHash } = log as any;
        if (!transactionHash) return;

        try {
            await this.prisma.dAO.upsert({
                where: { txHash: transactionHash },
                update: {},
                create: {
                    daoAddress: args.dao,
                    nftAddress: args.nft,
                    timelockAddress: args.nft, // will be refined when full factory ABI available
                    creator: args.creator,
                    txHash: transactionHash,
                },
            });
            logger.info({ module: 'ChainListener', txHash: transactionHash, daoAddress: args.dao }, 'DAODeployed indexed');
        } catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index DAODeployed');
            await this.retryQueue.add('retry-dao', { log }, { attempts: 5, backoff: { type: 'exponential', delay: 5000 } });
        }
    }

    private async handleMintFeePaid(log: Log): Promise<void> {
        const { args, transactionHash, address } = log as any;
        if (!transactionHash) return;

        try {
            const dao = await this.prisma.dAO.findFirst({ where: { nftAddress: address } });
            if (!dao) return;

            await this.prisma.nFTMint.upsert({
                where: { txHash: transactionHash },
                update: {},
                create: {
                    daoId: dao.id,
                    minter: args.minter,
                    tokenId: '0', // token ID resolved separately via Transfer event
                    amountPaid: (BigInt(args.protocolFee) + BigInt(args.daoRevenue)).toString(),
                    protocolFee: args.protocolFee.toString(),
                    txHash: transactionHash,
                },
            });

            await this.prisma.protocolRevenue.upsert({
                where: { txHash: transactionHash },
                update: {},
                create: {
                    source: 'NFT_MINT',
                    daoAddress: dao.daoAddress,
                    daoId: dao.id,
                    amount: args.protocolFee.toString(),
                    txHash: transactionHash,
                },
            });
            logger.info({ module: 'ChainListener', txHash: transactionHash }, 'MintFeePaid indexed');
        } catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index MintFeePaid');
        }
    }

    private async handleEscrowCreated(log: Log): Promise<void> {
        const { args, transactionHash, address } = log as any;
        if (!transactionHash) return;

        try {
            const dao = await this.prisma.dAO.findFirst({ where: { daoAddress: address } });
            if (!dao) return;

            await this.prisma.escrow.upsert({
                where: { txHash: transactionHash },
                update: {},
                create: {
                    daoId: dao.id,
                    proposalId: args.proposalId.toString(),
                    recipient: args.recipient,
                    amount: args.amount.toString(),
                    txHash: transactionHash,
                },
            });
            logger.info({ module: 'ChainListener', txHash: transactionHash }, 'EscrowCreated indexed');
        } catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index EscrowCreated');
        }
    }

    private async handleEscrowReleased(log: Log): Promise<void> {
        const { args, transactionHash, address } = log as any;
        if (!transactionHash) return;

        try {
            const dao = await this.prisma.dAO.findFirst({ where: { daoAddress: address } });
            if (!dao) return;

            await this.prisma.escrow.updateMany({
                where: { proposalId: args.proposalId.toString(), daoId: dao.id },
                data: { released: true, releasedAt: new Date() },
            });

            await this.prisma.protocolRevenue.upsert({
                where: { txHash: transactionHash },
                update: {},
                create: {
                    source: 'ESCROW_RELEASE',
                    daoAddress: dao.daoAddress,
                    daoId: dao.id,
                    amount: args.fee.toString(),
                    txHash: transactionHash,
                },
            });
            logger.info({ module: 'ChainListener', txHash: transactionHash }, 'EscrowReleased indexed');
        } catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index EscrowReleased');
        }
    }
}
