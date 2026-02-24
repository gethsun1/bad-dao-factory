import { WorkerHost } from '@nestjs/bullmq';
import { Job } from 'bullmq';
import { RelayerService } from '../services/relayer.service';
import { PrismaService } from '../prisma/prisma.service';
export declare class MintProcessor extends WorkerHost {
    private readonly relayer;
    private readonly prisma;
    constructor(relayer: RelayerService, prisma: PrismaService);
    process(job: Job): Promise<void>;
}
export declare class IndexRetryProcessor extends WorkerHost {
    process(job: Job): Promise<void>;
}
