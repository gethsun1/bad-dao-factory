import {
    Controller,
    Post,
    Body,
    Headers,
    Req,
    UnauthorizedException,
    BadRequestException,
    Ip,
} from '@nestjs/common';
import type { RawBodyRequest } from '@nestjs/common';
import * as crypto from 'crypto';
import type { Request } from 'express';
import { MintService } from '../modules/mint/mint.service';
import { PaymentWebhookDto } from '../modules/mint/mint.dto';
import { getConfig } from '../config/env';
import { createLogger } from '../common/logger';

const logger = createLogger('PaymentWebhook');

@Controller('webhook')
export class PaymentWebhookController {
    constructor(private readonly mintService: MintService) { }

    @Post('payment')
    async handlePayment(
        @Req() req: RawBodyRequest<Request>,
        @Headers('x-webhook-signature') signature: string,
        @Body() body: unknown,
        @Ip() ip: string,
    ) {
        // 1. Verify webhook signature (HMAC-SHA256 timing-safe)
        this.verifySignature(req.rawBody, signature);

        // 2. Parse + validate body with Zod
        const result = PaymentWebhookDto.safeParse(body);
        if (!result.success) {
            throw new BadRequestException(result.error.format());
        }

        const payload = result.data;
        logger.info({ module: 'PaymentWebhook', event: payload.event, id: payload.id, ip }, 'Received payment webhook');

        // 3. Only process confirmed payments
        if (payload.event !== 'payment.confirmed') {
            return { received: true, skipped: true };
        }

        // 4. Confirm order + queue mint — fully idempotent
        await this.mintService.confirmAndQueue(
            payload.data.paymentRef,
            payload.data.amountCrypto,
        );

        return { received: true };
    }

    private verifySignature(rawBody: Buffer | undefined, signature: string): void {
        if (!rawBody || !signature) throw new UnauthorizedException('Missing signature');

        const cfg = getConfig();
        const expected = crypto
            .createHmac('sha256', cfg.PAYMENT_WEBHOOK_SECRET)
            .update(rawBody)
            .digest('hex');

        const trusted = Buffer.from(`sha256=${expected}`, 'utf8');
        const received = Buffer.from(signature, 'utf8');

        if (trusted.length !== received.length || !crypto.timingSafeEqual(trusted, received)) {
            throw new UnauthorizedException('Invalid webhook signature');
        }
    }
}
