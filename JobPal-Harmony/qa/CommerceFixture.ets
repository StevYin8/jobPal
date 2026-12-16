import { Commerce, Transaction } from '../entry/src/main/ets/model/Membership';

// Inject only into a developer test build. This fixture is outside the entry module.
export class CommerceFixture extends Commerce {
  displayPrice: string = '¥ 1.00';
  purchaseResult: Transaction = Transaction.Canceled;
  restoreResult: Transaction = Transaction.Empty;

  async price(): Promise<string> {
    return this.displayPrice;
  }

  async purchase(): Promise<Transaction> {
    return this.purchaseResult;
  }

  async restore(): Promise<Transaction> {
    return this.restoreResult;
  }
}
