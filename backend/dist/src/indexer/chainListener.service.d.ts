import { OnModuleInit, OnModuleDestroy } from '@nestjs/common';
import { Queue } from 'bullmq';
import { PrismaService } from '../prisma/prisma.service';
export declare class ChainListenerService implements OnModuleInit, OnModuleDestroy {
    private readonly prisma;
    private readonly mintQueue;
    private readonly retryQueue;
    private client;
    private unwatch;
    constructor(prisma: PrismaService, mintQueue: Queue, retryQueue: Queue);
    onModuleInit(): Promise<void>;
    onModuleDestroy(): Promise<void>;
    private resume;
    private saveBlock;
    private watchEvents;
    private handleDAODeployed;
    private handleMintFeePaid;
    private handleEscrowCreated;
    private handleEscrowReleased;
}
