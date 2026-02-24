"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.validateEnv = validateEnv;
exports.getConfig = getConfig;
const zod_1 = require("zod");
const envSchema = zod_1.z.object({
    NODE_ENV: zod_1.z.enum(['development', 'production', 'test']).default('development'),
    PORT: zod_1.z.coerce.number().default(3001),
    DATABASE_URL: zod_1.z.string().min(1),
    REDIS_URL: zod_1.z.string().min(1),
    RPC_URL: zod_1.z.string().url(),
    WS_RPC_URL: zod_1.z.string().min(1),
    CHAIN_ID: zod_1.z.coerce.number().default(1),
    START_BLOCK: zod_1.z.coerce.bigint().default(0n),
    PROTOCOL_FEE_MANAGER_ADDRESS: zod_1.z.string().regex(/^0x[0-9a-fA-F]{40}$/),
    BAD_DAO_FACTORY_ADDRESS: zod_1.z.string().regex(/^0x[0-9a-fA-F]{40}$/),
    RELAYER_ENCRYPTED_KEY: zod_1.z.string().min(1),
    RELAYER_KEY_PASSPHRASE: zod_1.z.string().min(1),
    API_SECRET: zod_1.z.string().min(16),
    PAYMENT_WEBHOOK_SECRET: zod_1.z.string().min(16),
});
let _config;
function validateEnv() {
    const result = envSchema.safeParse(process.env);
    if (!result.success) {
        console.error('❌  Invalid environment configuration:');
        console.error(result.error.format());
        process.exit(1);
    }
    _config = result.data;
    return _config;
}
function getConfig() {
    if (!_config)
        throw new Error('Environment not validated yet');
    return _config;
}
//# sourceMappingURL=env.js.map