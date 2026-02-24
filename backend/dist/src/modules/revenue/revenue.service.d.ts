import { PrismaService } from '../../prisma/prisma.service';
export declare class RevenueService {
    private readonly prisma;
    constructor(prisma: PrismaService);
    getTotal(): Promise<{
        total: string;
        count: number;
    }>;
    getByDAO(): Promise<{
        daoAddress: string;
        total: string;
    }[]>;
    getBySource(): Promise<{
        source: string;
        total: string;
    }[]>;
    getSummary(): Promise<{
        total: {
            total: string;
            count: number;
        };
        byDao: {
            daoAddress: string;
            total: string;
        }[];
        bySource: {
            source: string;
            total: string;
        }[];
    }>;
}
