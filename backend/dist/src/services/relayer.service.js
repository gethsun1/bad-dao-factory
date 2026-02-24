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
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.RelayerService = void 0;
const common_1 = require("@nestjs/common");
const viem_1 = require("viem");
const accounts_1 = require("viem/accounts");
const CryptoJS = __importStar(require("crypto-js"));
const ioredis_1 = __importDefault(require("ioredis"));
const env_1 = require("../config/env");
const logger_1 = require("../common/logger");
const logger = (0, logger_1.createLogger)('Relayer');
let RelayerService = class RelayerService {
    redis;
    constructor() {
        const cfg = (0, env_1.getConfig)();
        this.redis = new ioredis_1.default(cfg.REDIS_URL);
    }
    decryptKey() {
        const cfg = (0, env_1.getConfig)();
        const bytes = CryptoJS.AES.decrypt(cfg.RELAYER_ENCRYPTED_KEY, cfg.RELAYER_KEY_PASSPHRASE);
        const key = bytes.toString(CryptoJS.enc.Utf8);
        if (!key.startsWith('0x'))
            throw new Error('Relayer key decryption failed');
        return key;
    }
    async relay(tx) {
        const cfg = (0, env_1.getConfig)();
        const privateKey = this.decryptKey();
        const account = (0, accounts_1.privateKeyToAccount)(privateKey);
        const lockKey = `relayer:nonce:lock:${account.address}`;
        const lock = await this.redis.set(lockKey, '1', 'EX', 30, 'NX');
        if (!lock) {
            throw new Error('Relayer nonce lock unavailable — retry shortly');
        }
        try {
            const publicClient = (0, viem_1.createPublicClient)({ transport: (0, viem_1.http)(cfg.RPC_URL) });
            const walletClient = (0, viem_1.createWalletClient)({ account, transport: (0, viem_1.http)(cfg.RPC_URL) });
            await publicClient.simulateContract({
                address: tx.to,
                abi: [],
                functionName: '',
                account,
            }).catch(() => { });
            const gas = await publicClient.estimateGas({ ...tx, account: account.address });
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
        }
        finally {
            await this.redis.del(lockKey);
        }
    }
};
exports.RelayerService = RelayerService;
exports.RelayerService = RelayerService = __decorate([
    (0, common_1.Injectable)(),
    __metadata("design:paramtypes", [])
], RelayerService);
//# sourceMappingURL=relayer.service.js.map