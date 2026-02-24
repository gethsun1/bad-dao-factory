"use strict";
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
var __metadata = (this && this.__metadata) || function (k, v) {
    if (typeof Reflect === "object" && typeof Reflect.metadata === "function") return Reflect.metadata(k, v);
};
var __param = (this && this.__param) || function (paramIndex, decorator) {
    return function (target, key) { decorator(target, key, paramIndex); }
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.ChainListenerService = void 0;
const common_1 = require("@nestjs/common");
const bullmq_1 = require("@nestjs/bullmq");
const bullmq_2 = require("bullmq");
const viem_1 = require("viem");
const prisma_service_1 = require("../prisma/prisma.service");
const env_1 = require("../config/env");
const logger_1 = require("../common/logger");
const logger = (0, logger_1.createLogger)('ChainListener');
let ChainListenerService = class ChainListenerService {
    prisma;
    mintQueue;
    retryQueue;
    client;
    unwatch = [];
    constructor(prisma, mintQueue, retryQueue) {
        this.prisma = prisma;
        this.mintQueue = mintQueue;
        this.retryQueue = retryQueue;
    }
    async onModuleInit() {
        const cfg = (0, env_1.getConfig)();
        this.client = (0, viem_1.createPublicClient)({
            transport: (0, viem_1.webSocket)(cfg.WS_RPC_URL),
        });
        await this.resume();
        this.watchEvents();
        logger.info({ module: 'ChainListener' }, 'Indexer started');
    }
    async onModuleDestroy() {
        this.unwatch.forEach((fn) => fn());
        logger.info({ module: 'ChainListener' }, 'Indexer stopped');
    }
    async resume() {
        const state = await this.prisma.indexerState.upsert({
            where: { chain: 'evm' },
            update: {},
            create: { chain: 'evm', lastIndexedBlock: 0n },
        });
        logger.info({ module: 'ChainListener', lastIndexedBlock: state.lastIndexedBlock.toString() }, 'Resuming from block');
    }
    async saveBlock(block) {
        await this.prisma.indexerState.update({
            where: { chain: 'evm' },
            data: { lastIndexedBlock: block },
        });
    }
    watchEvents() {
        const cfg = (0, env_1.getConfig)();
        const unwatchDao = this.client.watchContractEvent({
            address: cfg.BAD_DAO_FACTORY_ADDRESS,
            abi: [(0, viem_1.parseAbiItem)('event DAODeployed(address dao, address nft, address creator)')],
            eventName: 'DAODeployed',
            onLogs: async (logs) => {
                for (const log of logs) {
                    await this.handleDAODeployed(log);
                    await this.saveBlock(log.blockNumber ?? 0n);
                }
            },
        });
        const unwatchMint = this.client.watchContractEvent({
            abi: [(0, viem_1.parseAbiItem)('event MintFeePaid(address indexed minter, uint256 protocolFee, uint256 daoRevenue)')],
            eventName: 'MintFeePaid',
            onLogs: async (logs) => {
                for (const log of logs) {
                    await this.handleMintFeePaid(log);
                    await this.saveBlock(log.blockNumber ?? 0n);
                }
            },
        });
        const unwatchEscrowCreated = this.client.watchContractEvent({
            abi: [(0, viem_1.parseAbiItem)('event EscrowCreated(uint256 indexed proposalId, address recipient, uint256 amount)')],
            eventName: 'EscrowCreated',
            onLogs: async (logs) => {
                for (const log of logs) {
                    await this.handleEscrowCreated(log);
                    await this.saveBlock(log.blockNumber ?? 0n);
                }
            },
        });
        const unwatchEscrowReleased = this.client.watchContractEvent({
            abi: [(0, viem_1.parseAbiItem)('event EscrowReleased(uint256 indexed proposalId, address recipient, uint256 fee, uint256 remainder)')],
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
    async handleDAODeployed(log) {
        const { args, transactionHash } = log;
        if (!transactionHash)
            return;
        try {
            await this.prisma.dAO.upsert({
                where: { txHash: transactionHash },
                update: {},
                create: {
                    daoAddress: args.dao,
                    nftAddress: args.nft,
                    timelockAddress: args.nft,
                    creator: args.creator,
                    txHash: transactionHash,
                },
            });
            logger.info({ module: 'ChainListener', txHash: transactionHash, daoAddress: args.dao }, 'DAODeployed indexed');
        }
        catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index DAODeployed');
            await this.retryQueue.add('retry-dao', { log }, { attempts: 5, backoff: { type: 'exponential', delay: 5000 } });
        }
    }
    async handleMintFeePaid(log) {
        const { args, transactionHash, address } = log;
        if (!transactionHash)
            return;
        try {
            const dao = await this.prisma.dAO.findFirst({ where: { nftAddress: address } });
            if (!dao)
                return;
            await this.prisma.nFTMint.upsert({
                where: { txHash: transactionHash },
                update: {},
                create: {
                    daoId: dao.id,
                    minter: args.minter,
                    tokenId: '0',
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
        }
        catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index MintFeePaid');
        }
    }
    async handleEscrowCreated(log) {
        const { args, transactionHash, address } = log;
        if (!transactionHash)
            return;
        try {
            const dao = await this.prisma.dAO.findFirst({ where: { daoAddress: address } });
            if (!dao)
                return;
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
        }
        catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index EscrowCreated');
        }
    }
    async handleEscrowReleased(log) {
        const { args, transactionHash, address } = log;
        if (!transactionHash)
            return;
        try {
            const dao = await this.prisma.dAO.findFirst({ where: { daoAddress: address } });
            if (!dao)
                return;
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
        }
        catch (err) {
            logger.error({ module: 'ChainListener', err }, 'Failed to index EscrowReleased');
        }
    }
};
exports.ChainListenerService = ChainListenerService;
exports.ChainListenerService = ChainListenerService = __decorate([
    (0, common_1.Injectable)(),
    __param(1, (0, bullmq_1.InjectQueue)('mint')),
    __param(2, (0, bullmq_1.InjectQueue)('indexRetry')),
    __metadata("design:paramtypes", [prisma_service_1.PrismaService,
        bullmq_2.Queue,
        bullmq_2.Queue])
], ChainListenerService);
//# sourceMappingURL=chainListener.service.js.map