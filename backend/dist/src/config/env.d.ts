import { z } from 'zod';
declare const envSchema: z.ZodObject<{
    NODE_ENV: z.ZodDefault<z.ZodEnum<{
        development: "development";
        production: "production";
        test: "test";
    }>>;
    PORT: z.ZodDefault<z.ZodCoercedNumber<unknown>>;
    DATABASE_URL: z.ZodString;
    REDIS_URL: z.ZodString;
    RPC_URL: z.ZodString;
    WS_RPC_URL: z.ZodString;
    CHAIN_ID: z.ZodDefault<z.ZodCoercedNumber<unknown>>;
    START_BLOCK: z.ZodDefault<z.ZodCoercedBigInt<unknown>>;
    PROTOCOL_FEE_MANAGER_ADDRESS: z.ZodString;
    BAD_DAO_FACTORY_ADDRESS: z.ZodString;
    RELAYER_ENCRYPTED_KEY: z.ZodString;
    RELAYER_KEY_PASSPHRASE: z.ZodString;
    API_SECRET: z.ZodString;
    PAYMENT_WEBHOOK_SECRET: z.ZodString;
}, z.core.$strip>;
export type EnvConfig = z.infer<typeof envSchema>;
export declare function validateEnv(): EnvConfig;
export declare function getConfig(): EnvConfig;
export {};
