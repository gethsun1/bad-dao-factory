import type { RawBodyRequest } from '@nestjs/common';
import type { Request } from 'express';
import { MintService } from '../modules/mint/mint.service';
export declare class PaymentWebhookController {
    private readonly mintService;
    constructor(mintService: MintService);
    handlePayment(req: RawBodyRequest<Request>, signature: string, body: unknown, ip: string): Promise<{
        received: boolean;
        skipped: boolean;
    } | {
        received: boolean;
        skipped?: undefined;
    }>;
    private verifySignature;
}
