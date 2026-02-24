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
exports.RevenueService = void 0;
const common_1 = require("@nestjs/common");
const prisma_service_1 = require("../../prisma/prisma.service");
let RevenueService = class RevenueService {
    prisma;
    constructor(prisma) {
        this.prisma = prisma;
    }
    async getTotal() {
        const all = await this.prisma.protocolRevenue.findMany();
        const total = all.reduce((acc, r) => acc + BigInt(r.amount), 0n);
        return { total: total.toString(), count: all.length };
    }
    async getByDAO() {
        const all = await this.prisma.protocolRevenue.findMany({
            orderBy: { timestamp: 'desc' },
        });
        const grouped = {};
        for (const r of all) {
            grouped[r.daoAddress] = (grouped[r.daoAddress] ?? 0n) + BigInt(r.amount);
        }
        return Object.entries(grouped).map(([daoAddress, amount]) => ({
            daoAddress,
            total: amount.toString(),
        }));
    }
    async getBySource() {
        const all = await this.prisma.protocolRevenue.findMany();
        const grouped = {};
        for (const r of all) {
            grouped[r.source] = (grouped[r.source] ?? 0n) + BigInt(r.amount);
        }
        return Object.entries(grouped).map(([source, amount]) => ({
            source,
            total: amount.toString(),
        }));
    }
    async getSummary() {
        const [total, byDao, bySource] = await Promise.all([
            this.getTotal(),
            this.getByDAO(),
            this.getBySource(),
        ]);
        return { total, byDao, bySource };
    }
};
exports.RevenueService = RevenueService;
exports.RevenueService = RevenueService = __decorate([
    (0, common_1.Injectable)(),
    __metadata("design:paramtypes", [prisma_service_1.PrismaService])
], RevenueService);
//# sourceMappingURL=revenue.service.js.map