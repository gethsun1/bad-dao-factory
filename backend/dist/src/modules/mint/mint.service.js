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
exports.MintService = void 0;
const common_1 = require("@nestjs/common");
const bullmq_1 = require("@nestjs/bullmq");
const bullmq_2 = require("bullmq");
const prisma_service_1 = require("../../prisma/prisma.service");
const logger_1 = require("../../common/logger");
const logger = (0, logger_1.createLogger)('MintService');
let MintService = class MintService {
    prisma;
    mintQueue;
    constructor(prisma, mintQueue) {
        this.prisma = prisma;
        this.mintQueue = mintQueue;
    }
    async initiate(dto, ip) {
        const dao = await this.prisma.dAO.findFirst({
            where: { daoAddress: dto.daoAddress.toLowerCase() },
        });
        if (!dao)
            throw new common_1.BadRequestException(`DAO ${dto.daoAddress} not found`);
        const existing = await this.prisma.fiatOrder.findFirst({
            where: { paymentProviderRef: dto.paymentProviderRef },
        });
        if (existing)
            throw new common_1.ConflictException('Payment reference already exists');
        const order = await this.prisma.fiatOrder.create({
            data: {
                daoId: dao.id,
                userEmail: dto.userEmail,
                status: 'PENDING',
                amountFiat: dto.amountFiat,
                amountCrypto: '0',
                currency: dto.currency,
                paymentProviderRef: dto.paymentProviderRef,
            },
        });
        logger.info({ module: 'MintService', orderId: order.id, daoAddress: dto.daoAddress }, 'Fiat order created');
        return { orderId: order.id, status: order.status };
    }
    async confirmAndQueue(paymentRef, amountCrypto) {
        const order = await this.prisma.fiatOrder.findFirst({
            where: { paymentProviderRef: paymentRef },
            include: { dao: true },
        });
        if (!order) {
            logger.warn({ module: 'MintService', paymentRef }, 'No order for payment ref — possible duplicate webhook');
            return;
        }
        if (order.status !== 'PENDING') {
            logger.warn({ module: 'MintService', orderId: order.id, status: order.status }, 'Order already processed — idempotent skip');
            return;
        }
        await this.prisma.fiatOrder.update({
            where: { id: order.id },
            data: { status: 'CONFIRMED', amountCrypto },
        });
        await this.mintQueue.add('execute-mint', { orderId: order.id, daoAddress: order.dao.daoAddress, nftAddress: order.dao.nftAddress, amountCrypto }, {
            attempts: 5,
            backoff: { type: 'exponential', delay: 5000 },
            removeOnComplete: true,
        });
        logger.info({ module: 'MintService', orderId: order.id }, 'Mint job queued');
    }
};
exports.MintService = MintService;
exports.MintService = MintService = __decorate([
    (0, common_1.Injectable)(),
    __param(1, (0, bullmq_1.InjectQueue)('mint')),
    __metadata("design:paramtypes", [prisma_service_1.PrismaService,
        bullmq_2.Queue])
], MintService);
//# sourceMappingURL=mint.service.js.map