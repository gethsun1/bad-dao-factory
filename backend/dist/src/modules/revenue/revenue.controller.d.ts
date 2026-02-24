import { RevenueService } from './revenue.service';
export declare class RevenueController {
    private readonly revenueService;
    constructor(revenueService: RevenueService);
    getSummary(): Promise<{
        total: {
            total: string;
            count: number;
        };
        byDao: {
            daoAddress: string;
            total: string;
        }[];
        bySource: {
            source: string;
            total: string;
        }[];
    }>;
}
