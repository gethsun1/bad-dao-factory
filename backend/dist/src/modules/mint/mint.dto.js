"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.PaymentWebhookDto = exports.InitiateMintDto = void 0;
const zod_1 = require("zod");
exports.InitiateMintDto = zod_1.z.object({
    daoAddress: zod_1.z.string().regex(/^0x[0-9a-fA-F]{40}$/, 'Invalid DAO address'),
    userEmail: zod_1.z.string().email().optional(),
    paymentProviderRef: zod_1.z.string().min(1),
    amountFiat: zod_1.z.string().min(1),
    currency: zod_1.z.string().default('USD'),
});
exports.PaymentWebhookDto = zod_1.z.object({
    event: zod_1.z.string(),
    id: zod_1.z.string(),
    data: zod_1.z.object({
        paymentRef: zod_1.z.string(),
        amountCrypto: zod_1.z.string(),
        daoAddress: zod_1.z.string(),
    }),
});
//# sourceMappingURL=mint.dto.js.map