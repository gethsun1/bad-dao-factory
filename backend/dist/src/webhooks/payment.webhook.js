"use strict";
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __setModuleDefault = (this && this.__setModuleDefault) || (Object.create ? (function(o, v) {
    Object.defineProperty(o, "default", { enumerable: true, value: v });
}) : function(o, v) {
    o["default"] = v;
});
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
var __importStar = (this && this.__importStar) || (function () {
    var ownKeys = function(o) {
        ownKeys = Object.getOwnPropertyNames || function (o) {
            var ar = [];
            for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k)) ar[ar.length] = k;
            return ar;
        };
        return ownKeys(o);
    };
    return function (mod) {
        if (mod && mod.__esModule) return mod;
        var result = {};
        if (mod != null) for (var k = ownKeys(mod), i = 0; i < k.length; i++) if (k[i] !== "default") __createBinding(result, mod, k[i]);
        __setModuleDefault(result, mod);
        return result;
    };
})();
var __metadata = (this && this.__metadata) || function (k, v) {
    if (typeof Reflect === "object" && typeof Reflect.metadata === "function") return Reflect.metadata(k, v);
};
var __param = (this && this.__param) || function (paramIndex, decorator) {
    return function (target, key) { decorator(target, key, paramIndex); }
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.PaymentWebhookController = void 0;
const common_1 = require("@nestjs/common");
const crypto = __importStar(require("crypto"));
const mint_service_1 = require("../modules/mint/mint.service");
const mint_dto_1 = require("../modules/mint/mint.dto");
const env_1 = require("../config/env");
const logger_1 = require("../common/logger");
const logger = (0, logger_1.createLogger)('PaymentWebhook');
let PaymentWebhookController = class PaymentWebhookController {
    mintService;
    constructor(mintService) {
        this.mintService = mintService;
    }
    async handlePayment(req, signature, body, ip) {
        this.verifySignature(req.rawBody, signature);
        const result = mint_dto_1.PaymentWebhookDto.safeParse(body);
        if (!result.success) {
            throw new common_1.BadRequestException(result.error.format());
        }
        const payload = result.data;
        logger.info({ module: 'PaymentWebhook', event: payload.event, id: payload.id, ip }, 'Received payment webhook');
        if (payload.event !== 'payment.confirmed') {
            return { received: true, skipped: true };
        }
        await this.mintService.confirmAndQueue(payload.data.paymentRef, payload.data.amountCrypto);
        return { received: true };
    }
    verifySignature(rawBody, signature) {
        if (!rawBody || !signature)
            throw new common_1.UnauthorizedException('Missing signature');
        const cfg = (0, env_1.getConfig)();
        const expected = crypto
            .createHmac('sha256', cfg.PAYMENT_WEBHOOK_SECRET)
            .update(rawBody)
            .digest('hex');
        const trusted = Buffer.from(`sha256=${expected}`, 'utf8');
        const received = Buffer.from(signature, 'utf8');
        if (trusted.length !== received.length || !crypto.timingSafeEqual(trusted, received)) {
            throw new common_1.UnauthorizedException('Invalid webhook signature');
        }
    }
};
exports.PaymentWebhookController = PaymentWebhookController;
__decorate([
    (0, common_1.Post)('payment'),
    __param(0, (0, common_1.Req)()),
    __param(1, (0, common_1.Headers)('x-webhook-signature')),
    __param(2, (0, common_1.Body)()),
    __param(3, (0, common_1.Ip)()),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [Object, String, Object, String]),
    __metadata("design:returntype", Promise)
], PaymentWebhookController.prototype, "handlePayment", null);
exports.PaymentWebhookController = PaymentWebhookController = __decorate([
    (0, common_1.Controller)('webhook'),
    __metadata("design:paramtypes", [mint_service_1.MintService])
], PaymentWebhookController);
//# sourceMappingURL=payment.webhook.js.map