"use strict";
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.AppModule = void 0;
const common_1 = require("@nestjs/common");
const throttler_1 = require("@nestjs/throttler");
const core_1 = require("@nestjs/core");
const bullmq_1 = require("@nestjs/bullmq");
const terminus_1 = require("@nestjs/terminus");
const prisma_service_1 = require("./prisma/prisma.service");
const env_1 = require("./config/env");
const dao_controller_1 = require("./modules/dao/dao.controller");
const dao_service_1 = require("./modules/dao/dao.service");
const revenue_controller_1 = require("./modules/revenue/revenue.controller");
const revenue_service_1 = require("./modules/revenue/revenue.service");
const mint_service_1 = require("./modules/mint/mint.service");
const payment_webhook_1 = require("./webhooks/payment.webhook");
const mint_processor_1 = require("./jobs/mint.processor");
const relayer_service_1 = require("./services/relayer.service");
const chainListener_service_1 = require("./indexer/chainListener.service");
const exception_filter_1 = require("./common/exception.filter");
const health_controller_1 = require("./health.controller");
let AppModule = class AppModule {
};
exports.AppModule = AppModule;
exports.AppModule = AppModule = __decorate([
    (0, common_1.Module)({
        imports: [
            throttler_1.ThrottlerModule.forRoot([
                {
                    name: 'global',
                    ttl: 60_000,
                    limit: 60,
                },
            ]),
            bullmq_1.BullModule.forRootAsync({
                useFactory: () => ({
                    connection: { url: (0, env_1.getConfig)().REDIS_URL },
                }),
            }),
            bullmq_1.BullModule.registerQueue({ name: 'mint' }, { name: 'escrowRelease' }, { name: 'indexRetry' }),
            terminus_1.TerminusModule,
        ],
        controllers: [
            health_controller_1.HealthController,
            dao_controller_1.DaoController,
            revenue_controller_1.RevenueController,
            payment_webhook_1.PaymentWebhookController,
        ],
        providers: [
            prisma_service_1.PrismaService,
            dao_service_1.DaoService,
            revenue_service_1.RevenueService,
            mint_service_1.MintService,
            relayer_service_1.RelayerService,
            chainListener_service_1.ChainListenerService,
            mint_processor_1.MintProcessor,
            mint_processor_1.IndexRetryProcessor,
            {
                provide: core_1.APP_GUARD,
                useClass: throttler_1.ThrottlerGuard,
            },
            {
                provide: core_1.APP_FILTER,
                useClass: exception_filter_1.GlobalExceptionFilter,
            },
        ],
    })
], AppModule);
//# sourceMappingURL=app.module.js.map