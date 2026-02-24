import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../prisma/prisma.service';

@Injectable()
export class RevenueService {
    constructor(private readonly prisma: PrismaService) { }

    async getTotal() {
        const all = await this.prisma.protocolRevenue.findMany();
        const total = all.reduce((acc, r) => acc + BigInt(r.amount), 0n);
        return { total: total.toString(), count: all.length };
    }

    async getByDAO() {
        const all = await this.prisma.protocolRevenue.findMany({
            orderBy: { timestamp: 'desc' },
        });
        const grouped: Record<string, bigint> = {};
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
        const grouped: Record<string, bigint> = {};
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
}
