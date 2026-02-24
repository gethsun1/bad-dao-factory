"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const core_1 = require("@nestjs/core");
const app_module_1 = require("./app.module");
const env_1 = require("./config/env");
const logger_1 = require("./common/logger");
const cfg = (0, env_1.validateEnv)();
const logger = (0, logger_1.createLogger)('Bootstrap');
async function bootstrap() {
    const app = await core_1.NestFactory.create(app_module_1.AppModule, {
        rawBody: true,
        bufferLogs: true,
    });
    app.setGlobalPrefix('api');
    app.enableCors({ origin: false });
    app.enableShutdownHooks();
    await app.listen(cfg.PORT);
    logger.info({ module: 'Bootstrap', port: cfg.PORT, env: cfg.NODE_ENV }, 'BAD DAO Backend started');
}
bootstrap().catch((err) => {
    logger.fatal({ module: 'Bootstrap', err }, 'Fatal startup error');
    process.exit(1);
});
//# sourceMappingURL=main.js.map