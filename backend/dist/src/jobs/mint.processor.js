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
Object.defineProperty(exports, "__esModule", { value: true });
exports.IndexRetryProcessor = exports.MintProcessor = void 0;
const bullmq_1 = require("@nestjs/bullmq");
const relayer_service_1 = require("../services/relayer.service");
const prisma_service_1 = require("../prisma/prisma.service");
const viem_1 = require("viem");
const logger_1 = require("../common/logger");
const logger = (0, logger_1.createLogger)('MintProcessor');
const MINT_ABI = [
    {
        name: 'mint',
        type: 'function',
        stateMutability: 'payable',
        inputs: [],
        outputs: [],
    },
];
let MintProcessor = class MintProcessor extends bullmq_1.WorkerHost {
    relayer;
    prisma;
    constructor(relayer, prisma) {
        super();
        this.relayer = relayer;
        this.prisma = prisma;
    }
    async process(job) {
        const { orderId, nftAddress, amountCrypto } = job.data;
        logger.info({ module: 'MintProcessor', orderId, jobId: job.id }, 'Processing mint job');
        try {
            const data = (0, viem_1.encodeFunctionData)({ abi: MINT_ABI, functionName: 'mint' });
            const txHash = await this.relayer.relay({
                to: nftAddress,
                data,
                value: BigInt(amountCrypto),
            });
            await this.prisma.fiatOrder.update({
                where: { id: orderId },
                data: { status: 'MINTED', txHash },
            });
            logger.info({ module: 'MintProcessor', orderId, txHash }, 'Mint successful');
        }
        catch (err) {
            logger.error({ module: 'MintProcessor', orderId, err }, 'Mint job failed');
            await this.prisma.fiatOrder.update({
                where: { id: orderId },
                data: { status: 'FAILED' },
            });
            throw err;
        }
    }
};
exports.MintProcessor = MintProcessor;
exports.MintProcessor = MintProcessor = __decorate([
    (0, bullmq_1.Processor)('mint'),
    __metadata("design:paramtypes", [relayer_service_1.RelayerService,
        prisma_service_1.PrismaService])
], MintProcessor);
let IndexRetryProcessor = class IndexRetryProcessor extends bullmq_1.WorkerHost {
    async process(job) {
        logger.warn({ module: 'IndexRetry', jobId: job.id, data: job.data }, 'Retrying failed index job');
    }
};
exports.IndexRetryProcessor = IndexRetryProcessor;
exports.IndexRetryProcessor = IndexRetryProcessor = __decorate([
    (0, bullmq_1.Processor)('indexRetry')
], IndexRetryProcessor);
//# sourceMappingURL=mint.processor.js.map