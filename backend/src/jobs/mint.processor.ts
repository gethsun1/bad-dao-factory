import { Processor, WorkerHost } from '@nestjs/bullmq';
import { Job } from 'bullmq';
import { RelayerService } from '../services/relayer.service';
import { PrismaService } from '../prisma/prisma.service';
import { encodeFunctionData } from 'viem';
import { createLogger } from '../common/logger';

const logger = createLogger('MintProcessor');

// Minimal ABI for BADGovernanceNFT.mint()
const MINT_ABI = [
    {
        name: 'mint',
        type: 'function',
        stateMutability: 'payable',
        inputs: [],
        outputs: [],
    },
] as const;

@Processor('mint')
export class MintProcessor extends WorkerHost {
    constructor(
        private readonly relayer: RelayerService,
        private readonly prisma: PrismaService,
    ) {
        super();
    }

    async process(job: Job): Promise<void> {
        const { orderId, nftAddress, amountCrypto } = job.data;
        logger.info({ module: 'MintProcessor', orderId, jobId: job.id }, 'Processing mint job');

        try {
            const data = encodeFunctionData({ abi: MINT_ABI, functionName: 'mint' });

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
        } catch (err) {
            logger.error({ module: 'MintProcessor', orderId, err }, 'Mint job failed');

            await this.prisma.fiatOrder.update({
                where: { id: orderId },
                data: { status: 'FAILED' },
            });

            throw err; // BullMQ handles retry + dead-letter
        }
    }
}

@Processor('indexRetry')
export class IndexRetryProcessor extends WorkerHost {
    async process(job: Job): Promise<void> {
        logger.warn({ module: 'IndexRetry', jobId: job.id, data: job.data }, 'Retrying failed index job');
        // Re-trigger indexing logic — for now log and drop after max attempts
    }
}
