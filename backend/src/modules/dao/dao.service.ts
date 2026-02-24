import { Injectable, NotFoundException } from '@nestjs/common';
import { PrismaService } from '../../prisma/prisma.service';
import { createLogger } from '../../common/logger';

const logger = createLogger('DaoService');

@Injectable()
export class DaoService {
    constructor(private readonly prisma: PrismaService) { }

    findAll() {
        logger.debug({ module: 'DaoService' }, 'Fetching all DAOs');
        return this.prisma.dAO.findMany({ orderBy: { createdAt: 'desc' } });
    }

    async findByAddress(address: string) {
        const dao = await this.prisma.dAO.findUnique({
            where: { daoAddress: address.toLowerCase() },
        });
        if (!dao) throw new NotFoundException(`DAO ${address} not found`);
        return dao;
    }

    async getProposals(address: string) {
        const dao = await this.findByAddress(address);
        return this.prisma.proposal.findMany({
            where: { daoId: dao.id },
            orderBy: { createdAt: 'desc' },
        });
    }

    async getMints(address: string) {
        const dao = await this.findByAddress(address);
        return this.prisma.nFTMint.findMany({
            where: { daoId: dao.id },
            orderBy: { timestamp: 'desc' },
        });
    }

    async getEscrows(address: string) {
        const dao = await this.findByAddress(address);
        return this.prisma.escrow.findMany({
            where: { daoId: dao.id },
            orderBy: { createdAt: 'desc' },
        });
    }
}
