import { Controller, Get, Param } from '@nestjs/common';
import { DaoService } from './dao.service';

@Controller('daos')
export class DaoController {
    constructor(private readonly daoService: DaoService) { }

    @Get()
    findAll() {
        return this.daoService.findAll();
    }

    @Get(':address')
    findOne(@Param('address') address: string) {
        return this.daoService.findByAddress(address);
    }

    @Get(':address/proposals')
    getProposals(@Param('address') address: string) {
        return this.daoService.getProposals(address);
    }

    @Get(':address/mints')
    getMints(@Param('address') address: string) {
        return this.daoService.getMints(address);
    }

    @Get(':address/escrows')
    getEscrows(@Param('address') address: string) {
        return this.daoService.getEscrows(address);
    }
}
