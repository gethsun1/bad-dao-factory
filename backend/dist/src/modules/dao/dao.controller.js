"use strict";
var __decorate = (this && this.__decorate) || function (decorators, target, key, desc) {
    var c = arguments.length, r = c < 3 ? target : desc === null ? desc = Object.getOwnPropertyDescriptor(target, key) : desc, d;
    if (typeof Reflect === "object" && typeof Reflect.decorate === "function") r = Reflect.decorate(decorators, target, key, desc);
    else for (var i = decorators.length - 1; i >= 0; i--) if (d = decorators[i]) r = (c < 3 ? d(r) : c > 3 ? d(target, key, r) : d(target, key)) || r;
    return c > 3 && r && Object.defineProperty(target, key, r), r;
};
var __metadata = (this && this.__metadata) || function (k, v) {
    if (typeof Reflect === "object" && typeof Reflect.metadata === "function") return Reflect.metadata(k, v);
};
var __param = (this && this.__param) || function (paramIndex, decorator) {
    return function (target, key) { decorator(target, key, paramIndex); }
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.DaoController = void 0;
const common_1 = require("@nestjs/common");
const dao_service_1 = require("./dao.service");
let DaoController = class DaoController {
    daoService;
    constructor(daoService) {
        this.daoService = daoService;
    }
    findAll() {
        return this.daoService.findAll();
    }
    findOne(address) {
        return this.daoService.findByAddress(address);
    }
    getProposals(address) {
        return this.daoService.getProposals(address);
    }
    getMints(address) {
        return this.daoService.getMints(address);
    }
    getEscrows(address) {
        return this.daoService.getEscrows(address);
    }
};
exports.DaoController = DaoController;
__decorate([
    (0, common_1.Get)(),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", []),
    __metadata("design:returntype", void 0)
], DaoController.prototype, "findAll", null);
__decorate([
    (0, common_1.Get)(':address'),
    __param(0, (0, common_1.Param)('address')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], DaoController.prototype, "findOne", null);
__decorate([
    (0, common_1.Get)(':address/proposals'),
    __param(0, (0, common_1.Param)('address')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], DaoController.prototype, "getProposals", null);
__decorate([
    (0, common_1.Get)(':address/mints'),
    __param(0, (0, common_1.Param)('address')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], DaoController.prototype, "getMints", null);
__decorate([
    (0, common_1.Get)(':address/escrows'),
    __param(0, (0, common_1.Param)('address')),
    __metadata("design:type", Function),
    __metadata("design:paramtypes", [String]),
    __metadata("design:returntype", void 0)
], DaoController.prototype, "getEscrows", null);
exports.DaoController = DaoController = __decorate([
    (0, common_1.Controller)('daos'),
    __metadata("design:paramtypes", [dao_service_1.DaoService])
], DaoController);
//# sourceMappingURL=dao.controller.js.map