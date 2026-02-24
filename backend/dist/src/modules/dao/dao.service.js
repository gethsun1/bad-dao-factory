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
exports.DaoService = void 0;
const common_1 = require("@nestjs/common");
const prisma_service_1 = require("../../prisma/prisma.service");
const logger_1 = require("../../common/logger");
const logger = (0, logger_1.createLogger)('DaoService');
let DaoService = class DaoService {
    prisma;
    constructor(prisma) {
        this.prisma = prisma;
    }
    findAll() {
        logger.debug({ module: 'DaoService' }, 'Fetching all DAOs');
        return this.prisma.dAO.findMany({ orderBy: { createdAt: 'desc' } });
    }
    async findByAddress(address) {
        const dao = await this.prisma.dAO.findUnique({
            where: { daoAddress: address.toLowerCase() },
        });
        if (!dao)
            throw new common_1.NotFoundException(`DAO ${address} not found`);
        return dao;
    }
    async getProposals(address) {
        const dao = await this.findByAddress(address);
        return this.prisma.proposal.findMany({
            where: { daoId: dao.id },
            orderBy: { createdAt: 'desc' },
        });
    }
    async getMints(address) {
        const dao = await this.findByAddress(address);
        return this.prisma.nFTMint.findMany({
            where: { daoId: dao.id },
            orderBy: { timestamp: 'desc' },
        });
    }
    async getEscrows(address) {
        const dao = await this.findByAddress(address);
        return this.prisma.escrow.findMany({
            where: { daoId: dao.id },
            orderBy: { createdAt: 'desc' },
        });
    }
};
exports.DaoService = DaoService;
exports.DaoService = DaoService = __decorate([
    (0, common_1.Injectable)(),
    __metadata("design:paramtypes", [prisma_service_1.PrismaService])
], DaoService);
//# sourceMappingURL=dao.service.js.map