import { Queue } from 'bullmq';
import { PrismaService } from '../../prisma/prisma.service';
import { InitiateMintDto } from './mint.dto';
export declare class MintService {
    private readonly prisma;
    private readonly mintQueue;
    constructor(prisma: PrismaService, mintQueue: Queue);
    initiate(dto: InitiateMintDto, ip: string): Promise<{
        orderId: string;
        status: import("@prisma/client").$Enums.FiatOrderStatus;
    }>;
    confirmAndQueue(paymentRef: string, amountCrypto: string): Promise<void>;
}
