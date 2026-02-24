import { z } from 'zod';
export declare const InitiateMintDto: z.ZodObject<{
    daoAddress: z.ZodString;
    userEmail: z.ZodOptional<z.ZodString>;
    paymentProviderRef: z.ZodString;
    amountFiat: z.ZodString;
    currency: z.ZodDefault<z.ZodString>;
}, z.core.$strip>;
export type InitiateMintDto = z.infer<typeof InitiateMintDto>;
export declare const PaymentWebhookDto: z.ZodObject<{
    event: z.ZodString;
    id: z.ZodString;
    data: z.ZodObject<{
        paymentRef: z.ZodString;
        amountCrypto: z.ZodString;
        daoAddress: z.ZodString;
    }, z.core.$strip>;
}, z.core.$strip>;
export type PaymentWebhookDto = z.infer<typeof PaymentWebhookDto>;
