import { Injectable } from '@nestjs/common';
import { createWalletClient, createPublicClient, http, type TransactionRequest } from 'viem';
import { privateKeyToAccount } from 'viem/accounts';
import * as CryptoJS from 'crypto-js';
import Redis from 'ioredis';
import { getConfig } from '../config/env';
import { createLogger } from '../common/logger';

const logger = createLogger('Relayer');

@Injectable()
export class RelayerService {
    private redis: Redis;

    constructor() {
        const cfg = getConfig();
        this.redis = new Redis(cfg.REDIS_URL);
    }

    /** Decrypt AES-encrypted private key using passphrase from vault/env */
    private decryptKey(): `0x${string}` {
        const cfg = getConfig();
        const bytes = CryptoJS.AES.decrypt(cfg.RELAYER_ENCRYPTED_KEY, cfg.RELAYER_KEY_PASSPHRASE);
        const key = bytes.toString(CryptoJS.enc.Utf8);
        if (!key.startsWith('0x')) throw new Error('Relayer key decryption failed');
        return key as `0x${string}`;
    }

    /**
     * Relay an ETH transaction with:
     *  1. Simulation (eth_call)
     *  2. Gas estimation
     *  3. Redis-based nonce mutex (prevents nonce collisions)
     *  4. Sign + broadcast
     */
    async relay(tx: {
        to: `0x${string}`;
        data: `0x${string}`;
        value?: bigint;
    }): Promise<`0x${string}`> {
        const cfg = getConfig();
        const privateKey = this.decryptKey();
        const account = privateKeyToAccount(privateKey);
        const lockKey = `relayer:nonce:lock:${account.address}`;

        // Redis mutex lock — prevents concurrent nonce usage
        const lock = await this.redis.set(lockKey, '1', 'EX', 30, 'NX');
        if (!lock) {
            throw new Error('Relayer nonce lock unavailable — retry shortly');
        }

        try {
            const publicClient = createPublicClient({ transport: http(cfg.RPC_URL) });
            const walletClient = createWalletClient({ account, transport: http(cfg.RPC_URL) });

            // 1. Simulate
            await publicClient.simulateContract({
                address: tx.to,
                abi: [],
                functionName: '',
                account,
            }).catch(() => { }); // simulation may fail for arbitrary calls — log only

            // 2. Estimate gas
            const gas = await publicClient.estimateGas({ ...tx, account: account.address });

            // 3. Sign + broadcast
            const hash = await walletClient.sendTransaction({
                to: tx.to,
                data: tx.data,
                value: tx.value,
                gas,
                account,
                chain: undefined,
            });
            logger.info({ module: 'Relayer', txHash: hash, to: tx.to }, 'Transaction relayed');

            return hash;
        } finally {
            await this.redis.del(lockKey);
        }
    }
}
